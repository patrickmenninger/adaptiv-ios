#!/usr/bin/env node
// Records API responses from the LOCAL Supabase stack as test fixtures for AdaptivKit. Node built-ins only.
//
// Usage: node scripts/record-fixtures.mjs [--adaptiv <path>] [--out <dir>] [--only <file,file>]
// --adaptiv (or ADAPTIV_DIR) is the adaptiv checkout; default: ../adaptiv next to this repo's main checkout.
// --only writes just those files, for example `--only calendar-week.json,planning.json`.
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

/** The views with a fixed path. Views that need an id or dates are found from these answers (`collect`). */
export const ENDPOINTS = [
  { path: "/v1/views/home", file: "home.json" },
  { path: "/v1/views/settings", file: "settings.json" },
  { path: "/v1/views/home/garmin-review", file: "garmin-review.json" },
  { path: "/v1/views/calendar", file: "calendar-week.json" },
  { path: "/v1/views/calendar?view=month", file: "calendar-month.json" },
  { path: "/v1/views/planning", file: "planning.json" },
  { path: "/v1/views/catalog", file: "catalog.json" },
  { path: "/v1/views/templates?archived=1", file: "templates.json" },
  { path: "/v1/views/active-session", file: "active-session.json" },
  { path: "/v1/views/history", file: "history.json" },
  { path: "/v1/views/activities", file: "activities.json" },
  { path: "/v1/views/exercises?archived=1", file: "exercises.json" },
  { path: "/v1/views/records", file: "records.json" },
  { path: "/v1/views/recovery?range=7", file: "recovery-7.json" },
  { path: "/v1/views/recovery?range=30", file: "recovery-30.json" },
  { path: "/v1/views/recovery/garmin?range=30", file: "recovery-garmin-30.json" },
  { path: "/v1/views/goals", file: "goals.json" },
  { path: "/v1/views/coach", file: "coach.json" },
  { path: "/v1/views/coach/reports", file: "coach-reports.json" },
  { path: "/v1/views/coach/memory", file: "coach-memory.json" },
  { path: "/v1/views/settings/weight", file: "weight.json" },
  { path: "/v1/views/integrations", file: "integrations.json" },
  { path: "/v1/views/export", file: "export.json" },
  { path: "/v1/views/week-summary", file: "week-summary.json" },
];

/** The catalog is the whole exercise database, so only its first items are kept. */
export const CATALOG_LIMIT = 40;

/** A track can have thousands of samples, so only the first ones are kept. An hour and a bit at 5 s fits whole. */
export const SAMPLE_LIMIT = 1000;

/** The most pages of a list that are searched for an id. */
const PAGE_LIMIT = 3;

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
  const options = { adaptiv: env.ADAPTIV_DIR || null, out: null, only: null };
  for (let i = 0; i < argv.length; i += 2) {
    const name = argv[i];
    const value = argv[i + 1];
    if ((name !== "--adaptiv" && name !== "--out" && name !== "--only") || !value) {
      throw new RecordError("Usage: record-fixtures.mjs [--adaptiv <path>] [--out <dir>] [--only <file,file>]");
    }
    options[name.slice(2)] = name === "--only" ? value.split(",") : value;
  }
  return options;
}

/** `date` moved by `months`, on the first of that month. */
export function shiftMonth(date, months) {
  const [year, month] = date.split("-").map(Number);
  const index = year * 12 + (month - 1) + months;
  return `${Math.floor(index / 12)}-${String((index % 12) + 1).padStart(2, "0")}-01`;
}

/** The planned workouts of some calendar answers, each once, in date order. */
export function plannedEntries(calendars) {
  const byId = new Map();
  for (const calendar of calendars) {
    for (const entry of calendar.entries) {
      if (entry.type === "planned") byId.set(entry.id, entry);
    }
  }
  return [...byId.values()].sort((a, b) => a.date.localeCompare(b.date) || a.id.localeCompare(b.id));
}

