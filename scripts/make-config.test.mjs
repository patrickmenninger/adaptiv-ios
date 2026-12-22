import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { ConfigError, escapeXcconfigValue, renderXcconfig, validateConfig } from "./make-config.mjs";

// Key-shaped inputs are assembled at run time so that none appears in the source.
const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
const jwt = (payload) => [encode({ alg: "HS256", typ: "JWT" }), encode(payload), "signature"].join(".");
const publishable = ["sb", "publishable", "test-value_123"].join("_");
const secret = ["sb", "secret", "test-value_123"].join("_");

const ORIGIN = "https://projectref.example.test";
const API = `${ORIGIN}/functions/v1/api`;

const valid = (overrides = {}) => ({
  ADAPTIV_ENV: "dev",
  ADAPTIV_API_URL: API,
  ADAPTIV_SUPABASE_URL: ORIGIN,
  ADAPTIV_SUPABASE_ANON_KEY: publishable,
  ...overrides,
});

/** Asserts a ConfigError that names the variable and does not contain the key that was passed in. */
function rejects(env, pattern) {
  assert.throws(
    () => validateConfig(env),
    (error) => {
      assert.ok(error instanceof ConfigError);
      assert.match(error.message, pattern);
      const key = env.ADAPTIV_SUPABASE_ANON_KEY?.trim();
      if (key) {
        assert.ok(!error.message.includes(key), "the message contains the key");
        for (const part of key.split(".")) {
          if (part.length > 8) assert.ok(!error.message.includes(part), "the message contains part of the key");
        }
      }
      return true;
    },
  );
}

test("accepts a publishable key", () => {
  assert.deepEqual(validateConfig(valid()), {
    environment: "dev",
    apiUrl: API,
    supabaseUrl: ORIGIN,
    anonKey: publishable,
  });
});

test("accepts an anon JWT, with or without a matching ref, and prod", () => {
  for (const key of [jwt({ role: "anon" }), jwt({ role: "anon", ref: "projectref" })]) {
    const config = validateConfig(valid({ ADAPTIV_ENV: "prod", ADAPTIV_SUPABASE_ANON_KEY: key }));
    assert.equal(config.environment, "prod");
    assert.equal(config.anonKey, key);
  }
});

test("rejects an unknown environment", () => {
  for (const value of [undefined, "", "Dev", "staging", "dev "]) {
    rejects(valid({ ADAPTIV_ENV: value }), /ADAPTIV_ENV/);
  }
});

const names = [
  ["ADAPTIV_API_URL", "API_URL"],
  ["ADAPTIV_SUPABASE_URL", "SUPABASE_URL"],
  ["ADAPTIV_SUPABASE_ANON_KEY", "SUPABASE_ANON_KEY"],
];

test("names the variable and GitHub variable for missing or blank values", () => {
  for (const [name, suffix] of names) {
    for (const value of [undefined, "", "   ", "\n"]) {
      rejects(valid({ [name]: value }), new RegExp(`^${name} is missing.*DEV_${suffix}`));
      rejects(valid({ ADAPTIV_ENV: "prod", [name]: value }), new RegExp(`PROD_${suffix}`));
    }
  }
});

test("rejects surrounding whitespace, newlines and unsafe characters", () => {
  for (const [name] of names) {
    const good = valid()[name];
    for (const value of [` ${good}`, `${good} `, `${good}\n`, `${good}\r\n`]) {
      rejects(valid({ [name]: value }), new RegExp(`${name} has leading or trailing whitespace`));
    }
    for (const extra of [" x", "\nX = 1", "\tx", '"', "'", "`", "\\", "$(HOME)", ";", "é", "{x}", "<x>"]) {
      rejects(valid({ [name]: `${good}${extra}` }), new RegExp(`${name} contains`));
    }
  }
});

test("rejects URLs that are not plain https", () => {
  const credentials = ["user", "pw"].join(":") + "@";
  const cases = [
    ["http://projectref.example.test", /https/],
    ["projectref.example.test", /https/],
    [`https://${credentials}projectref.example.test`, /credentials/],
    ["https://@projectref.example.test", /credentials/],
    [`${ORIGIN}?a=1`, /query or fragment/],
    [`${ORIGIN}?`, /query or fragment/],
    [`${ORIGIN}#x`, /query or fragment/],
    ["https://", /valid URL/],
  ];
  for (const [value, pattern] of cases) {
    for (const name of ["ADAPTIV_API_URL", "ADAPTIV_SUPABASE_URL"]) {
      rejects(valid({ [name]: value }), new RegExp(`${name}.*${pattern.source}`));
    }
  }
});

