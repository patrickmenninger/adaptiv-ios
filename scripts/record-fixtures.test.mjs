import assert from "node:assert/strict";
import { test } from "node:test";
import {
  assertClean, assertLocalUrl, CATALOG_LIMIT, collect, conflictDates, ENDPOINTS, limitSamples, parseArgs,
  plainCardKeys, plannedEntries, RecordError, recordingMetadata, SAMPLE_LIMIT, select, shiftMonth,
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
    assert.match(file, /^[a-z0-9-]+\.json$/);
  }
});

const entry = (id, date, kind, status = "planned") => ({ type: "planned", id, date, kind, status });

const points = (n, value) => Array.from({ length: n }, () => value);

/** The activity details by id: which of them has a track, heart rate and laps. */
function fakeActivity(id) {
  const n = SAMPLE_LIMIT + 10;
  const track = id === "gps";
  return {
    activity: { avg_hr_bpm: id === "nohr" ? null : 140 },
    samples: {
      t_s: points(n, 1),
      hr_bpm: points(n, id === "nohr" ? null : 140),
      ...(track ? { lat: points(n, 1.5), lon: points(n, 2.5) } : {}),
      laps: track ? [{ index: 0 }] : [],
    },
  };
}

const historyRow = (id, kind, source, sets = 0) => ({ id, kind, source, status: "completed", set_count: sets });

/** The training views of the fake API; undefined for any other path. */
function fakeTraining(path, { noHr = true } = {}) {
  if (path === "/v1/views/history") {
    return { rows: [historyRow("hs", "strength", "logged", 3), historyRow("hc0", "cardio", "logged")], nextCursor: "n/1" };
  }
  if (path === "/v1/views/history?before=n%2F1") {
    return { rows: [historyRow("hc", "cardio", "logged"), historyRow("hg", "cardio", "garmin")], nextCursor: null };
  }
  if (path.startsWith("/v1/views/history/garmin?ids=")) return { links: {} };
  if (path === "/v1/views/activities") {
    const ids = noHr ? ["gps", "nogps", "nohr", "unread"] : ["gps", "nogps"];
    return { rows: ids.map((id) => ({ id, avg_hr_bpm: id === "nohr" ? null : 140 })), nextCursor: null };
  }
  if (path === "/v1/views/exercises?archived=1") return { exercises: [{ id: "e0" }, { id: "e1" }] };
  if (path === "/v1/views/records") return { strength: [{ id: "e1" }], cardio: [] };
  let id = /^\/v1\/views\/activities\/(.+)$/.exec(path)?.[1];
  if (id) return fakeActivity(id);
  id = /^\/v1\/views\/exercises\/(.+)$/.exec(path)?.[1];
  if (id) return { history: [{}], records: [{}] };
  id = /^\/v1\/views\/sessions\/(.+)$/.exec(path)?.[1];
  if (id === "hs") {
    const blocks = [{ exercise_id: "e1" }, { exercise_id: "e2" }, { exercise_id: "e1" }];
    return { mode: "finished_strength", session: { source: "logged" }, blocks };
  }
  if (id) {
    const source = id === "hg" ? "garmin" : "logged";
    const reps = { status: id === "hc" ? "matched" : "none" };
    return { mode: "finished_cardio", session: { source }, reps, paceLine: null };
  }
  return undefined;
}

/** The goal, plan and coach views of the fake API; undefined for any other path. */
function fakeCoaching(path, { stale = true } = {}) {
  const proposal = (status, diff, extra = {}) => ({
    state: "proposal", proposal: { status }, diff, canApprove: status === "pending", blockers: [], affectedWorkouts: [], ...extra,
  });
  const revise = (changes, replacement) => ({ ok: true, type: "revise", items: [{ changes, replacement }] });
  const proposals = {
    edit: proposal("pending", revise([1], {})),
    change: proposal("pending", revise([1], null)),
    remove: proposal("pending", { ok: true, type: "remove" }),
    add: proposal("pending", { ok: true, type: "create" }),
    stuck: proposal("pending", revise([1], null), { canApprove: false, blockers: ["changed"] }),
    done: proposal("applied", null, { affectedWorkouts: [{}] }),
  };
  const reviews = {
    n1: { proposal: { id: "n1" }, reviewable: true, stale: null, plan: { milestones: [{}] }, superseded: { trimmed: [], removed: [] } },
    n2: { reviewable: true, stale: stale ? {} : null, plan: { milestones: [] }, superseded: { trimmed: [{}], removed: [] } },
    n3: { reviewable: false, stale: null, plan: null, superseded: null },
  };
  const goals = {
    g1: { plan: {}, request: null },
    g2: { plan: null, request: { status: "pending", proposal_id: null } },
    g3: { plan: null, request: { status: "proposed", proposal_id: "n1" } },
  };
  if (path === "/v1/views/goals") return { goals: Object.keys(goals).map((id) => ({ id })) };
  if (path === "/v1/views/coach") {
    const row = (id, type = "move_workout") => ({ id, change_type: type });
    return {
      pending: [row("stuck"), ...["n1", "n2", "n3"].map((id) => row(id, "new_plan")), ...["edit", "change", "remove", "add"].map((id) => row(id))],
      decided: [row("done")],
      blocked: { stuck: "changed" },
    };
  }
  if (path === "/v1/views/coach/reports") return { rows: [{ id: "short" }, { id: "long" }] };
  let id = /^\/v1\/views\/goals\/([^/]+)$/.exec(path)?.[1];
  if (id) return goals[id];
  id = /^\/v1\/views\/goals\/([^/]+)\/plan$/.exec(path)?.[1];
  if (id) return { state: id === "g1" ? "form" : "request_open" };
  id = /^\/v1\/views\/goals\/[^/]+\/plan\/(.+)$/.exec(path)?.[1];
  if (id) return reviews[id];
  id = /^\/v1\/views\/coach\/proposals\/(.+)$/.exec(path)?.[1];
  if (id) return id.startsWith("n") ? { state: "plan_review", proposalId: id, goalId: "g3" } : proposals[id];
  id = /^\/v1\/views\/coach\/reports\/(.+)$/.exec(path)?.[1];
  if (id) return { report: { body_md: id === "long" ? "# long report" : "" } };
  return undefined;
}

