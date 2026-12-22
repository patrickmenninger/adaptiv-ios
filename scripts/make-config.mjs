#!/usr/bin/env node
// Writes Config.xcconfig (gitignored) from environment variables. Node built-ins only.
//
// Usage: node scripts/make-config.mjs [--out <path>]
// Reads ADAPTIV_ENV (dev|prod), ADAPTIV_API_URL, ADAPTIV_SUPABASE_URL, ADAPTIV_SUPABASE_ANON_KEY.
// All of these are public values. Error messages name the variable and never include a value.
import { realpathSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export class ConfigError extends Error {
  constructor(message) {
    super(message);
    this.name = "ConfigError";
  }
}

const VARIABLES = {
  apiUrl: { env: "ADAPTIV_API_URL", suffix: "API_URL" },
  supabaseUrl: { env: "ADAPTIV_SUPABASE_URL", suffix: "SUPABASE_URL" },
  anonKey: { env: "ADAPTIV_SUPABASE_ANON_KEY", suffix: "SUPABASE_ANON_KEY" },
};

function fail(variable, environment, problem) {
  const github = `${environment.toUpperCase()}_${variable.suffix}`;
  throw new ConfigError(`${variable.env} ${problem} (GitHub variable ${github}).`);
}

function requireValue(env, variable, environment) {
  const value = env[variable.env];
  if (typeof value !== "string" || value.trim() === "") fail(variable, environment, "is missing or blank");
  if (value !== value.trim()) fail(variable, environment, "has leading or trailing whitespace");
  // Printable ASCII only, without spaces or characters that xcconfig or the build would interpret.
  if (!/^[\x21-\x7e]+$/.test(value) || /["'`\\$;(){}<>]/.test(value)) {
    fail(variable, environment, "contains whitespace or a character that is not allowed");
  }
  return value;
}

function checkUrl(value, variable, environment) {
  if (!value.startsWith("https://")) fail(variable, environment, "must be an https URL");
  if (value.includes("?") || value.includes("#")) fail(variable, environment, "must not have a query or fragment");
  let url;
  try {
    url = new URL(value);
  } catch {
    fail(variable, environment, "is not a valid URL");
  }
  if (url.username !== "" || url.password !== "" || value.slice("https://".length).split("/")[0].includes("@")) {
    fail(variable, environment, "must not contain credentials");
  }
  return url;
}

function checkApiUrl(value, environment) {
  const variable = VARIABLES.apiUrl;
  const url = checkUrl(value, variable, environment);
  if (value.endsWith("/")) fail(variable, environment, "must not end with a slash");
  // A bare origin parses with the path "/".
  const canonical = url.pathname === "/" ? url.origin : url.href;
  if (value !== canonical) fail(variable, environment, "is not in canonical form (lower-case host, no default port)");
  return url;
}

function checkSupabaseUrl(value, environment) {
  const variable = VARIABLES.supabaseUrl;
  const url = checkUrl(value, variable, environment);
  if (value !== url.origin) {
    fail(variable, environment, "must be an origin only: no path or trailing slash, lower-case host, no default port");
  }
  return url;
}

function checkKey(value, supabaseHost, environment) {
  const variable = VARIABLES.anonKey;
  const refuse = (problem) => fail(variable, environment, problem);

  if (value.startsWith("sb_secret_")) refuse("is a secret key, which must never be built into the app");
  if (value.startsWith("sb_publishable_")) {
    if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(value)) refuse("is not a valid publishable key");
    return value;
  }

  const parts = value.split(".");
  if (parts.length !== 3 || !parts.every((part) => /^[A-Za-z0-9_-]+$/.test(part))) {
    refuse("is neither a publishable key nor an anon JWT");
  }
  let payload;
  try {
    payload = JSON.parse(Buffer.from(parts[1], "base64url").toString("utf8"));
  } catch {
    refuse("is a JWT whose payload cannot be decoded");
  }
  if (payload?.role !== "anon") refuse("is a JWT without the anon role; a service-role key must never be used");
  if (payload.ref !== undefined && payload.ref !== supabaseHost.split(".")[0]) {
    refuse("belongs to a different Supabase project than the Supabase URL");
  }
  return value;
}

/** Validates the environment variables and returns the configuration. Throws ConfigError. */
export function validateConfig(env) {
  const environment = env.ADAPTIV_ENV;
  if (environment !== "dev" && environment !== "prod") {
    throw new ConfigError("ADAPTIV_ENV must be exactly dev or prod.");
  }

  const apiUrl = requireValue(env, VARIABLES.apiUrl, environment);
  const supabaseUrl = requireValue(env, VARIABLES.supabaseUrl, environment);
  const anonKey = requireValue(env, VARIABLES.anonKey, environment);

  const api = checkApiUrl(apiUrl, environment);
  const supabase = checkSupabaseUrl(supabaseUrl, environment);
  if (api.host !== supabase.host) {
    fail(VARIABLES.apiUrl, environment, "must have the same host as ADAPTIV_SUPABASE_URL (one Supabase project)");
  }
  checkKey(anonKey, supabase.hostname, environment);

  return { environment, apiUrl, supabaseUrl, anonKey };
}

/** xcconfig reads `//` as the start of a comment; an empty `$()` between the slashes keeps it literal. */
export function escapeXcconfigValue(value) {
  return value.replace(/\/(?=\/)/g, "/$()");
}

/** The build setting names differ from the environment variables, so the environment cannot stand in for the file. */
export function renderXcconfig(config) {
  const settings = [
    ["APP_ENVIRONMENT", config.environment],
    ["APP_API_URL", config.apiUrl],
    ["APP_SUPABASE_URL", config.supabaseUrl],
    ["APP_SUPABASE_ANON_KEY", config.anonKey],
  ];
  const lines = settings.map(([name, value]) => `${name} = ${escapeXcconfigValue(value)}`);
  return `// Generated by scripts/make-config.mjs. Do not edit or commit.\n${lines.join("\n")}\n`;
}

function main(argv) {
  let out = join(dirname(fileURLToPath(import.meta.url)), "..", "Config.xcconfig");
  if (argv.length > 0) {
    if (argv.length !== 2 || argv[0] !== "--out") throw new ConfigError("Usage: make-config.mjs [--out <path>]");
    out = argv[1];
  }
  const config = validateConfig(process.env);
  writeFileSync(out, renderXcconfig(config));
  console.log(`Wrote ${resolve(out)} for the ${config.environment} environment.`);
}

// realpath: import.meta.url has symlinks resolved, and a mismatch would skip the command silently.
if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    console.error(`ERROR: ${error.message}`);
    process.exit(1);
  }
}