/** Up to three days from today on that have a planned workout, and the first day after them that has none. */
export function conflictDates(entries, today) {
  const taken = new Set(entries.map((entry) => entry.date));
  const upcoming = [...taken].filter((date) => date >= today).sort().slice(0, 3);
  const dates = upcoming.length > 0 ? upcoming : [...taken].sort().slice(-3);
  const day = new Date(`${dates.at(-1) ?? today}T00:00:00Z`);
  do {
    day.setUTCDate(day.getUTCDate() + 1);
  } while (taken.has(day.toISOString().slice(0, 10)));
  return [...dates, day.toISOString().slice(0, 10)];
}

/** Cuts every parallel array of `view.samples` to SAMPLE_LIMIT points. Laps are not parallel to them. */
export function limitSamples(view) {
  const samples = view.samples;
  if (samples?.t_s?.length > SAMPLE_LIMIT) {
    for (const [key, values] of Object.entries(samples)) {
      if (key !== "laps" && Array.isArray(values)) samples[key] = values.slice(0, SAMPLE_LIMIT);
    }
  }
  return view;
}

/**
 * The keys of the comparison cards are random row ids, which a secret scan takes for keys (`"key": "<uuid>"`).
 * Each is replaced by a plain id everywhere in the view, so that a card still matches its block.
 */
export function plainCardKeys(view) {
  const isId = (key) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(key);
  const keys = (view.comparison?.cards ?? []).map((card) => card.key).filter(isId);
  let text = JSON.stringify(view);
  keys.forEach((key, i) => {
    text = text.replaceAll(key, `00000000-0000-4000-8000-${String(i + 1).padStart(12, "0")}`);
  });
  return JSON.parse(text);
}

/** The rows of `first` and of the pages after it, at most PAGE_LIMIT pages. */
async function listRows(get, route, first) {
  const rows = [...(first.rows ?? [])];
  let cursor = first.nextCursor;
  for (let page = 1; page < PAGE_LIMIT && cursor; page += 1) {
    const body = await get(`${route}?before=${encodeURIComponent(cursor)}`);
    rows.push(...body.rows);
    cursor = body.nextCursor;
  }
  return rows;
}

const validPoints = (samples) =>
  (samples?.lat ?? []).filter((lat, i) => lat != null && samples.lon?.[i] != null).length;

const hasHeartRate = (view) =>
  view.activity.avg_hr_bpm != null || (view.samples?.hr_bpm ?? []).some((value) => value != null);

const hasRepeat = (view) => view.workout.planned_cardio_steps.some((step) => step.step_type === "repeat");

/**
 * Fetches everything to record. `get(path)` answers the parsed body and throws if the request fails.
 * Returns `{ file, path, body }` rows; throws if the seed data lacks a case that must be recorded.
 */
export async function collect(get) {
  const rows = [];
  const answers = new Map();
  for (const { path, file } of ENDPOINTS) {
    const body = await get(path);
    answers.set(file, body);
    rows.push({ file, path, body });
  }
  const catalog = answers.get("catalog.json");
  catalog.items = catalog.items.slice(0, CATALOG_LIMIT);

  const month = answers.get("calendar-month.json");
  const calendars = [month];
  // Neighbouring months are only searched for ids.
  for (const months of [-1, 1, -2]) {
    calendars.push(await get(`/v1/views/calendar?view=month&date=${shiftMonth(month.date, months)}`));
  }
  const entries = plannedEntries(calendars);

  const dates = conflictDates(entries, month.today).join(",");
  const conflictPath = `/v1/views/assign-conflicts?dates=${dates}`;
  rows.push({ file: "assign-conflicts.json", path: conflictPath, body: await get(conflictPath) });

  /** The first workout among `candidates` that `accepts`, or null. */
  async function findWorkout(file, candidates, accepts = () => true) {
    for (const { id } of candidates) {
      const path = `/v1/views/workouts/${id}`;
      const body = await get(path);
      if (accepts(body)) {
        rows.push({ file, path, body });
        return body;
      }
    }
    return null;
  }

  // Upcoming planned ones first, then any.
  const preferred = (kind) => {
    const ofKind = entries.filter((entry) => entry.kind === kind);
    const upcoming = ofKind.filter((entry) => entry.status === "planned" && entry.date >= month.today);
    return [...upcoming, ...ofKind];
  };
  const required = (found, what) => {
    if (!found) throw new RecordError(`The seed data has no ${what}.`);
  };
  required(await findWorkout("workout-strength.json", preferred("strength")), "strength workout");
  required(await findWorkout("workout-cardio.json", preferred("cardio"), hasRepeat), "cardio workout with a repeat");
  const completed = entries.filter((entry) => entry.status === "completed").reverse();
  const linked = await findWorkout("workout-completed.json", completed, (view) => view.linkedActivity != null);
  if (!linked) {
    required(await findWorkout("workout-completed.json", completed), "completed workout");
  }

  const { templates } = answers.get("templates.json");
  for (const kind of ["strength", "cardio"]) {
    const template = templates.find((t) => t.kind === kind && t.archived_at == null);
    required(template, `${kind} general workout`);
    const path = `/v1/views/templates/${template.id}`;
    rows.push({ file: `template-${kind}.json`, path, body: await get(path) });
  }
  await collectTraining(get, answers, rows, required);
  await collectCoaching(get, answers, rows, required);
  return rows;
}

