import assert from "node:assert/strict";
import { test } from "node:test";
import {
  assertClean, assertLocalUrl, CATALOG_LIMIT, collect, conflictDates, ENDPOINTS, parseArgs, plannedEntries,
  RecordError, recordingMetadata, select, shiftMonth,
} from "./record-fixtures.mjs";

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
  assert.deepEqual(parseArgs(["--adaptiv", "x", "--out", "y"], {}), { adaptiv: "x", out: "y", only: null });
  assert.deepEqual(parseArgs([], { ADAPTIV_DIR: "z" }), { adaptiv: "z", out: null, only: null });
  assert.deepEqual(parseArgs(["--only", "a.json,b.json"], {}).only, ["a.json", "b.json"]);
  assert.throws(() => parseArgs(["--url", "http://example.com"], {}), RecordError);
  assert.throws(() => parseArgs(["--adaptiv"], {}), RecordError);
});

test("records only views", () => {
  for (const { path, file } of ENDPOINTS) {
    assert.match(path, /^\/v1\/views\//);
    assert.match(file, /^[a-z-]+\.json$/);
  }
});

const entry = (id, date, kind, status = "planned") => ({ type: "planned", id, date, kind, status });

/** A fake API holding the least the recorder needs. */
function fakeApi({ linked = true, repeat = true } = {}) {
  const entries = [
    entry("s1", "2026-03-03", "strength"),
    entry("c1", "2026-03-02", "cardio"),
    entry("c2", "2026-03-05", "cardio"),
    entry("d1", "2026-03-01", "cardio", "completed"),
    entry("d2", "2026-03-02", "strength", "completed"),
    { type: "milestone", date: "2026-03-09" },
  ];
  const asked = [];
  const get = async (path) => {
    asked.push(path);
    if (path === "/v1/views/catalog") return { items: Array.from({ length: CATALOG_LIMIT + 5 }, (_, i) => ({ i })) };
    if (path.startsWith("/v1/views/calendar?view=month&date=")) return { entries: [] };
    if (path.startsWith("/v1/views/calendar")) return { date: "2026-03-02", today: "2026-03-02", entries };
    if (path === "/v1/views/templates?archived=1") {
      return {
        templates: [
          { id: "old", kind: "strength", archived_at: "2026-01-01T00:00:00Z" },
          { id: "ts", kind: "strength", archived_at: null },
          { id: "tc", kind: "cardio", archived_at: null },
        ],
      };
    }
    const id = /^\/v1\/views\/workouts\/(.+)$/.exec(path)?.[1];
    if (id) {
      const steps = repeat && id === "c2" ? [{ step_type: "repeat" }] : [{ step_type: "active" }];
      return { workout: { planned_cardio_steps: steps }, linkedActivity: linked && id === "d1" ? {} : null };
    }
    return {};
  };
  return { get, asked };
}

test("finds the ids from the list answers", async () => {
  const { get } = fakeApi();
  const rows = await collect(get);
  const paths = Object.fromEntries(rows.map((row) => [row.file, row.path]));
  assert.equal(paths["workout-strength.json"], "/v1/views/workouts/s1");
  assert.equal(paths["workout-cardio.json"], "/v1/views/workouts/c2");
  assert.equal(paths["workout-completed.json"], "/v1/views/workouts/d1");
  assert.equal(paths["template-strength.json"], "/v1/views/templates/ts");
  assert.equal(paths["template-cardio.json"], "/v1/views/templates/tc");
  assert.equal(paths["assign-conflicts.json"], "/v1/views/assign-conflicts?dates=2026-03-02,2026-03-03,2026-03-05,2026-03-06");
  assert.equal(rows.find((row) => row.file === "catalog.json").body.items.length, CATALOG_LIMIT);
  assert.equal(new Set(rows.map((row) => row.file)).size, rows.length);
});

test("takes a completed workout without an activity, but needs a repeat", async () => {
  const rows = await collect(fakeApi({ linked: false }).get);
  assert.equal(rows.find((row) => row.file === "workout-completed.json").path, "/v1/views/workouts/d2");
  await assert.rejects(collect(fakeApi({ repeat: false }).get), RecordError);
});

test("months, dates and entries", () => {
  assert.equal(shiftMonth("2026-01-15", -1), "2025-12-01");
  assert.equal(shiftMonth("2026-12-15", 1), "2027-01-01");
  const entries = plannedEntries([
    { entries: [entry("b", "2026-03-02"), { type: "session" }] },
    { entries: [entry("a", "2026-03-01"), entry("b", "2026-03-02")] },
  ]);
  assert.deepEqual(entries.map((e) => e.id), ["a", "b"]);
  // With nothing upcoming, the latest taken days are used.
  assert.deepEqual(conflictDates(entries, "2026-04-01"), ["2026-03-01", "2026-03-02", "2026-03-03"]);
});

test("writes a subset and keeps the rest of the record", () => {
  const rows = [{ file: "a.json", path: "/a", body: {} }, { file: "b.json", path: "/b", body: {} }];
  assert.deepEqual(select(rows, null), rows);
  assert.deepEqual(select(rows, ["b.json"]), [rows[1]]);
  assert.throws(() => select(rows, ["c.json"]), RecordError);
  const metadata = recordingMetadata(select(rows, ["b.json"]), { endpoints: [{ file: "a.json", path: "/old" }, { file: "b.json", path: "/old" }] }, "2026-03-02");
  assert.deepEqual(metadata.endpoints, [{ file: "a.json", path: "/old" }, { path: "/b", file: "b.json" }]);
});
