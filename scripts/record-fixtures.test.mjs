import assert from "node:assert/strict";
import { test } from "node:test";
import { assertClean, assertLocalUrl, ENDPOINTS, parseArgs, RecordError } from "./record-fixtures.mjs";

test("accepts only plain http on this machine", () => {
  assert.equal(assertLocalUrl("http://127.0.0.1:54321", "API"), "http://127.0.0.1:54321");
  assert.equal(assertLocalUrl("http://localhost:54321/", "API"), "http://localhost:54321");
  for (const url of [
    "https://127.0.0.1:54321",
    "http://project.supabase.co",
    "https://project.supabase.co/functions/v1/api",
    "http://127.0.0.1.example.com",
    "http://localhost.example.com:54321",
    "http://user@127.0.0.1:54321",
    "http://127.0.0.1@example.com",
    "http://192.168.1.10:54321",
    "not a url",
    "",
  ]) {
    assert.throws(() => assertLocalUrl(url, "API"), RecordError, url);
  }
});

// Assembled at run time, so that no key-shaped text is committed.
const fakeJwt = () => ["ey" + "J".padEnd(12, "a"), "b".repeat(12), "c".repeat(12)].join(".");
const fakeKey = (kind) => ["sb", kind, "k".repeat(24)].join("_");
const address = (domain) => `someone${"@"}${domain}`;

test("passes synthetic data", () => {
  assertClean(`{"display_name":"Alex","email":"${address("adaptiv.test")}","sb_count":1}`, "home.json", ["not-there"]);
});

test("refuses tokens, keys, real addresses and this run's credentials", () => {
  const secret = "s".repeat(20);
  for (const value of [fakeJwt(), fakeKey("secret"), fakeKey("publishable"), address("example.com"), secret]) {
    assert.throws(
      () => assertClean(JSON.stringify({ value }), "home.json", [secret]),
      (error) => error instanceof RecordError && !error.message.includes(value),
    );
  }
  assert.throws(() => assertClean(address("adaptiv.test.example.com"), "home.json"), RecordError);
});

test("arguments", () => {
  assert.deepEqual(parseArgs(["--adaptiv", "x", "--out", "y"], {}), { adaptiv: "x", out: "y" });
  assert.deepEqual(parseArgs([], { ADAPTIV_DIR: "z" }), { adaptiv: "z", out: null });
  assert.throws(() => parseArgs(["--url", "http://example.com"], {}), RecordError);
  assert.throws(() => parseArgs(["--adaptiv"], {}), RecordError);
});

test("records only views", () => {
  for (const { path, file } of ENDPOINTS) {
    assert.match(path, /^\/v1\/views\//);
    assert.match(file, /^[a-z-]+\.json$/);
  }
});