/** History, activities, exercises and finished sessions: the details whose ids the lists give. */
async function collectTraining(get, answers, rows, required) {
  const seen = new Map();
  /** A detail answer, read once. */
  async function detail(path) {
    if (!seen.has(path)) seen.set(path, plainCardKeys(limitSamples(await get(path))));
    return seen.get(path);
  }
  /** Records the first of `candidates` that `accepts`. */
  async function find(file, route, candidates, accepts, what) {
    for (const { id } of candidates) {
      const path = `${route}/${id}`;
      const body = await detail(path);
      if (accepts(body)) {
        rows.push({ file, path, body });
        return;
      }
    }
    required(false, what);
  }

  const history = await listRows(get, "/v1/views/history", answers.get("history.json"));
  required(history.length > 0, "finished session");
  const ids = (answers.get("history.json").rows ?? []).map((row) => row.id).join(",");
  const garminPath = `/v1/views/history/garmin?ids=${ids}`;
  rows.push({ file: "history-garmin.json", path: garminPath, body: await get(garminPath) });

  // One pass over the activities, so that no more details are read than needed.
  const wanted = {
    "activity-gps.json": {
      what: "activity with a track, heart rate and laps",
      accepts: (v) => validPoints(v.samples) >= 2 && hasHeartRate(v) && (v.samples?.laps?.length ?? 0) > 0,
      heartRate: true,
    },
    "activity-no-gps.json": {
      what: "activity with heart rate and no track",
      accepts: (v) => validPoints(v.samples) === 0 && hasHeartRate(v),
      heartRate: true,
    },
    "activity-no-hr.json": {
      what: "activity without heart rate",
      accepts: (v) => !hasHeartRate(v),
      heartRate: false,
    },
  };
  const missing = new Set(Object.keys(wanted));
  for (const row of await listRows(get, "/v1/views/activities", answers.get("activities.json"))) {
    if (missing.size === 0) break;
    const heartRate = row.avg_hr_bpm != null;
    if (![...missing].some((file) => wanted[file].heartRate === heartRate)) continue;
    const path = `/v1/views/activities/${row.id}`;
    const body = await detail(path);
    const file = [...missing].find((name) => wanted[name].accepts(body));
    if (file) {
      missing.delete(file);
      rows.push({ file, path, body });
    }
  }
  for (const file of missing) required(false, wanted[file].what);

  // Exercises with a record first: they are the likely ones.
  const withRecords = answers.get("records.json").strength ?? [];
  const library = answers.get("exercises.json").exercises ?? [];
  const exerciseIds = new Set([...withRecords, ...library].map((e) => e.id));
  await find(
    "exercise.json", "/v1/views/exercises", [...exerciseIds].map((id) => ({ id })),
    (v) => v.history.length > 0 && (v.records?.length ?? 0) > 0, "exercise with history and records",
  );

  // Completed ones first.
  const sessions = [...history].sort((a, b) => Number(b.status === "completed") - Number(a.status === "completed"));
  const logged = (kind) => sessions.filter((s) => s.kind === kind && s.source === "logged");
  await find(
    "session-strength.json", "/v1/views/sessions", logged("strength").filter((s) => s.set_count > 0),
    (v) => v.mode === "finished_strength", "finished strength session with sets",
  );
  await recordPerformance(get, rows);
  await find(
    "session-cardio.json", "/v1/views/sessions", logged("cardio"),
    (v) => v.mode === "finished_cardio" && (v.reps.status === "matched" || v.paceLine != null),
    "finished cardio session with matched reps or a pace line",
  );
  await find(
    "session-garmin.json", "/v1/views/sessions", sessions.filter((s) => s.source === "garmin"),
    (v) => v.mode.startsWith("finished_") && v.session.source === "garmin", "session recorded from Garmin",
  );
}

