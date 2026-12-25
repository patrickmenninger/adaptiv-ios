# Adaptiv migration plan: API backend, then the native iOS app

Owner: Opus (orchestrator). Written 2026-12-17 after the T-101 spike passed on the device.
Read with: `CLAUDE.md` and `architecture.md` in this repo, and, for backend milestones, `../adaptiv/CLAUDE.md` and `../adaptiv/architecture.md`.

> **Hosting change, 2026-12-18 (user decision; adaptiv ADR-011, architecture.md D-4):** the API runs as one **Supabase Edge Function `api`** per Supabase project, not on Cloudflare Workers. Cloudflare's free plan allowed 10 ms of CPU per request, and Home measured 12–13 ms because each subrequest costs about 0.43 ms. In the rest of this plan, read:
> - "Worker" / "Workers" as the Edge Function `api`.
> - `workers/` as `api/` (bundled into `supabase/functions/api/`).
> - `wrangler dev` as `supabase functions serve api`.
> - `wrangler deploy` as `npm run deploy:dev` in `api/`.
> - `wrangler secret put` as `supabase secrets set`.
> - Cron Triggers as pg_cron + pg_net.
> - `adaptiv-api-dev` as the `api` function on `adaptiv-dev`, and `adaptiv-api` as the `api` function on the production project.
> - Cloudflare's limits as Supabase's: 2 s CPU, 150 s wall time, 500k calls a month, and 5 MB per function (20 MB when bundled locally with the CLI; checked 2026-12-24, it was noted as 2 MB before).
>
> The vitest Workers pool is replaced by plain vitest plus a local smoke test against `supabase functions serve`. P-1–P-4 are unchanged. P-6 (FIT on Vercel) is reconsidered in B5.

## 0. How to run this plan

**One milestone per session.** The orchestrating Opus agent:
1. Reads this file, both CLAUDE.md files, both architecture.md files and both TASKS.md files.
2. Confirms the previous milestone is DONE in `TASKS.md` here. If it isn't, it stops and asks.
3. Breaks the milestone's work items into tasks (see §0.2) and presents them (order, acceptance criteria, checks, user actions) for the user's go-ahead. **After the go-ahead it runs all of the milestone's tasks and the close-out without stopping between tasks**, writing each into the right TASKS.md and marking it IN PROGRESS one at a time. It pauses only when it needs the user: a user action, a product decision the plan doesn't settle, a production or destructive change, or a failed check it cannot resolve.
4. Delegates each task to **one Sonnet subagent at a time** (`model: sonnet`), with exact scope, files, exclusions, acceptance criteria and checks, as the CLAUDE.md files define. It never runs two implementation subagents at once.
5. Reviews every task's real diff and check output itself before starting the next task. It fixes small problems directly and sends large ones back to a new subagent.
6. At the end of the milestone runs the milestone's **porting tests** (§0.3 plus the milestone's own list). It records the results in TASKS.md, marks the milestone DONE or BLOCKED, commits, and **stops**. Its report says what was built, what was verified and how, open issues, and the user actions needed before the next milestone.

**Which repo:**
- Milestones B1–B7 are implemented in the private `adaptiv` repo (`../adaptiv`), under a new `workers/` package, and follow `../adaptiv/CLAUDE.md`. Their tasks are tracked in `../adaptiv/TASKS.md` as new phases, using the next free T-numbers there and naming the plan item (for example "T-434 (B1.2)").
- Milestones A1–A8 are implemented in this public repo and follow this repo's CLAUDE.md. Their tasks are tracked in this repo's `TASKS.md`.
- This repo's `TASKS.md` always carries the **milestone status table**, whichever repo the work is in.

**Branches:** one branch per milestone in the repo it changes (for example `feature/B1-workers-foundation` from `development` in adaptiv, and `milestone/A1-foundation` from `main` here). Merge it once the milestone is DONE. Merging to adaptiv `main` and anything that deploys to production needs the user's go-ahead.

**User actions** are listed per milestone. The agent prepares exact steps and waits for them. It never handles passwords, API keys or Apple ID credentials. Secrets go in with `wrangler secret put`, which the user runs in their own terminal.

### 0.1 Fixed decisions (do not revisit without the user)

From `architecture.md` D-1–D-14, plus these, decided by Opus for this plan:

| # | Decision |
|---|---|
| P-1 | **Hono** for routing in the Worker (small, built for Workers). No other runtime dependencies beyond what adaptiv already uses (`@supabase/supabase-js`, `zod`, `@modelcontextprotocol/sdk`, `@axiomhq/js` or a plain `fetch` to Axiom). |
| P-2 | API shape: `GET /v1/views/<name>` for reads, `POST /v1/<area>/<command>` for writes, JSON in and out. Errors use the envelope adaptiv's `viewResponse` already uses (`401 unauthorized`, `400 bad_request` plus zod issue paths, `404 not_found`, `409 conflict`, `500 server_error`). Since B3 (user, 2026-12-21), 400 and 409 answers to writes also carry `message`, the sentence the PWA shows; a 400 may add `details` (a list of sentences). Every response is `Cache-Control: private, no-store`. |
| P-3 | Auth: the app sends the Supabase access token as `Authorization: Bearer`. The Worker verifies it (`auth.getClaims()`), then creates a per-request supabase-js client with that token, so **RLS applies exactly as in the PWA**. The service-role client exists only in cron and MCP paths, and since B4 (user, 2026-12-22) in two user requests that have no write grant, as in the PWA: starting a coach run and saving the Garmin key expiry date. Both run after the token is verified and only for that user's id. |
| P-4 | **Reuse, don't rewrite:** the Worker imports adaptiv's `src/domain`, `src/data` and the existing view loaders through the `@/` alias. Next-only imports are isolated behind small adapters: `server-only` is aliased to an empty module in wrangler, `next/headers` cookies are replaced by the bearer client, and `after()` by `ctx.waitUntil`. Server actions are split into "parse FormData" (stays in Next) and a "validated command" function (shared), so the PWA and the Worker run the same command code. |
| P-5 | Two Workers: `adaptiv-api-dev` (uses the `adaptiv-dev` Supabase project) and `adaptiv-api` (production). Local work runs `wrangler dev` against **local Supabase** (`npx supabase start`, `db reset`, `seed-demo.sql`). Production is only touched in B6. |
| P-6 | Garmin FIT download and parsing stays on Vercel (D-7). The Worker sync calls a secret-authenticated Vercel route for activities that still need their FIT file. After the PWA retires, the Vercel project keeps only that route. |
| P-7 | No push from the server to the app (free account). Rest alarms, the weigh-in reminder and cardio step ends are local notifications. QStash rest alarms and Web Push stay only while the PWA lives. |
| P-8 | The app signs in with plain `URLSession` calls to Supabase Auth (password grant plus refresh), with tokens in the Keychain. No supabase-swift and no third-party Swift packages. |
| P-9 | App configuration (API URL, Supabase URL and anon key) are public values. They are injected in CI from GitHub Actions **variables** into a generated, gitignored `Config.xcconfig`, so no key-shaped string is committed. |
| P-10 | **Screens get checked visually in CI.** GitHub's macOS runner has iOS simulators: a UI-test job runs the app against a fixture-backed mock API and uploads a screenshot of every screen as an artifact, and Opus downloads and reviews them. This replaces the missing local simulator. |
| P-11 | The PWA keeps working, unchanged in behaviour, until A7. Every backend milestone must leave the PWA's tests green. |

### 0.2 Task sizing

Use vertical slices: one subagent task should be a coherent piece, for example "port these 6 view endpoints plus their tests", not one file. Aim for 3–8 tasks per milestone. Opus does config tweaks and fix-ups of a few lines itself.

### 0.3 Porting tests that apply to every milestone

On top of the unit tests each task adds, the agent runs these before it marks a milestone DONE:

1. **adaptiv stays green:** `npm run lint`, `npm run typecheck`, `npm test`, `npm run build` (includes the bundle-secret check) and `npx supabase test db`. A backend milestone that changes shared code must not break the PWA.
2. **API checks** (from B1): `tsc --noEmit` and the test suites in `api/` (unit tests, plus local tests against local Supabase), the local function smoke test, and `npm run build` in `api/`. Record the bundle size; the build fails above 4.5 MB (Supabase's smaller limit is 5 MB).
3. **Secret scan:** gitleaks over the milestone's diff in both repos, plus this repo's pre-commit hook and CI scan. The adaptiv build's `check:bundle-secrets` must pass.
4. **This repo's CI** (from A1): Build, `swift test` for AdaptivKit, the UI-screenshot job, and the secret scan all green on the milestone branch.
5. **Report honestly:** any check that could not run is listed as not run, with the reason.

### 0.4 The parity harness (built in B2, reused afterwards)

`workers/test/parity/` in adaptiv: a Node script that
- starts from a known database: local Supabase after `db reset` + `seed-demo.sql`, with the local dev user (`dev@adaptiv.test`, local-only test credentials from the repo's seed; never a hosted account);
- signs in that user once and sends the same session to the Next app (`npm run dev`, as the `@supabase/ssr` auth cookie) and to the Worker (`wrangler dev`, as a Bearer token);
- **reads:** calls each Next `/api/views/*` route, or the shared loader, and the matching Worker `/v1/views/*` endpoint, and deep-compares the JSON (same keys, values, nulls, ordering);
- **writes:** for each command, resets the database, runs the old server action through Next and snapshots the affected tables; resets again, runs the Worker endpoint with the same input and snapshots again; then diffs the two snapshots, ignoring only generated ids and timestamps, which are listed explicitly per command;
- writes a Markdown report (`workers/test/parity/report.md`, gitignored) that the agent summarizes in the milestone report.

---

## Backend milestones (repo: adaptiv)

### B1 — API foundation and free-plan check
**Goal:** a deployable API skeleton that authenticates the user, talks to Supabase under RLS, and runs within a free plan with acceptable latency.
**Depends on:** nothing.
**History:**
- Built first on Cloudflare Workers (adaptiv T-434–T-436). Home used 13 ms of CPU against the free 10 ms cap, and profiling (T-438) only reached about 12 ms.
- The Supabase spike (T-437) worked, and the user chose Supabase Edge Functions (ADR-011).
- The Hono app, the auth and RLS pipeline, the tests and the parity script carry over.

Work items:
- B1.1–B1.4 (done on Workers, carried over):
  - the Hono app with env validation;
  - bearer auth (P-3), the per-request RLS client, the service-role factory and the error envelope (P-2);
  - log flushing;
  - `GET /v1/health` and `GET /v1/views/home` (P-4);
  - auth and RLS tests with a local-only user B.
- B1.6 (T-440) `api/` package (renamed from `workers/`), with the Cloudflare parts removed:
  - esbuild bundle into `supabase/functions/api/`;
  - `npm run deploy:dev`, which can only target adaptiv-dev;
  - tests on plain vitest;
  - a local smoke test against `supabase functions serve`;
  - the parity script against the local function.
- B1.7 (T-441) Deploy to adaptiv-dev. Measure cold calls (first call after ≥ 16 min idle, 5 rounds) and warm calls (20). If cold calls are slow, add a pg_cron keep-warm ping (a migration, applied to adaptiv-dev only with the user's go-ahead) and measure again. Record the results in `../adaptiv/architecture.md`.

Porting tests:
- `GET /v1/views/home` from the local function (`supabase functions serve`) deep-equals Next `GET /api/views/home` for the seeded dev user.
- 401 for no token, a garbage token, an expired token and a tampered token. A valid token for user B never returns user A's rows.
- The deployed function is under 5 MB.
- On adaptiv-dev, the user's bar (2026-12-18):
  - a cold first call under about 1 s;
  - a warm median around Cloudflare's 175–275 ms;
  - no CPU-limit error (546).

  If it misses, **stop and report** before B2.
- A `grep` of the bundle and the config shows no secret values.

### B2 — Read API (every screen's data)
**Goal:** every piece of data the iOS app needs is readable from the Worker, identical to what the PWA shows.
**Depends on:** B1.

Work items:
- B2.1 Port the existing view routes: home, home/garmin-review, calendar, coach, goals, history, history/garmin, recovery, recovery/garmin.
- B2.2 Pages that load data inside `page.tsx`: extract each into a shared loader (`*-view.ts`, same style as `home-view.ts`), switch the Next page to call that loader with no change in behaviour, and expose it from the Worker. Cover activities and activities/[id], exercises and exercises/[id], records, templates and templates/[id], workouts/[id] (plus what the edit page needs), sessions/[id] (logger state including previous performance), goals/[id] and goals/[id]/plan(/[proposalId]), coach/reports(/[id]), coach/proposals/[id], coach/memory, settings, settings/weight, integrations (sync status), export (dataset list).
- B2.3 Build the parity harness (§0.4), reads part.
- B2.4 Write `../adaptiv/docs/api.md`: every endpoint with its parameters, response shape (from the loaders' TS types), units and nullability. The iOS models in A1 are generated from this.

Porting tests:
- The parity harness's reads report: **every** view endpoint deep-equals the PWA for the seeded user, for today and for at least two other dates or ids per endpoint (a date across a week boundary using the profile's `week_start`, and a day with an overnight sleep session).
- Missing data stays `null` (never `0`), and Garmin-provided scores keep their source labels. Check a seeded day with no sleep data and one with partial wellness data.
- Timezone check: set the seeded profile's timezone to one far from UTC (for example `Pacific/Auckland`) and re-run the calendar, history and recovery comparisons.
- Every PWA page that got a shared loader renders exactly as before. Its existing tests pass, and Opus spot-checks home, calendar, a session and recovery in the browser pane with `seed-demo.sql` data.
- RLS: user B's token gets 404 or empty results for user A's ids on every `[id]` endpoint.

### B3 — Write API, part 1: training
**Goal:** everything needed to plan and log training can be done through the Worker.
**Depends on:** B2.

Work items (server actions, by file in `src/app/(app)/`; each becomes a shared validated command plus a JSON endpoint; P-4):
- B3.1 `sessions/actions.ts`: start, finish logged session (the logger payload), discard, save notes, edit times, save cardio results, copy workout, load performance.
- B3.2 `workouts/actions.ts`: create, revise, reschedule, delete planned, skip, unskip, load ad-hoc sheet, start ad-hoc.
- B3.3 `templates/actions.ts` (save, archive, restore, assign, list assign conflicts, start template) and `exercises/actions.ts` (save, archive, add from catalog, list catalog).
- B3.4 `activities/[id]/actions.ts` (confirm, reject, unlink, link) and the home Garmin-review actions (`garmin-review-actions.ts`).
- B3.5 Parity harness, writes part (§0.4) for all of the above.

Excluded: `rest-alarm` routes (P-7), login actions (the app uses Supabase Auth directly, P-8), push subscriptions, widget tokens.

Porting tests:
- Write parity: for every command, the database snapshot after the Worker endpoint equals the snapshot after the Next server action, starting from the same reset and with the same input. Include at least one invalid input per command, where both reject it, the Worker with 400 and the same zod issue paths.
- **Full logging round trip:** start a seeded planned strength workout through the Worker → finish with sets, RPE, rest and notes → `GET /v1/views/sessions/<id>`, history and records show exactly what the PWA shows for the same session logged through the PWA's path.
- Idempotency and conflicts: calling finish twice doesn't duplicate sets. Rescheduling onto a conflicting day returns the same conflict the PWA shows.
- Authorization: every command with user B's token against user A's ids fails, and nothing changes in the database (snapshot equal).
- Planned and completed stay separate: finishing a session never changes the planned workout's planned fields (snapshot check).

### B4 — Write API, part 2: goals, coaching, settings, integrations
**Goal:** the rest of the PWA's write actions, plus the sync-now trigger.
**Depends on:** B3.

Work items:
- B4.1 `goals/actions.ts` (create, update, change status, make primary, save and delete milestone) and `goals/[id]/plan/actions.ts` and `[proposalId]/actions.ts` (create, cancel and retry plan request; apply, reject and request changes on a plan proposal). Plan requests start coach routine runs (ADR-008): the Worker uses the same `src/lib/coach-runner` code with the routine secrets set as Worker secrets.
- B4.2 `coach/proposals/[id]/actions.ts` (approve, reject) and `coach/memory/actions.ts` (delete), keeping the audit trail rows identical.
- B4.3 `settings/actions.ts`: update settings, create and revoke coach token, coach auto-apply, weekly review and nutrition switches. Excluded: push subscription save and delete (PWA-only).
- B4.4 `integrations/actions.ts`: set key expiry. Sync now is in B5.
- B4.5 Extend write parity to all of these.

Porting tests:
- Write parity for every command, as in B3.
- **Audit trail:** approving and rejecting a proposal through the Worker writes the same audit rows (action, actor, before and after) as through the PWA. Auto-apply policy decisions are identical for the seeded small-change and major-change proposals.
- Coach token: a token created through the Worker works against the existing Next `/api/mcp`, and revoking it through the Worker makes the Next MCP reject it.
- Plan request: creating one through the Worker records a `coach_runs` row. With `COACH_RUNNER` unset locally, the routine fire is skipped the same way as in Next (no network call is made).

### B5 — Jobs on Workers: Garmin sync, weekly review, MCP, export, logging
> **As built (2026-12-22):** in the Supabase Edge Function (D-4), with pg_cron instead of Cron Triggers. FIT files are parsed in the function, so B5.2's Vercel route is dropped (D-7). The user deferred the Garmin parity tests and the live run to the end of the migration (adaptiv T-462); they must pass before B6 switches the sync over.

**Goal:** everything Vercel runs on a schedule or for Claude can run on the Worker. It is built and proven on dev, not switched on in production.
**Depends on:** B4.
**User actions:** add the Garmin, MyNetDiary, coach-routine and Axiom secrets to `adaptiv-api-dev` with `wrangler secret put`, and add the FIT-route shared secret to the Vercel **preview** environment.

Work items:
- B5.1 Garmin sync on a Cron Trigger (`*/10 * * * *`), reusing `src/lib/garmin` with the same tier rules (fast, hourly, daily), backoff and `provider_connections` state, plus `POST /v1/integrations/garmin/sync` (sync now, owner only).
- B5.2 FIT files (P-6): a new secret-authenticated Vercel route in adaptiv that downloads and parses one activity's FIT file and stores the results. The Worker sync calls it for activities still missing their FIT data, within the existing per-tick cap. Measure CPU and subrequests per tier. If the daily tier is over the free limits (10 ms CPU, about 50 subrequests), split it across ticks by resuming from stored state. Record the numbers.
- B5.3 Weekly review on an hourly Sunday Cron Trigger, gated in code to Sunday 18:07 or later in the profile timezone, at most once per ISO week (`coach_runs`), including the MyNetDiary weight read and the existing gate. The weigh-in **push** is not ported (P-7); the app schedules it locally in A6.
- B5.4 MCP server at `POST /v1/mcp`, ported from `src/app/api/mcp/handler.ts`. It already uses `WebStandardStreamableHTTPServerTransport`, so it should port directly. Same coach-token auth and scopes.
- B5.5 CSV export `GET /v1/export/<dataset>` and the client error log `POST /v1/log` (allowlisted events only, as in `/api/log`).

Porting tests:
- **Garmin, fixture-based:** run the Worker sync and the Next sync over the same recorded Garmin responses (the existing test fixtures, plus a recorded multi-day set from `.garmin-data` reduced to synthetic values) into two reset databases. The resulting `provider_*`, activity, sleep and wellness rows are identical.
- **Idempotency:** run the Worker sync twice over the same responses; the second run changes nothing. A revised record (same id, changed value) updates in place and keeps the raw provider record.
- **Overnight sleep:** a sleep session from 23:10 to 06:40 is assigned to the same calendar date by both syncs, in the seeded timezone and in `Pacific/Auckland`.
- **Backoff:** a simulated 429 sets `backoff_until` and the next tick skips, with the same doubling as Next.
- **Live dev run (user present):** one manual sync-now against `adaptiv-dev` with the real Garmin key completes. CPU, wall time and subrequests per tier are recorded and are within the free plan, or the split from B5.2 handles them.
- **Weekly gate, time-based:** unit tests with fixed clocks show it fires at Sunday 18:07 local in winter and summer time (both DST transitions for the profile's zone), never twice in one ISO week, and never on other days.
- **MCP parity:** `tools/list` is identical between Next `/api/mcp` and Worker `/v1/mcp`. Every tool called with the same coach token and arguments against the same reset database returns the same result and writes the same rows. A revoked or wrong-scope token is rejected by both.
- **Export parity:** every CSV dataset is byte-identical between `/api/export/<dataset>` and `/v1/export/<dataset>`.

### B7 — Usage log (runs before B6)
**Goal:** know which screens, buttons and API calls are really used, so that unused ones can be cut and the UI cleaned up (user, 2026-12-24).
**Depends on:** A3 and A6 merged (the app part touches their screens).
**User actions:** approve applying the migration to adaptiv-dev.

How it works (proposed by Opus; confirm when the milestone's tasks are planned):
- **A small table, not Axiom:** one row per day, source and name with a count, in Postgres. Axiom is optional and its retention is not ours to decide, and "never used" needs months of history.
- **Two kinds of counts,** because they answer different questions:
  - **API calls,** counted in the Edge Function by route pattern (`GET /v1/views/goals/:id`), with success or failure. Jobs and each MCP tool are counted too, under their own source.
  - **App features,** sent by the app: screens the user opened, and actions such as "superset made", "log set from the Lock Screen", "widget tapped". Many never reach the API, and an API call alone does not show use: Home, for example, loads the coach and the running workout by itself.
- **Names come from a fixed list** in the code. The report starts from that list, so something that was never used shows as 0 instead of being absent.
- **Never logged:** ids, dates of workouts, values, notes or anything typed (CLAUDE.md §2, adaptiv architecture.md §10). The table has RLS like every user-owned table.

Work items:
- B7.1 Migration (table and one add-to-count function), counting in the API after the response is sent, and `POST /v1/usage` for the app's batches. A repeated batch must not count twice.
- B7.2 The app counts features on the device and sends them in batches. A failed send is kept for later, and counting never delays or fails a screen, a set or Finish. UI tests and the mock send nothing.
- B7.3 **Error reports:** the app does not call `POST /v1/log` today, so failures on the phone are invisible. Send `client.error` and `client.write.rejected` as that route allows (error class and screen only).
- B7.4 `npm run usage:report` in `api/`: every route and feature with its count, first and last use, sorted by least used, with never-used ones first. Each name carries a mark for "rare by design" (restore, sign-out, key date, error paths), so that those are not cut by mistake.

Tests: each route pattern in the API is on the list (a new route without a name fails the test); a failing usage write does not change the answer or its status; the same batch twice counts once; user B cannot read or add to user A's counts; no id or typed text can get into a name.

**The review is A7.0**, after real daily use. Counts from adaptiv-dev are testing, not use, and do not count for it.

### B6 — Production cutover of jobs and integrations
**Goal:** the production Worker runs the Garmin sync, weekly review and MCP. Vercel stops running them. The PWA keeps working.
**Depends on:** B5, B7 (user, 2026-12-24), and **explicit user authorization** (production change).
**User actions:** set the production Worker's secrets, add the FIT secret to Vercel production, and update the Claude routine and connector MCP URLs to the Worker's.

Work items:
- B6.1 Deploy `adaptiv-api` (production). Smoke-test read-only endpoints with the user's own session token, which the user pastes into the agent's script locally and which is never committed or logged.
- B6.1b After the migrations, run adaptiv's `supabase/clear-exercises.sql` once on production, with the user's go-ahead (T-177): the exercise list starts over, workouts and logged sets stay.
- B6.2 Cutover runbook, executed with the user: enable the Worker cron, then delete the QStash Garmin and weekly schedules (keep QStash rest alarms for the PWA), then switch the routine and connector MCP URLs. Write the rollback steps first (re-create the QStash schedules from `scripts/qstash-schedule.mjs`).
- B6.3 Update both architecture docs (system diagram, scheduled jobs, environment variables) and `docs/production-deploy.md`.

Porting tests:
- After cutover: two consecutive Worker cron ticks succeed in production, the PWA integrations page shows a fresh last-sync time, and no QStash Garmin deliveries occur (Upstash console, checked by the user).
- One coach routine run (triggered by the user) completes against the Worker MCP URL.
- The PWA still works end to end: the user logs one real workout in the PWA, and it appears in `GET /v1/views/history` on the production Worker.
- The rollback steps are written down and were dry-read by the user before cutover.

**Added 2026-12-24 (check before the first daily use):**
- **Backups.** The free plan has none. Before real data goes in: a scripted `supabase db dump` of production to a place outside both repos (they must never hold it), run on a schedule, and one restore tried into a local database. The one dump in T-469 is not enough.
- **The project must stay awake.** Supabase pauses a free project after a week of low activity and allows two active projects. Check after a week that the sync keeps it active.
- **A production build of the app:** the GitHub variables `PROD_API_URL`, `PROD_SUPABASE_URL` and `PROD_SUPABASE_ANON_KEY` do not exist yet.
- **One app, one source:** dev and production builds have the same bundle ID and SideStore source, so the next dev release would replace the daily app. From the first production release, only production builds go into the source.
- **Cold starts** were never measured on the hosted function (7.6 s in the only quick run). Measure on production, and add the keep-warm ping if needed.
- **Migrations:** B7 adds one, so T-469 can no longer expect `20261216100000` to be the only one pending. A8.0's migrations are included if A8 is done first.

---

## App milestones (repo: adaptiv-ios)

Shared rules for A1–A8:
- **Screens follow the PWA's information and behaviour, with an iOS look (D-12):** same data, same units, same missing-data rules, same date boundaries. Show Garmin scores as Garmin's.
- Every screen handles loading, empty, error and signed-out states.
- Every network type lives in AdaptivKit and is decoded from **real JSON fixtures recorded from the Worker** (local `wrangler dev` with seed-demo data), committed under `AdaptivKit/Tests/AdaptivKitTests/Fixtures/` (recorded with `scripts/record-fixtures.mjs`). Fixtures must contain no personal data: they come from the synthetic seed only.
- **App porting tests for every A milestone,** on top of §0.3:
  1. **Decode tests:** every endpoint the milestone uses has a fixture-decoding test, including a fixture with nulls where data is missing.
  2. **Formatting parity:** unit tests for the Swift ports of `src/domain` display logic used by the milestone (durations, units, week ranges, time formats). Their test cases are copied from the TS tests (`*.test.ts`) and must produce the same strings.
  3. **Screenshot review:** the CI UI-test job captures each new screen against the fixture mock API (the essentials only, in light mode, since 2026-12-24; CLAUDE.md §4). Opus compares them with the PWA rendering the same seed data in the browser pane (`npm run dev` in adaptiv with `seed-demo.sql`). Every number, date, label and empty state must match. Differences are fixed or listed as deliberate.
  4. **On-device checklist** for the user, kept short, for what the simulator can't prove (Live Activities, notifications, widget, SideStore update). Opus never marks those items passed without the user's confirmation.
  5. **Release:** run the Release workflow, confirm the source offers the new version (version patch = build number), and the user updates without losing data.

### A1 — App foundation
**Depends on:** B2 (API docs and read endpoints on `adaptiv-api-dev`).
**User actions:** add the GitHub Actions variables (P-9) for dev; install the Swift toolchain on Windows if the agent's steps need the user's terminal.

Work items:
- A1.1 (was T-105) Swift toolchain on Windows. `AdaptivKit` Swift package (no UIKit, SwiftUI or ActivityKit) with models, an API client (async/await, typed errors matching P-2) and the auth client (P-8: sign-in, refresh, sign-out, Keychain storage). `swift test` runs locally if the toolchain works, and in CI always.
- A1.2 Config injection (P-9) and an environment switch (dev or production builds).
- A1.3 App shell: sign-in screen, tab bar mirroring the PWA's navigation, theme from the PWA's colours (`src/app/globals.css`), shared loading, empty and error components. The spike screens are removed. `Shared/AppGroup.swift` is kept (method a verified on the device).
- A1.4 CI: `swift test` job; UI-test job with a fixture mock API (a `URLProtocol` stub in a UI-test launch mode) that uploads screenshots.

Porting tests: the shared list, plus sign-in, token refresh after expiry and sign-out tested against the auth client with a stubbed Supabase Auth. The refresh token is never written to UserDefaults or logs (test it). On-device: sign in to `adaptiv-api-dev`, kill the app, reopen, still signed in.

### A2 — Today, calendar and planning
**Depends on:** A1, B3.
Work items: Today/Home (including the Garmin review card), Calendar (month and day, planned vs completed, skipped and replaced states), workout detail, create, revise, reschedule, skip and delete, templates (list, detail, edit, assign, start), and the exercise picker.
Porting tests: the shared list, plus: for 3 seeded weeks, the calendar's planned and completed markers per day equal the PWA's. Creating, rescheduling and skipping a workout in the app produces the same `GET /v1/views/calendar` JSON as doing it in the PWA from the same reset (the agent runs both paths through the API). Week start follows the profile's `week_start`.

### A3 — Logging and Live Activities
**Depends on:** A2.
Work items:
- A3.1 Strength logger: sets, reps, weight, RPE, rest, notes, previous performance per exercise, and add, remove and swap exercises. Local session draft, like the PWA's `local-log-store`, so a killed app loses nothing, finished through the B3 endpoint.
- A3.2 Cardio session: live steps and results entry.
- A3.3 Rest timer: local notification at rest end (P-7), and the **rest-timer Live Activity** (was T-102) with +30 s and skip `LiveActivityIntent`s.
- A3.4 **Active strength workout Live Activity**: current exercise, set and target, with a "log set" intent that updates the local draft.
- A3.5 Cardio intervals: the **cardio Live Activity** with a Next button, and a local notification when a timed step ends (`architecture.md` §6). The T-103 `HKWorkoutSession` spike was dropped with HealthKit (user decision, 2026-12-23).
Porting tests: the shared list, plus:
- **Logging round trip:** log a seeded workout in the app (UI test against the dev Worker, or the API client in a test); the resulting session, history and records JSON equals the PWA-logged reference from B3's round-trip test.
- The draft survives the app being killed mid-workout (UI test: terminate and relaunch).
- On the device: the rest Live Activity counts down on the Lock Screen and in the Dynamic Island, +30 s and skip work while the phone is locked, and the end-of-rest notification fires with the phone locked. The strength Live Activity's "log set" works from the Lock Screen. The cardio activity advances with Next while the phone is locked, and a notification fires when a timed step ends.

### A4 — History, activities, exercises and records
**Depends on:** A3.
Work items: history (list and filters), Garmin activities list and detail (MapKit route, laps, splits, best efforts), activity linking, exercises list and detail, records.
Porting tests: the shared list, plus: activity detail numbers (distance, pace, HR, laps) match the PWA for 3 seeded activities, including one without GPS and one without HR. The map route's point count equals the stored track's downsampled count. Units follow the profile setting.

### A5 — Recovery, goals and coach
**Depends on:** A4, B4.
Work items: recovery overview and history with Swift Charts (sleep, stages, HRV, RHR, stress, Body Battery, and training alongside), goals list and detail, milestones, plan requests and proposals (apply, reject, request changes), coach reports, proposals (approve, reject), memory.
Porting tests: the shared list, plus: for 14 seeded days every chart's series values equal the recovery view JSON. Gaps show as gaps, not zeros. An overnight sleep sits on the same date as in the PWA. Approving and rejecting proposals in the app writes the same audit rows as in the PWA (via B4's parity).

### A6 — Settings, integrations, export, weight and the weekly widget
**Depends on:** A5, B5 (on dev).
Work items: settings (profile, units, timezone, week start, coach switches, coach token create and revoke), integrations (Garmin sync status, last success, actionable errors, sync now, key expiry), CSV export via the share sheet, the weight page, the weekly weigh-in as a local notification (P-7), and the **native weekly widget**, replacing the spike widget. The widget's numbers come from the same week summary as the PWA's PNG widget (the app writes it to the App Group, and the widget reloads it).
Porting tests: the shared list, plus: the widget's week numbers equal the PWA widget's for 3 seeded weeks, including the "+N untimed" and incomplete-portion cases. The export files are byte-identical to `/v1/export`. On the device: the widget updates after finishing a workout, and the weigh-in notification arrives at the set time.

### A8 — UI redesign (runs before A7)
**Goal:** the app looks and moves as the approved mockups, with the data, rules, workout log and Live Activities of A1–A6 unchanged (user, 2026-12-24).
**Depends on:** A3 and A6 merged and their device checks passed, so that logging faults and design changes are not mixed up. B7, so that new screens get their feature names from the start.
**Design source:** the private canvas `claude.ai/artifact/HGaBeHTWUTXPfuXTPWohxL` (pages Flow, Home, Recovery, Calendar, Goal, Workouts, Lifting, Cardio, Settings, New records, Widgets), light and dark. The mockups are HTML and are rebuilt in SwiftUI. Their numbers are made up. Decisions made in the design chats win over an older board; for example no RPE anywhere on cardio, although the New records run page still shows it.

**One stage per session, in order, each with a release for the phone.** They share the navigation, theme and test mock, so they do not run side by side.
- A8.0 **API additions** (repo adaptiv), below, with their models and fixtures.
- A8.1 **Foundation:** reference pictures of the approved boards; DM Sans (its licence goes with it); the new colours, which replace the PWA's tokens, so undesigned screens change with them; sport icons; the floating nav bar, underlined tabs, filter pills, centred popup, number-with-label row, hairline row and minimised workout bar. A gallery screen in the UI tests shows them all.
- A8.2 **Home, Recovery and Goal,** with the swipe down and up. The riskiest gestures, so they are tried on the phone early.
- A8.3 **Calendar, Workouts and the create pages.**
- A8.4 **Lifting, then Cardio, then New records** (full screen after Finish for one rep maxes and cardio; late Garmin records on the next open, once each).
- A8.5 **Settings, widgets and the screens without a design,** which get the new components and no more until A7.0 shows whether they are used.

**Missing in the API for the designs:**

| Design | Missing |
|---|---|
| Goal | Hours done per week; weekly bars for a plan without the coach; the user's own picture. The built-in pictures are files of the web app and must move into the app before it is retired |
| Calendar heat map | Minutes per day over 6 months (today: an effort level) |
| Workouts and Exercises lists | Planned time and set count; "last time" per exercise |
| Insights | The last 6 times of a workout; distance per week |
| Cardio | "Last time" per step |
| Garmin tab, Recovery | Body Battery change per workout; Body Battery at the end of the day (today: the day's low). Left out if Garmin does not give them, never estimated |
| Notes | Fatigue 0 (the database allows 1 to 5; needs a migration) |

**Screens without a design:** History, Coach with its reviews, proposals and memory, Garmin activities and their review, goal create and edit, plan request and review, exercise detail, weight, assigning and rescheduling, supersets and other changes while logging, sign-in. The new nav bar has no Goals tab and no More list, so nothing may lose its way in: until the user decides, Coach and History open from Settings, and goal setup from the Goal page. Planning a workout for a day keeps today's flow in the new style, because the new create pages only make general workouts.

Porting tests: the shared list, except that screenshots are compared with the reference pictures instead of the PWA; every screen reachable before A8 is still reachable; all Swift tests of A1–A6 pass unchanged unless the design changes the rule; loading, empty, error and large-text states of every redesigned screen. On the device: the swipes, the minimised workout, and a full lifting and cardio workout from start to Finish.

### A7 — Parity review and PWA retirement
**Depends on:** A8, B6, and the user's go-ahead after using the app daily for at least one week.
Work items:
- A7.0 **Usage review (B7):** run the usage report over the daily use on production. Aim for four weeks, since plans, goals and exports are used rarely. Opus lists what was never or hardly used with a keep, hide or cut proposal; the user decides each one. A cut removes the screen, its API route, its fixtures and its tests together, and no stored data.
- A7.1 Full parity audit: every PWA route from `src/app/(app)` is mapped to its iOS screen or listed as intentionally dropped, with the user's agreement.
- A7.2 Release 1.0 (`MARKETING_VERSION` 1.0) through the SideStore source.
- A7.3 Retirement in adaptiv, only with explicit authorization: remove the Next frontend pages and PWA-only routes (rest alarms, Web Push, widget PNG, manifest and service worker), keep the Vercel FIT route (P-6) and shared `src/domain` and `src/data`, and delete the QStash rest-alarm usage. Update both architecture docs and both CLAUDE.md files.
Porting tests: §0.3 in both repos; every remaining Worker parity test still passes, now with the Next side replaced by recorded golden files captured before removal; the production Worker keeps syncing for 48 hours after retirement; the user confirms on the device that every daily flow works.

## Milestone order

B1 → B2 → B3 → B4 → B5 → A1 → A2 → A3 → A4 → A5 → A6 → B7 → A8 → B6 → A7 (changed 2026-12-24; it was B6 before A1). B6 only needs B7, so it can move ahead of A8 if the user wants real data sooner.

A1 only needs B2. If the user wants to start the app sooner, A1 can run after B2, before B3. The agent asks before changing the order.