/** A fake API holding the least the recorder needs. */
function fakeApi({ linked = true, repeat = true, noHr = true, stale = true } = {}) {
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
    const training = fakeTraining(path, { noHr }) ?? fakeCoaching(path, { stale });
    if (training) return training;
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

test("finds the history, activity, exercise and session ids", async () => {
  const { get, asked } = fakeApi();
  const rows = await collect(get);
  const paths = Object.fromEntries(rows.map((row) => [row.file, row.path]));
  assert.equal(paths["history.json"], "/v1/views/history");
  assert.equal(paths["history-garmin.json"], "/v1/views/history/garmin?ids=hs,hc0");
  assert.equal(paths["activity-gps.json"], "/v1/views/activities/gps");
  assert.equal(paths["activity-no-gps.json"], "/v1/views/activities/nogps");
  assert.equal(paths["activity-no-hr.json"], "/v1/views/activities/nohr");
  assert.equal(paths["exercises.json"], "/v1/views/exercises?archived=1");
  assert.equal(paths["exercise.json"], "/v1/views/exercises/e1");
  assert.equal(paths["records.json"], "/v1/views/records");
  assert.equal(paths["session-strength.json"], "/v1/views/sessions/hs");
  assert.equal(paths["session-cardio.json"], "/v1/views/sessions/hc");
  assert.equal(paths["session-garmin.json"], "/v1/views/sessions/hg");
  assert.equal(paths["performance.json"], "/v1/views/performance?session=hs&exercises=e1,e2");
  assert.ok(!asked.includes("/v1/views/activities/unread"));
  const gps = rows.find((row) => row.file === "activity-gps.json").body.samples;
  assert.equal(gps.lat.length, SAMPLE_LIMIT);
  assert.equal(gps.t_s.length, SAMPLE_LIMIT);
  assert.equal(gps.laps.length, 1);
});

test("finds the goal, plan, proposal and report ids", async () => {
  const rows = await collect(fakeApi().get);
  const paths = Object.fromEntries(rows.map((row) => [row.file, row.path]));
  assert.equal(paths["recovery-7.json"], "/v1/views/recovery?range=7");
  assert.equal(paths["goal-with-plan.json"], "/v1/views/goals/g1");
  assert.equal(paths["goal-with-request.json"], "/v1/views/goals/g2");
  assert.equal(paths["goal-with-review.json"], "/v1/views/goals/g3");
  assert.equal(paths["plan-request-form.json"], "/v1/views/goals/g1/plan");
  assert.equal(paths["plan-request-open.json"], "/v1/views/goals/g2/plan");
  assert.equal(paths["plan-review.json"], "/v1/views/goals/g3/plan/n1");
  assert.equal(paths["plan-review-stale.json"], "/v1/views/goals/g3/plan/n2");
  assert.equal(paths["plan-review-unreadable.json"], "/v1/views/goals/g3/plan/n3");
  for (const [file, id] of [["edit", "edit"], ["revise", "change"], ["remove", "remove"], ["create", "add"], ["blocked", "stuck"], ["decided", "done"], ["plan", "n1"]]) {
    assert.equal(paths[`proposal-${file}.json`], `/v1/views/coach/proposals/${id}`, file);
  }
  assert.equal(paths["coach-report.json"], "/v1/views/coach/reports/long");
  assert.equal(new Set(rows.map((row) => row.file)).size, rows.length);
  await assert.rejects(collect(fakeApi({ stale: false }).get), /supersedes phases/);
});

test("names the missing case", async () => {
  await assert.rejects(collect(fakeApi({ noHr: false }).get), /without heart rate/);
});

test("leaves short or missing samples alone", () => {
  assert.deepEqual(limitSamples({ samples: null }), { samples: null });
  assert.deepEqual(limitSamples({ samples: { t_s: [1], lat: [2], laps: null } }).samples, { t_s: [1], lat: [2], laps: null });
});

test("a comparison card keeps matching its block after its key is replaced", () => {
  const id = "0f1e2d3c-4b5a-4978-8697-a5b4c3d2e1f0";
  const loose = `loose-${id}`;
  const view = plainCardKeys({ blocks: [{ id }], comparison: { cards: [{ key: id }, { key: "loose-x" }] } });
  assert.equal(view.blocks[0].id, view.comparison.cards[0].key);
  assert.notEqual(view.blocks[0].id, id);
  assert.equal(view.comparison.cards[1].key, "loose-x");
  assert.deepEqual(plainCardKeys({ comparison: null }), { comparison: null });
  assert.equal(plainCardKeys({ comparison: { cards: [{ key: loose }] } }).comparison.cards[0].key, loose);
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