/** The earlier sets of the recorded strength session's exercises, leaving that session out. */
async function recordPerformance(get, rows) {
  const strength = rows.find((row) => row.file === "session-strength.json");
  const ids = [...new Set((strength?.body.blocks ?? []).map((block) => block.exercise_id))].slice(0, 50);
  if (ids.length === 0) return;
  const session = strength.path.split("/").pop();
  const path = `/v1/views/performance?session=${session}&exercises=${ids.join(",")}`;
  rows.push({ file: "performance.json", path, body: await get(path) });
}

/** Goals, plan requests and reviews, weekly reviews and change proposals. */
async function collectCoaching(get, answers, rows, required) {
  const seen = new Map();
  async function read(path) {
    if (!seen.has(path)) seen.set(path, await get(path));
    return seen.get(path);
  }
  /** Records, for each file of `wanted`, the first of `paths` whose answer it accepts. */
  async function pick(paths, wanted) {
    const missing = new Set(Object.keys(wanted));
    for (const path of paths) {
      if (missing.size === 0) break;
      const body = await read(path);
      const file = [...missing].find((name) => wanted[name][1](body));
      if (file) {
        missing.delete(file);
        rows.push({ file, path, body });
      }
    }
    for (const file of missing) required(false, wanted[file][0]);
  }

  // A goal can serve one file only, so each gets its own pass.
  const goals = answers.get("goals.json").goals.map((goal) => `/v1/views/goals/${goal.id}`);
  await pick(goals, { "goal-with-plan.json": ["goal with an active plan", (v) => v.plan != null] });
  await pick(goals, {
    "goal-with-request.json": [
      "goal with an open plan request",
      (v) => v.request?.status === "pending" || v.request?.status === "claimed",
    ],
  });
  await pick(goals, {
    "goal-with-review.json": [
      "goal with a plan to review",
      (v) => v.request?.status === "proposed" && v.request.proposal_id != null,
    ],
  });
  const forms = goals.map((path) => `${path}/plan`);
  await pick(forms, { "plan-request-form.json": ["plan request form", (v) => v.state === "form"] });
  await pick(forms, { "plan-request-open.json": ["open plan request", (v) => v.state === "request_open"] });

  const coach = answers.get("coach.json");
  const listed = [...coach.pending, ...coach.decided];
  const proposals = listed.map((row) => `/v1/views/coach/proposals/${row.id}`);
  const pointers = [];
  for (const row of listed.filter((row) => row.change_type === "new_plan")) {
    const view = await read(`/v1/views/coach/proposals/${row.id}`);
    if (view.state === "plan_review" && view.goalId != null) pointers.push(view);
  }
  const reviews = pointers.map((v) => `/v1/views/goals/${v.goalId}/plan/${v.proposalId}`);
  await pick(reviews, {
    "plan-review.json": [
      "reviewable plan with a milestone",
      (v) => v.reviewable && v.stale == null && (v.plan?.milestones?.length ?? 0) > 0,
    ],
    "plan-review-stale.json": [
      "stale plan that supersedes phases",
      (v) => v.stale != null && (v.superseded?.trimmed.length ?? 0) + (v.superseded?.removed.length ?? 0) > 0,
    ],
    "plan-review-unreadable.json": ["unreadable plan", (v) => v.plan == null],
  });

  const reviewable = rows.find((row) => row.file === "plan-review.json").body.proposal.id;
  const items = (v) => (v.state === "proposal" && v.diff?.ok ? (v.diff.items ?? []) : []);
  const kinds = {
    "proposal-edit.json": ["proposal replacing a workout", (v) => items(v).some((i) => i.replacement != null)],
    "proposal-revise.json": ["proposal with changes", (v) => items(v).some((i) => i.changes.length > 0)],
    "proposal-remove.json": [
      "proposal removing a workout",
      (v) => v.state === "proposal" && v.diff?.ok && v.diff.type === "remove",
    ],
    "proposal-create.json": [
      "proposal adding workouts",
      (v) => v.state === "proposal" && v.diff?.ok && v.diff.type === "create",
    ],
    "proposal-blocked.json": [
      "blocked proposal",
      (v) => v.state === "proposal" && v.proposal.status === "pending" && !v.canApprove && v.blockers.length > 0,
    ],
    "proposal-decided.json": [
      "decided proposal",
      (v) => v.state === "proposal" && v.proposal.status !== "pending" && v.affectedWorkouts.length > 0,
    ],
    // The one whose review is recorded, so that the pointer can be followed.
    "proposal-plan.json": [
      "pointer to the reviewable plan",
      (v) => v.state === "plan_review" && v.proposalId === reviewable,
    ],
  };
  // The oldest first: the blocked ones are tried last, so that they do not stand in for another kind.
  const unblocked = (path) => coach.blocked?.[path.split("/").at(-1)] == null;
  await pick([...proposals.filter(unblocked), ...proposals.filter((p) => !unblocked(p))], kinds);

  // The longest one, which holds the most Markdown.
  const reports = [];
  for (const { id } of answers.get("coach-reports.json").rows) {
    const path = `/v1/views/coach/reports/${id}`;
    reports.push({ path, body: await read(path) });
  }
  reports.sort((a, b) => b.body.report.body_md.length - a.body.report.body_md.length);
  required(reports.length > 0, "weekly review");
  rows.push({ file: "coach-report.json", ...reports[0] });
}

