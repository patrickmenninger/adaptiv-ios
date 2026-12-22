#!/usr/bin/env node
// Records API responses from the LOCAL Supabase stack as test fixtures for AdaptivKit. Node built-ins only.
//
// Usage: node scripts/record-fixtures.mjs [--adaptiv <path>] [--out <dir>]
// --adaptiv (or ADAPTIV_DIR) is the adaptiv checkout; default: ../adaptiv next to this repo's main checkout.
//
// It sends one sign-in POST, GETs, and one `scope=local` logout, to this machine only. It reads the dev user's
// local-only seed password from adaptiv's supabase/seed.sql and the anon key from `supabase status`; both stay
// in memory and are never printed or written. It never starts, resets or writes to the database.
import { execSync } from "node:child_process";
import { mkdirSync, readFileSync, realpathSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

/** The seeded local dev user. */
const DEV_EMAIL = "dev@adaptiv.test";

/** The endpoints to record. Add a row when a screen needs another view. */
export const ENDPOINTS = [
  { path: "/v1/views/home", file: "home.json" },
  { path: "/v1/views/settings", file: "settings.json" },
];

export class RecordError extends Error {
  constructor(message) {
    super(message);
    this.name = "RecordError";
  }
}

/** Throws unless `url` is plain http to 127.0.0.1 or localhost. Returns it without a trailing slash. */
export function assertLocalUrl(url, label) {
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    throw new RecordError(`Refusing to run: the ${label} URL is not a URL.`);
  }
  const local = parsed.hostname === "127.0.0.1" || parsed.hostname === "localhost";
  if (parsed.protocol !== "http:" || !local || parsed.username !== "" || parsed.password !== "") {
    throw new RecordError(`Refusing to run: the ${label} URL is not local.`);
  }
  return url.replace(/\/+$/, "");
}

const FORBIDDEN = [
  ["a JSON Web Token", /eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*/],
  ["a Supabase key", /\bsb_[a-z]+_[A-Za-z0-9_-]{8,}/],
];
const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;

/**
 * Throws if `text` holds a token, a key, an email outside @adaptiv.test or one of `secrets`.
 * The message names the kind of value, never the value.
 */
export function assertClean(text, file, secrets = []) {
  for (const [label, pattern] of FORBIDDEN) {
    if (pattern.test(text)) throw new RecordError(`Not writing ${file}: it contains ${label}.`);
  }
  for (const [email] of text.matchAll(EMAIL)) {
    if (!email.toLowerCase().endsWith("@adaptiv.test")) {
      throw new RecordError(`Not writing ${file}: it contains an email address that is not a test address.`);
    }
  }
  if (secrets.some((secret) => secret && text.includes(secret))) {
    throw new RecordError(`Not writing ${file}: it contains a credential of this run.`);
  }
}

export function parseArgs(argv, env = process.env) {
  const options = { adaptiv: env.ADAPTIV_DIR || null, out: null };
  for (let i = 0; i < argv.length; i += 2) {
    const name = argv[i];
    const value = argv[i + 1];
    if ((name !== "--adaptiv" && name !== "--out") || !value) {
      throw new RecordError("Usage: record-fixtures.mjs [--adaptiv <path>] [--out <dir>]");
    }
    options[name.slice(2)] = value;
  }
  return options;
}

const repoRoot = () => resolve(dirname(fileURLToPath(import.meta.url)), "..");

/** `../adaptiv` next to the main checkout, also when run from a git worktree. */
function defaultAdaptiv() {
  const gitDir = execSync("git rev-parse --path-format=absolute --git-common-dir", {
    cwd: repoRoot(),
    encoding: "utf8",
  }).trim();
  return resolve(dirname(gitDir), "../adaptiv");
}

function localStack(adaptiv) {
  let out;
  try {
    out = execSync("npx --no-install supabase status -o env", {
      cwd: adaptiv,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    });
  } catch {
    throw new RecordError("Could not read the local Supabase status. Is the stack running?");
  }
  const read = (key) => {
    const match = new RegExp(`^${key}="?(.*?)"?\\r?$`, "m").exec(out);
    if (!match || !match[1]) throw new RecordError(`supabase status did not report ${key}.`);
    return match[1];
  };
  return { url: assertLocalUrl(read("API_URL"), "Supabase"), anonKey: read("ANON_KEY") };
}

function seedPassword(adaptiv) {
  const match = /crypt\('([^']+)'/.exec(readFileSync(join(adaptiv, "supabase", "seed.sql"), "utf8"));
  if (!match) throw new RecordError("Could not find the dev user's password in supabase/seed.sql.");
  return match[1];
}

// Redirects are refused, so a request can never leave this machine.
const send = (url, init) => fetch(url, { ...init, redirect: "error" });

async function record({ adaptiv, out }) {
  const checkout = adaptiv ? resolve(adaptiv) : defaultAdaptiv();
  const stack = localStack(checkout);
  const password = seedPassword(checkout);
  const api = assertLocalUrl(`${stack.url}/functions/v1/api`, "API");

  const signIn = await send(`${stack.url}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: stack.anonKey, "Content-Type": "application/json" },
    body: JSON.stringify({ email: DEV_EMAIL, password }),
  });
  if (!signIn.ok) throw new RecordError(`Local sign-in failed with status ${signIn.status}.`);
  const session = await signIn.json();
  const headers = { Authorization: `Bearer ${session.access_token}` };
  const secrets = [password, stack.anonKey, session.access_token, session.refresh_token];

  try {
    // Everything is fetched and checked before anything is written.
    const files = [];
    for (const { path, file } of ENDPOINTS) {
      const response = await send(`${api}${path}`, { headers });
      if (!response.ok) throw new RecordError(`GET ${path} answered ${response.status}.`);
      const text = `${JSON.stringify(await response.json(), null, 2)}\n`;
      assertClean(text, file, secrets);
      files.push([file, text]);
    }
    const directory = out ? resolve(out) : join(repoRoot(), "AdaptivKit/Tests/AdaptivKitTests/Fixtures");
    mkdirSync(directory, { recursive: true });
    const metadata = {
      recordedOn: new Date().toISOString().slice(0, 10),
      source: "local Supabase with adaptiv's synthetic seed data; no real person's data",
      recorder: "scripts/record-fixtures.mjs",
      endpoints: ENDPOINTS,
    };
    files.push(["recording.json", `${JSON.stringify(metadata, null, 2)}\n`]);
    for (const [file, text] of files) {
      writeFileSync(join(directory, file), text);
      console.log(`Wrote ${file}`);
    }
  } finally {
    // `local` ends only the session this script made.
    await send(`${stack.url}/auth/v1/logout?scope=local`, {
      method: "POST",
      headers: { ...headers, apikey: stack.anonKey },
    }).catch(() => console.error("The recording session could not be signed out."));
  }
}

const isMain = process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
if (isMain) {
  try {
    await record(parseArgs(process.argv.slice(2)));
  } catch (error) {
    console.error(error instanceof RecordError ? error.message : "Recording failed (is the local stack running?).");
    process.exit(1);
  }
}