test("rejects a trailing slash or non-canonical API URL", () => {
  rejects(valid({ ADAPTIV_API_URL: `${API}/` }), /ADAPTIV_API_URL must not end with a slash/);
  rejects(valid({ ADAPTIV_API_URL: `${ORIGIN}/` }), /ADAPTIV_API_URL must not end with a slash/);
  rejects(valid({ ADAPTIV_API_URL: `${ORIGIN}:443/functions/v1/api` }), /ADAPTIV_API_URL is not in canonical form/);
  rejects(valid({ ADAPTIV_API_URL: `${ORIGIN}/a/../api` }), /ADAPTIV_API_URL is not in canonical form/);
});

test("requires the Supabase URL to be an origin", () => {
  for (const value of [`${ORIGIN}/`, `${ORIGIN}/rest`, `${ORIGIN}:443`, "https://ProjectRef.example.test"]) {
    rejects(valid({ ADAPTIV_SUPABASE_URL: value }), /ADAPTIV_SUPABASE_URL must be an origin/);
  }
});

test("requires both URLs to have the same host", () => {
  for (const value of ["https://other.example.test/functions/v1/api", `${ORIGIN}:8443/functions/v1/api`]) {
    rejects(valid({ ADAPTIV_API_URL: value }), /ADAPTIV_API_URL must have the same host/);
  }
});

test("refuses secret, service-role and unrecognized keys", () => {
  const cases = [
    [secret, /secret key/],
    [jwt({ role: "service_role", ref: "projectref" }), /anon role/],
    [jwt({ role: "authenticated" }), /anon role/],
    [jwt({ ref: "projectref" }), /anon role/],
    [jwt("anon"), /anon role/],
    [jwt(null), /anon role/],
    [jwt({ role: "anon", ref: "otherref" }), /different Supabase project/],
    [["header", Buffer.from("not json").toString("base64url"), "signature"].join("."), /cannot be decoded/],
    ["sb_publishable_", /not a valid publishable key/],
    [`${publishable}.x`, /not a valid publishable key/],
    ["some-other-value", /neither/],
    [`${jwt({ role: "anon" })}.extra`, /neither/],
  ];
  for (const [key, pattern] of cases) {
    rejects(valid({ ADAPTIV_SUPABASE_ANON_KEY: key }), new RegExp(`ADAPTIV_SUPABASE_ANON_KEY.*${pattern.source}`));
  }
});

test("a key put into a URL variable by mistake is not echoed", () => {
  for (const name of ["ADAPTIV_API_URL", "ADAPTIV_SUPABASE_URL"]) {
    assert.throws(
      () => validateConfig(valid({ [name]: secret })),
      (error) => !error.message.includes(secret),
    );
  }
});

// What xcconfig does with a value: cut at `//`, then expand the empty `$()`.
const readXcconfig = (value) => value.split("//")[0].replaceAll("$()", "");

test("escapes every double slash", () => {
  assert.equal(escapeXcconfigValue("https://host/path"), "https:/$()/host/path");
  for (const value of [API, "https://host//a///b", "//"]) {
    const escaped = escapeXcconfigValue(value);
    assert.ok(!escaped.includes("//"));
    assert.equal(readXcconfig(escaped), value);
  }
});

test("renders the four build settings so that they read back exactly", () => {
  const config = validateConfig(valid());
  const settings = Object.fromEntries(
    renderXcconfig(config)
      .split("\n")
      .filter((line) => line && !line.startsWith("//"))
      .map((line) => line.split(" = "))
      .map(([name, value]) => [name, readXcconfig(value)]),
  );
  assert.deepEqual(settings, {
    APP_ENVIRONMENT: "dev",
    APP_API_URL: API,
    APP_SUPABASE_URL: ORIGIN,
    APP_SUPABASE_ANON_KEY: publishable,
  });
});

test("the command writes the file, or exits 1 without writing or printing the key", () => {
  const script = fileURLToPath(new URL("./make-config.mjs", import.meta.url));
  const folder = mkdtempSync(join(tmpdir(), "make-config-"));
  const run = (env, out) =>
    spawnSync(process.execPath, [script, "--out", out], { env: { ...process.env, ...env }, encoding: "utf8" });
  try {
    const out = join(folder, "Config.xcconfig");
    const good = run(valid(), out);
    assert.equal(good.status, 0, good.stderr);
    assert.equal(readFileSync(out, "utf8"), renderXcconfig(validateConfig(valid())));
    assert.ok(!(good.stdout + good.stderr).includes(publishable));

    const refused = join(folder, "Refused.xcconfig");
    const bad = run(valid({ ADAPTIV_SUPABASE_ANON_KEY: secret }), refused);
    assert.equal(bad.status, 1);
    assert.match(bad.stderr, /ADAPTIV_SUPABASE_ANON_KEY.*DEV_SUPABASE_ANON_KEY/);
    assert.ok(!(bad.stdout + bad.stderr).includes(secret));
    assert.ok(!existsSync(refused));
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});