/** The rows to write. Every name in `only` must be a recorded file. */
export function select(rows, only) {
  if (!only) return rows;
  const unknown = only.filter((name) => !rows.some((row) => row.file === name));
  if (unknown.length > 0) throw new RecordError(`Unknown file in --only: ${unknown.join(", ")}.`);
  return rows.filter((row) => only.includes(row.file));
}

/** recording.json: what this run wrote, plus what earlier runs wrote and this one left alone. */
export function recordingMetadata(rows, previous, recordedOn) {
  const written = new Set(rows.map((row) => row.file));
  const kept = (previous?.endpoints ?? []).filter((e) => !written.has(e.file));
  return {
    recordedOn,
    source: "local Supabase with adaptiv's synthetic seed data; no real person's data",
    recorder: "scripts/record-fixtures.mjs",
    note: `catalog.json holds only the first ${CATALOG_LIMIT} items; samples only the first ${SAMPLE_LIMIT} points`,
    endpoints: [...kept, ...rows.map(({ path, file }) => ({ path, file }))],
  };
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

/** A GET, repeated a few times while the local gateway is restarting a worker (502/503). */
async function getJson(api, path, headers) {
  let response = await send(`${api}${path}`, { headers });
  for (let attempt = 1; attempt <= 4 && (response.status === 502 || response.status === 503); attempt += 1) {
    await new Promise((done) => setTimeout(done, attempt * 1000));
    response = await send(`${api}${path}`, { headers });
  }
  if (!response.ok) throw new RecordError(`GET ${path} answered ${response.status}.`);
  return response.json();
}

function previousMetadata(directory) {
  try {
    return JSON.parse(readFileSync(join(directory, "recording.json"), "utf8"));
  } catch {
    return null;
  }
}

async function record({ adaptiv, out, only }) {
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
    const rows = select(await collect((path) => getJson(api, path, headers)), only);
    const files = rows.map(({ file, body }) => [file, `${JSON.stringify(body, null, 2)}\n`]);
    const directory = out ? resolve(out) : join(repoRoot(), "AdaptivKit/Tests/AdaptivKitTests/Fixtures");
    const metadata = recordingMetadata(rows, previousMetadata(directory), new Date().toISOString().slice(0, 10));
    files.push(["recording.json", `${JSON.stringify(metadata, null, 2)}\n`]);
    for (const [file, text] of files) assertClean(text, file, secrets);
    mkdirSync(directory, { recursive: true });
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
