# Adaptiv iOS — Tasks

Statuses: NOT STARTED, IN PROGRESS, BLOCKED, IN REVIEW, DONE. Only Opus sets DONE.

The migration runs milestone by milestone from [docs/migration-plan.md](docs/migration-plan.md). This file holds the milestone status table and the tasks of app milestones (A1–A8). Backend milestone tasks (B1–B7) are tracked in `../adaptiv/TASKS.md` (see the plan, §0).

## Milestones

| Milestone | Repo | Summary | Status |
|---|---|---|---|
| B1 | adaptiv | API foundation and free-plan check (Supabase Edge Function since 2026-12-18) | DONE (2026-12-18; hosted cold/warm latency not measured, user decision) |
| B2 | adaptiv | Read API for every screen, plus the parity harness | DONE (2026-12-21; merged into `development`; signed-in calls and latency on adaptiv-dev not run; one older speed test fails, see adaptiv TASKS.md) |
| B3 | adaptiv | Write API, part 1: training (sessions, workouts, templates, exercises, activity links) | DONE (2026-12-22; merged into `development`; signed-in calls and latency on adaptiv-dev not run; one older speed test fails, see adaptiv TASKS.md) |
| B4 | adaptiv | Write API, part 2: goals, coaching, settings, integrations | DONE (2026-12-22; merged into `development`; signed-in calls and latency on adaptiv-dev not run; two older tests fail under load or on speed, see adaptiv TASKS.md) |
| B5 | adaptiv | Jobs in the Edge Function: Garmin sync, weekly review, MCP, export, log (on dev) | DONE (2026-12-22), except Garmin sync testing, deferred by the user to the end of the migration (adaptiv T-462); needed before the B6 cutover |
| B6 | adaptiv | Production cutover of jobs and integrations | NOT STARTED (waits for B7; production database paused) |
| B7 | both | Usage log of API calls and app features, error reports; before B6 | IN REVIEW (2026-12-24; app part on `main`, API part on adaptiv `feature/B7-usage-log`; open: migration and deploy to adaptiv-dev) |
| A1 | adaptiv-ios | App foundation: AdaptivKit, sign-in, shell, CI screenshots | DONE (2026-12-22; merged into `main`, released as 0.1.4 for dev; run ahead of B5 and B6, user decision; adaptiv database tests not run) |
| A2 | adaptiv-ios | Today, calendar and planning | DONE (2026-12-23; merged into `main`, released as 0.1.5 for dev; run ahead of B6, user decision) |
| A3 | adaptiv-ios | Logging and Live Activities | IN REVIEW (2026-12-24; merged into `main`, released as 0.1.8 for dev; device checks wait for the user; run ahead of B6, user decision) |
| A4 | adaptiv-ios | History, activities, exercises and records | DONE (2026-12-23; merged into `main`, released as 0.1.6 for dev; device checks passed, confirmed by the user; run before A3, user decision) |
| A5 | adaptiv-ios | Recovery, goals and coach | DONE (2026-12-23; merged into `main`, released as 0.1.7 for dev; device checks passed, confirmed by the user; run ahead of A3 and B6, user decision) |
| A6 | adaptiv-ios | Settings, integrations, export, weight, weekly widget | IN REVIEW (built in parallel with A3 and ahead of B6, user decision; A3 merged in 2026-12-24; merged into `main` and released as 0.1.9 for dev on 2026-12-24; open: device checks) |
| A7 | both | Usage review, parity review and PWA retirement | NOT STARTED |
| A8 | both | UI redesign from the approved mockups; before A7 | NOT STARTED |

## Phase 0 — Repository setup (DONE)

| ID | Task | Status |
|---|---|---|
| T-001 | CLAUDE.md, architecture.md, TASKS.md, README | DONE |
| T-002 | Claude deny rules for secret files and PreToolUse secret hook on Edit/Write | DONE |
| T-003 | gitleaks pre-commit hook and gitleaks CI workflow | DONE |
| T-004 | Public GitHub repo, secret scanning and push protection on | DONE |

## Phase 1 — Spikes

| ID | Task | Status |
|---|---|---|
| T-101 | SideStore pipeline: XcodeGen app + widget extension + App Group, unsigned CI build, ad-hoc signing with entitlements, GitHub Release, SideStore source on Pages, install, refresh and update on the phone | DONE |
| T-102 | Rest-timer Live Activity | Moved to A3.3 |
| T-103 | Cardio step advance in the background (`HKWorkoutSession` under SideStore) | Dropped: HealthKit is not used (user decision, 2026-12-23) |
| T-104 | Workers free-plan check | Moved to B1.5 and B5.2; Workers dropped 2026-12-18 (D-4) |
| T-105 | Swift toolchain on Windows and AdaptivKit | Moved to A1.1 (T-106) |

### T-101 results (on device, 2026-12-17)

What the spike established (full spec in git history, commit e920599):
- **Install:** SideStore installs Adaptiv from `https://patrickmenninger.github.io/adaptiv-ios/source.json`.
- **App Group:** the app finds its re-signed group by method **a** (reading `embedded.mobileprovision`). The widget extension reads the same timestamp from shared defaults and from the shared file.
- **Refresh:** manual refresh works with WireGuard + EMProxy, after the fix in `docs/sidestore-setup.md` §5 (Start EMProxy; Device IP `10.7.0.1`).
- **Updates:** they work once the version itself increases. SideStore's `InstalledApp.hasUpdate` ignores the build number, so releases use `<major>.<minor>.<build>`. Update 0.1.0 → 0.1.3 kept the app's data.
- **Setup quirks:** setup needed the Apple sign-in workaround (`docs/sidestore-setup.md` §3a) and the UDID fix (§5).
- **App IDs:** SideStore reports 2 App IDs in use. Its source counts an app's App IDs as 1 + its extensions, so whether the widget takes a slot of its own is unconfirmed. Plan for SideStore + Adaptiv + one extension = 3 (D-11). Not blocking.
- **Still to observe:** whether background refresh happens on its own over a day on Wi-Fi with the tunnel on. Not blocking.

## Milestone A1 — App foundation (approved 2026-12-22)

Plan: `docs/migration-plan.md` A1, §0.3 and the shared A-milestone rules. Branch `milestone/A1-foundation` from `main`, in the worktree `.claude/worktrees/A1-foundation`. The go-ahead covers T-106–T-111 without stops and pushing this branch. Merging to `main` and releasing need a separate go-ahead.

While B4 is running, `../adaptiv` is read-only for A1: no edits, branch switches, builds or database changes. T-109's recording and T-110's PWA comparison wait for B4 to close.

Decisions:
- **A1-1** Models are added with the screens that use them. A1 has Home and Settings only.
- **A1-2** Sign-out uses `scope=local`, so it ends only the phone's session. The PWA's sign-out ends all of them.
- **A1-3** System font, and the theme follows iOS. The theme picker comes with Settings (A6).
- **A1-4** The spike widget stays until A6, so the extension and its App ID do not change. The spike app screen goes.
- **A1-5** Public configuration comes from the GitHub variables `DEV_API_URL`, `DEV_SUPABASE_URL`, `DEV_SUPABASE_ANON_KEY` (later `PROD_…`).

**Checks for every task:** local `swift test` in `AdaptivKit`; CI Build and Secret scan green on the pushed branch, plus the `swift test` job from T-107 and the UI-test job from T-110; Opus reads the diff.

### T-106 (A1.1) AdaptivKit core — DONE (2026-12-22)
- **Scope:** the `AdaptivKit` package: API client, auth client, session storage, and ports of `units`, `time-format`, `duration-text`, `lib/dates` and `calendar/dates` with their tests.
- **Excluded:** endpoint models, app target, `project.yml`, workflows, config injection, view cache.
- **Acceptance:** no UIKit, SwiftUI, ActivityKit or third-party imports; errors match `docs/api.md`; an expired token is refreshed before use; parallel requests share one refresh; a 401 refreshes and retries once; a refused refresh signs out, a network failure does not; the session is stored only in the Keychain and no token appears in UserDefaults, logs or descriptions; ported tests give the same strings as the TypeScript cases.
- **Result (Opus):** all sources read; `swift test` 69 passed on Windows (Swift 6.4.4, no Keychain) and 70 passed in CI on macOS (Swift 6.3.3), including the Keychain test. Build and Secret scan green on `a821adc`. The CI `swift test` job was added here so the Keychain store got compiled.
- **Known:** signing out with an expired access token may be refused by the server; the phone is signed out anyway and drops its refresh token.
- **For T-109:** `JSONEncoder` writes UUIDs in upper case and leaves out nil fields; the API wants lower case and, for some fields, an explicit `null`.

### T-107 (A1.2, A1.4) Config injection and `swift test` in CI — DONE (2026-12-22)
- **Scope:** generated, gitignored `Config.xcconfig`; dev/prod switch; the app links AdaptivKit (the `swift test` job came with T-106).
- **Acceptance:** the build fails on a missing or malformed value and on a secret or service-role key; no config value is committed; a release says which environment it targets.
- **Result (Opus):** diff read; 14 generator tests and 78 Swift tests pass on Windows, 79 Swift tests in CI. Build and Secret scan green on `ce6b585`; the built app's Info.plist holds exactly the dev values and the widget's holds no key.
- **Not run:** the Release workflow with its new environment choice (only runs from `main`; T-111).

### T-108 (A1.3) App shell — DONE (2026-12-22)
- **Scope:** sign-in, Home/Calendar/Goals/More tabs, theme from `globals.css`, shared loading, empty and error components, spike screen removed.
- **Acceptance:** colours equal the PWA tokens in light and dark; sign-in messages match the PWA; screens not built yet say so; `Shared/AppGroup.swift` and the widget extension are kept.
- **Result (Opus):** all app code read; the 36 colour tokens equal `globals.css` in both modes (scripted comparison); 87 Swift tests pass on Windows and 88 in CI. Build and Secret scan green on `84d8ade`.
- **Deliberate differences from the PWA:** More has no "Widgets" row until A6; unbuilt screens point to the web app; tabs use SF Symbols.
- **Not verified yet:** how anything looks or behaves on screen (T-110 and the device checklist).

### T-109 (A1.1) Fixtures, Home and Settings models, view cache — DONE (2026-12-22)
- **Depends on:** B4 closed (it closed on 2026-12-22). The local database already holds the synthetic seed, so recording signs in and sends GETs only: no reseed or reset.
- **Scope:** fixture recorder; models; per-user device cache; profile shown in More.
- **Acceptance:** recorded and null-case fixtures decode, from the synthetic seed only; missing stays nil; the cache is cleared on sign-out and never holds Garmin activity data (adaptiv P34-2).
- **Result (Opus):** every fixture read in full (fictional data only); models compared with `docs/api.md`; 119 Swift and 19 script tests pass on Windows, 120 Swift tests in CI. Build and Secret scan green on `1ff3655`.
- **Difference from the plan:** no recorded "empty" user, because the second local user's password can only be set by writing to the database. Missing-data cases are made in the tests from the recorded files.
- **Known:** if cache files cannot be removed at sign-out, that is logged, not shown.

### T-110 (A1.4) UI tests and screenshots — DONE (2026-12-22)
- **Scope:** `URLProtocol` mock in a UI-test launch mode; CI job uploading light and dark screenshots.
- **Acceptance:** sign-in, tabs, error state and sign-out are covered; Opus reviews every screenshot against the PWA; the mock is not in Release builds.
- **Result (Opus):** 11 UI tests pass in light and in dark mode; all 60 screenshots reviewed. Sign-in and More compared with the PWA running from an exported copy of `adaptiv`. Build and Secret scan green on `0ddd224`.
- **Found by the review:** the first dark screenshots were light, so each appearance is now its own CI job and each screenshot checks its mode. Sign in and Try again used the wrong button colour (fixed).
- **Precaution, not reproduced:** the profile card's load task moved to a stable container, so a failed load cannot restart it.
- **Known:** the CI simulators run iOS 26 only.

### T-111 Close-out (Opus) — DONE (2026-12-22)
- **Scope:** plan §0.3, A1 porting tests, docs, then the user's go-ahead for merge and release, and the on-device checklist (update in SideStore; sign in; kill and reopen; still signed in). A1 stays IN REVIEW until the user confirms the device checks.
- **Checks (2026-12-22):**
  - This repo: CI green on `0ddd224` (Build, 121 Swift tests, 22 script tests, UI tests in both modes, Secret scan); gitleaks over `origin/main..HEAD` finds nothing.
  - A1 porting tests: sign-in, refresh after expiry, sign-out, and no token in UserDefaults or in the text of any auth object pass with a stubbed Supabase Auth.
  - adaptiv, on an exported copy of `development` (`55fc6d2`): lint, typecheck, build (`check-bundle-secrets: OK`), `api/` typecheck, 524 unit tests and build (1,009,371 B) pass. `npm test`: 3654 pass, 2 fail, the same two as at B4: the `report-markdown` speed test (also alone, 1214 ms against 1000) and the `datasets` runaway guard (passes alone).
- **Not run:** `supabase test db`, the `api/` local tests and the function smoke test, because B5 was using the local database and A1 changes nothing in adaptiv; and iOS 18 (the CI simulators run iOS 26).
- **Lost tap in CI:** on `0c8f300` (docs only) one light UI test failed. The screen recording shows no change at all after the tap on Try again, on a cold and very slow simulator, so the tap was lost. A failed UI test now runs once more and leaves a warning.
- **User, 2026-12-22:** sign-ups are off for adaptiv-dev; SideStore refreshes both apps again.
- **Released:** `main` fast-forwarded to `725fe42` (CI green, no test repeated) and Adaptiv 0.1.4 published for dev. The published ipa holds the dev API URL and no UI-test mock.
- **On-device checks, confirmed by the user (2026-12-22):** updated in SideStore; signed in; the profile shows under More; still signed in after closing and reopening; the unbuilt tabs say so; signed out, and still signed out after reopening.

## Milestone A2 — Today, calendar and planning (approved 2026-12-22)

Plan: `docs/migration-plan.md` A2, §0.3 and the shared A-milestone rules. Branch `milestone/A2-planning` from `main`, in the worktree `.claude/worktrees/A2-planning`. The go-ahead covers T-112–T-119 without stops, and commits and pushes to this branch. Merging, releasing and production are not covered.

`../adaptiv` is read-only for A2 while B5 runs: no edits, branch switches or builds there. Resets of the **local** database need the user's "database free" first.

Decisions (user, 2026-12-22):
- **A2-1** Start works now and opens a simple "in progress" screen that points to the web app and offers Discard. The logger is A3.
- **A2-2** Home is one scrolling page, not the PWA's pull-down and swipe-up panels. The detailed recovery charts come in A5.
- **A2-3** No goal photo: its address is on the web app's origin, which the app does not hold. A plain coloured header instead.
- **A2-4** Calendar answers stay in memory, because `done` carries Garmin activity values (adaptiv P34-2).
- Sessions, activities, exercise pages and full goals show "coming later" screens until A3–A5.

**Checks for every task:** local `swift test` in `AdaptivKit`; script tests; CI Build (with Swift tests and light-mode UI tests) and Secret scan green on the pushed branch; Opus reads the diff and reviews new screenshots. Dark mode and large text run once, in T-119 (`full` input of the Build workflow).

**Faster checks (user, 2026-12-22):** the UI tests for unskip, a lost answer that was not saved, a lost delete answer, and the profile's offline copy were removed. The next task may start while CI runs; none is DONE before its CI is green.

### T-112 Data layer, fixtures and mock server — DONE (2026-12-22)
- **Scope:** models and calls for every read and write A2 uses; encoding rules (lower-case UUIDs, explicit `null`); recorded fixtures; a UI-test mock that answers these routes from fixtures.
- **Excluded:** screens, display formatting, builder logic.
- **Acceptance:** a decode test per endpoint, including missing values; request bodies match `docs/api.md`; a write without an answer is never resent and is reported as uncertain; Calendar, Garmin review, workout detail and template detail cannot be stored in `ViewCache`.
- **Result (Opus):** diff and fixtures read (fictional data only); 178 Swift and 26 script tests pass on Windows, 179 Swift tests in CI; Build, UI tests in both modes and Secret scan green on `e13ebe4`.
- **Notes for later tasks:** stored cardio steps are not in order, so sort by parent and position; `docs/api.md` calls the calendar's `consistency.percent` 0 to 100, but it is a fraction (fix in adaptiv once B5 is closed); the seed has no running session, so UI tests give one with a route body.

### T-113 Home — DONE (2026-12-22)
- **Scope:** Home as one page (A2-2): recovery summary, today, week volume, goal, notices, Garmin review card and sheet with its four actions, active-workout bar.
- **Excluded:** recovery charts, goal pages, the Start sheet's builders (T-118).
- **Acceptance:** numbers and labels equal the PWA; each part handles missing data alone; ported tests give the same strings.
- **Result (Opus):** diff read; screenshots compared with the PWA's source in light and dark, large text included. Every UI test passed in both modes on `a69e593`; the later label fix (`76b25b4`) was checked on its screenshots, and its one red test was a simulator screenshot timeout that passed on the next run.
- **Differences from the PWA:** Apple's symbols instead of the drawn logos, all of today's workouts are listed, a single-week plan phase shows only its first word.

### T-114 Calendar — DONE (2026-12-22)
- **Scope:** week and month views, day sheet, effort shades, consistency, Garmin review lines.
- **Acceptance:** markers equal the PWA for 3 seeded weeks; week start follows the profile; days not loaded never show as empty.
- **Result (Opus):** diff read; CI green on `498d9dc` (22 UI tests in light and in dark, 246 Swift tests); screenshots reviewed in both modes, large text included. Markers, summaries and totals equal the output of the PWA's own code for the five weeks of the recorded month (`CalendarParityTests`). CI found one bug, fixed: a week that failed to load lost its name.
- **Not covered:** a Sunday week start has Swift tests but no UI test.

### T-115 Workout detail and actions — DONE (2026-12-22)
- **Scope:** strength and cardio detail; start, reschedule, skip, unskip, delete; the "in progress" screen with Discard (A2-1).
- **Acceptance:** delete names what is lost; a 409 shows the server's sentence and reloads; an uncertain write reloads before any error is shown.
- **Result (Opus):** diff read; Build, light UI tests and Secret scan green on `48a0c07`; light screenshots reviewed. Dark mode and large text are checked in T-119.

### T-116 Strength builder and exercise picker — DONE
- **Scope:** create on one or several days, edit, picker with library and catalog.
- **Acceptance:** ported builder and picker tests pass; an edit keeps row ids; leaving with unsaved changes asks first.
- **Differences from the PWA:** an untouched duration keeps its stored seconds (the PWA rounds to 0.1 minute); the form is checked in the app first, with the server's words; the builder hides the tab bar, so that no tab can drop the form; the links to exercise pages and the library come in A4.
- **No UI test:** a 409 while saving, and creating on several days (both have Swift tests for their rules only).

### T-117 Cardio builder — DONE
- **Scope:** steps, repeats, targets, units; create and edit.
- **Acceptance:** as T-116; conversions equal the PWA.
- **Differences from the PWA:** an untouched distance, pace or duration is sent back as stored (the PWA rounds it in miles); target metrics this build does not know are kept (the PWA drops them); a workout with an unknown sport cannot be edited here.
- **No UI test:** moving steps, and the exercise of a step in "other" workouts (their rules have Swift tests).

### T-118 Templates and Start workout sheet — DONE
- **Scope:** list, detail, create, edit, archive, restore, assign with conflicts, start; the Start workout sheet on Home and Calendar.
- **Acceptance:** conflicts offer add or replace; nothing starts while a workout is running.
- **As the PWA:** the Start sheet offers the five types and "Replace" for today's planned workouts; planned and general workouts start from their own screens. General workouts are stored without row ids, so an edit has none to keep.
- **No UI test:** creating, editing, archiving and restoring a general workout, and starting from the calendar's day sheet.

### T-119 Close-out (Opus) — DONE (2026-12-23)
- **Scope:** the full UI run (dark mode and large text) with its screenshots reviewed, plan §0.3, A2 porting tests (calendar markers for 3 weeks; create, reschedule and skip give the PWA's calendar JSON from the same reset; week start), docs. Merge, release and device checks need the user.
- **Checks (2026-12-22):**
  - A2 porting tests, on the local database: seven creates (strength and cardio), a reschedule and a skip with AdaptivKit's own request bodies give exactly the calendar JSON (week and month) that the PWA's actions give from the same reset. The calendar view follows `week_start` 0 and 1. The markers of a whole recorded month equal the PWA's code (`CalendarParityTests`).
  - adaptiv, on an exported copy of `development` (`291e773`): lint, typecheck, build (`check-bundle-secrets: OK`), `supabase test db` (2386), and in `api/` typecheck, build, 620 unit tests, 133 local tests and the function smoke test pass. `npm test`: 3691 pass, 1 fails, the `report-markdown` speed test as at B4 and A1 (1335 ms against 1000).
  - This repo, on `933048a`: the full run (51216398940) is green: Build, 391 Swift tests, 27 script tests, UI tests in light and dark mode with large text. Secret scan green; gitleaks over the branch finds nothing. The dark and large-text screenshots of T-115 to T-118 were reviewed.
  - The API bundle is 1,899,065 B of the free plan's 2 MB (1,009,371 B at A1).
- **Not run in CI:** iOS 18 (the simulators run iOS 26).
- **Found and fixed here:** the cardio edit test matched two "Edit" buttons, so menu items are now found by identifier. That failed test was not repeated by `-retry-tests-on-failure`, because the test runner restarted first.
- **Follow-ups:**
  - The system date pickers (one day in the builder, and Reschedule) start the week as the device's region does, as in the PWA, not as the profile says (A6).
  - A decimal comma ("77,5") is refused, as in the PWA.
  - adaptiv `docs/api.md` says `consistency.percent` is 0 to 100; the API sends a fraction.
  - `build.yml` was changed here and on `milestone/A4-history`, so it needed a hand merge (done in T-136).
- **Released:** `main` fast-forwarded to `4eef650` and Adaptiv 0.1.5 published for dev. The published ipa holds the dev API URL and no UI-test mock, and the SideStore source offers 0.1.5.
- **On-device checklist (user, after the release):** Home shows today and the week; Calendar week and month, and a day's sheet; plan a strength workout and a run (type a time and a pace, and correct a digit in the middle: the cursor must not jump); edit, reschedule, skip, unskip and delete one; assign a general workout to days; Start workout, then Discard; the same screens in airplane mode show an error, or Home's saved copy.
- **On-device checks, confirmed by the user (2026-12-23):** every item above passed on 0.1.5. The build of `main` at `4eef650` (51237485722) is green.

## Milestone A3 — Logging and Live Activities (approved 2026-12-23)

Plan: `docs/migration-plan.md` A3, §0.3 and the shared A-milestone rules. Branch `milestone/A3-logging` from `main` at `4854fe8`, in the worktree `.claude/worktrees/A3-logging`. The go-ahead covers T-121–T-129 without stops, and commits and pushes to this branch. Merging, releasing, production and resets of the **local** database are not covered: ask the user. `../adaptiv` is read-only for A3.

**Decisions (user, 2026-12-23, unless marked Opus):**
- **A3-1** No HealthKit and no `HKWorkoutSession` spike (T-120 dropped). Cardio steps advance by a tap on Next, as in the PWA; a notification fires when a timed step ends.
- **A3-2** One Live Activity per workout. The strength one shows the rest countdown while resting, else the next set.
- **A3-3** "Log set" does what ticking the set in the app does, with the values already filled in, and changes only the local log. It never calls the API.
- **A3-4** Rest buttons: −15 s and +15 s in the app, as in the PWA; +30 s and Skip on the Live Activity.
- **A3-5** An unfinished log is kept until the session is finished or discarded. The PWA drops it after 48 hours.
- **A3-6** A running session with no log on this device that this device did not start shows a warning: its sets may exist only where it was started.
- **A3-7** (Opus) The log is a file in the app's own container, not the App Group: a `LiveActivityIntent` runs in the app's process. Its file protection is "until first unlock", so that intents work on a locked phone. It holds no Garmin data (P34-2) and is excluded from backup.

**Checks for every task:** local `swift test` in `AdaptivKit`; script tests; CI Build (with Swift tests and light-mode UI tests) and Secret scan green on the pushed branch; Opus reads the diff and reviews new screenshots. Dark mode and large text run once, in T-129 (`full` input).

### T-121 Logging engine — DONE (2026-12-23)
- **Scope:** AdaptivKit only, plus fixtures, recorder rows and mock routes. Live strength and cardio view models (replacing `LiveSessionSummary`), the performance view, the write calls start (if missing), finish, notes, times, cardio results and copy; Swift ports of `src/domain/sessions/` local-log, blocks, superset, next-set, next-set-label, logger-focus, previous, rest, weight-limit, finish-payload and session stats; a file-backed log store.
- **Excluded:** screens; cardio step editing, live-step text and tracker (T-124); notifications and ActivityKit.
- **Acceptance:** decode tests for both live modes and missing values; the PWA's test cases for the ported modules pass with the same strings; the finish body matches `docs/api.md` (lower-case UUIDs, explicit `null`, exact kg for untouched weights, `steps` only when edited); a log survives save and load, an unreadable file is reported and not overwritten silently, and an ended session's log cannot come back through a late write.
- **Result (Opus):** diff reviewed; 641 Swift and 31 script tests pass; CI green on `6a5ad3a`. Cleared reps of a logged set are refused, where the web app sends 0. The live and performance fixtures are hand-made from `api.md`; T-129 compares them with real answers.

### T-122 Strength logger — DONE (2026-12-23)
- **Scope:** the strength screen replaces "in progress" (A2-1): one open exercise, the rest collapsed; sets, reps, weight, RPE, exercise and workout notes, add and remove an extra set, previous performance; pause, finish, end early with a reason, discard; the warning of A3-6.
- **Excluded:** T-123's exercise changes; the rest timer (T-125).
- **Acceptance:** nothing is sent until Finish, End early or Discard; a failed finish keeps the log and says so; a refused set is named in plain words; a UI test kills and relaunches the app mid-workout and finds every set and note; loading, empty, error and success states.
- **Added after T-121 (Opus):** the log also keeps the weight unit, exercise names and library rest defaults, so that a unit change mid-workout cannot misread typed weights and the Live Activity button works offline. Cardio keeps the old "in progress" page until T-124.
- **Result (Opus):** diff and screenshots 49, 93, 94, 160–171 reviewed; 657 Swift tests, script tests and all seven UI groups green in CI on `6eb7265`. The server answers a repeated finish without storing anything, so the log stays after a finish until the finished session is seen to hold it; otherwise a notice keeps it until the user deletes it.

### T-123 Exercise changes — DONE (2026-12-23)
- **Scope:** add, replace and remove exercises; remove a planned set with a reason; undo; supersets; reorder; note a change from the plan; the list of changes; previous performance for exercises added mid-workout.
- **Acceptance:** the recorded deviations equal the PWA's for the same actions; removing or replacing something planned needs a reason, something added does not.
- **Result (Opus):** diff and screenshots 160, 172–181 reviewed; 672 Swift and 37 script tests pass locally; CI green on `fdbb68d`, all seven UI groups. "Remove set" for a planned set sits in the exercise's menu, not under every set.
- **PWA quirk kept:** when a replacement without logged sets is itself replaced, the recorded change still names the first replacement, and undo removes only the change. For the user to decide at close-out, for both clients.

### T-124 Cardio session — DONE (2026-12-23)
- **Scope:** ports of step-edits, live-steps, tracker-edit, step-alarm and intervals; the step tracker for run, bike and other; the swim length counter; step editing during the workout; results, changes and notes; finish with `steps`.
- **Acceptance:** the PWA's step-edit, live-step and tracker test cases pass; done steps are locked; an untouched field keeps the plan's exact value; the tracker and swim counter survive a kill.
- **Result (Opus):** diff and screenshots 182–189 reviewed; 796 Swift tests pass locally; CI green on `196ef0d`, all seven UI groups. `CardioSessionUITests.testAFailedFinishKeepsTheLog` failed once before it reached the log (the simulator did not answer for 80 s) and passed on its repeat; the logs of five runs show the same stalls in the first three tests of almost every group, on every branch. The large-text test runs in T-129. The swim button's text was centred after that run, so T-125's CI checks it.

### T-125 Rest timer and Live Activity — DONE
- **Scope:** rest per exercise with an override, the in-app timer (±15 s, Skip), the end-of-rest notification and its permission, `NSSupportsLiveActivities`, the workout activity showing rest, with +30 s and Skip intents.
- **Acceptance:** one rest state drives the app, the notification and the activity; +30 s moves the notification and Skip cancels it; rest follows the superset rule; unticking the set stops its timer; the app works with notifications or Live Activities turned off; the activity ends with the workout.
- **Added before the start (Opus):** the log's stored `restTimer` is the one rest state, and one coordinator follows the log store for the notification and the activity. Permission for notifications is asked when the first rest starts. Milestone A6 changes the widget extension at the same time: add new files, and touch its bundle and `project.yml` as little as possible.
- **Result (Opus):** diff and screenshots 160–189 and 200–205 reviewed; 819 Swift and 37 script tests pass locally; CI green on `4cb5c21`, now eight UI groups (`logging` was split, it had outgrown its 40 minutes). The screenshots showed wrapped words on the rest bar's buttons and a wrapped time in the expanded island; both were fixed after that run, so the next one checks them. Screenshots 206/207 (large text) run in T-129. Signing out does not end the activity or a pending alert, and an activity iOS ends after 8 hours is not started again. Lock Screen, Dynamic Island, alerts and buttons on a locked phone need the device check.

### T-126 Strength Live Activity — DONE
- **Scope:** current exercise, set and target on the Lock Screen and in the Dynamic Island; the "Log set" intent (A3-3).
- **Acceptance:** "Log set" gives the same log as ticking the set, also when the app was killed, and starts the rest; a second tap cannot log the next set by accident; a set that cannot be logged as it stands opens the app instead.
- **Added (Opus):** "Log set" is ignored for 1.5 s after another press of the activity took effect, so that a double tap never logs the next set. Tapping the activity opens the running workout (`adaptiv://session/<id>`, not registered as a scheme).
- **Result (Opus):** diff and screenshots 200, 203–205 and 208–212 reviewed, T-125's two layout fixes with them; 837 Swift and 37 script tests pass locally; CI green on `7a2310f`, all eight UI groups. Three tests, each the first to run in its group, failed on simulator timeouts of 34–82 s and passed on their repeat. The UI tests press the real button on the real Lock Screen view drawn inside the app; the locked phone, a killed app and opening by a tap need the device check. The minimal island's countdown was centred after that run, so T-127's CI checks it.

### T-127 Cardio Live Activity — DONE (2026-12-23)
- **Scope:** the current step with its countdown and target, a Next intent, and the notification at the end of a timed step.
- **Acceptance:** app, activity and notification always agree on the step, also after a kill; Next on the last step does nothing harmful; pausing does not cancel the step alarm (PWA rule).
- **Result (Opus):** diff and screenshots 182–189, 200, 204, 205, 208, 209 and 211–217 reviewed; 866 Swift and 37 script tests pass; CI green on `289decf` (51434710983, no test repeated), secret scan included. The step's alert also comes while the workout is paused, since the step's countdown runs on. Steps finished from the Lock Screen while the steps are being edited stay as they were.
- **Fixed after the screenshots:** "left" and "in step" stood far from the countdown; checked in T-129's full run.
- **Known limit:** if the app is killed between moving a step and rescheduling its alert, the old alert can still come.

### T-128 Editing finished workouts — DONE (2026-12-23)
- **Scope:** on the finished page: results, notes and time; copy the workout; save it as a general workout.
- **Acceptance:** each saves through the API, shows errors, and refreshes what it changed; Garmin values are not editable.
- **Added before the start (Opus):** "Save as a general workout" is new, the PWA has none. It opens the general workout builder filled in by the rules of the server's copy (strength: what was logged as targets; cardio: the steps), so that the user checks and names it before it is saved; no API change.
- **Result (Opus):** diff and screenshots 31, 32, 35–37, 100, 101 and 218–226 reviewed; 888 Swift and 37 script tests pass; CI green on `5b7749b` (51437991255), secret scan included. Two tests passed on the automatic repeat: `LoggerUITests.testAFailedFinishKeepsTheLog` (the simulator did not launch the app) and `SignInUITests.testSignInTabsAndMoreScreens` (the Back tap on Exercises had no effect; cause not known, code not changed by A3).
- **Copy and general workout differ for edited cardio steps:** "Copy workout" repeats the plan (the server's rule), "Save as a general workout" takes the steps as done.
- **Known limits:** unsaved notes and results are lost when the app is ended or the user signs out. An archived exercise shows as "Unknown exercise" in the filled builder, as when a general workout is edited, and the server refuses to save it.

### T-129 Close-out (Opus) — IN REVIEW
- **Scope:** the full UI run (dark mode and large text) with its screenshots reviewed, plan §0.3, A3 porting tests (logging round trip against the PWA's; the kill test), docs, the on-device checklist. Merge, release, device checks and the local database need the user.
- **Checks (2026-12-23):**
  - This repo: the full run (51457407628, on `77b05ca`) is green: Build, 888 Swift tests, 37 script tests, UI tests in light and dark mode with large text, no test repeated. Secret scan green; gitleaks over the milestone's 22 commits finds nothing. A3's screenshots in both modes and large text reviewed. Fixed after them: in dark mode the chosen button had black text on blue, now white as in the PWA.
  - The log survives the app being killed: `LoggerUITests` ends and reopens the app (screenshot 164).
  - adaptiv, which A3 does not change, on an exported copy of `development` (`291e773`): lint, typecheck, build (`check-bundle-secrets: OK`, without its comparison with real values, which the copy does not have), and in `api/` typecheck, build (1,899,065 B of 2 MB) and 620 unit tests pass. `npm test`: 3691 pass, 2 skipped, 1 failed: the `report-markdown` speed test (1355 ms against 1000 under load); it passes alone.
- **Local database (user's go-ahead, 2026-12-23; reset and seeded again afterwards):**
  - `supabase test db` 2386 tests, `api/` `test:local` 133 tests and `smoke:local` pass. The first reset stopped in Supabase's own setup (the realtime service had written the same migration row); the second worked. `test:local` needs `npm run seed:parity` after a reset.
  - **Logging round trip passes:** a strength and a cardio workout were started, logged and finished with the app's own code (`APIClient`, `SessionLogStore`, `SetLogger`, `applyStepEdit`, `SessionFinish`), the log read back from its file and Finish sent twice. The session, history and records views equal those after the web app's server actions (build of `291e773`), ids and the times of the writes aside. Strength was held against a log written independently; for cardio (a step changed, one added, a pause) the web app was given the app's log, so this shows that both store it alike, while the building of that log rests on the ported tests. The test and its driver were temporary and are not in the repo.
  - The hand-written `session-live-strength`, `session-live-cardio` and `performance` fixtures have the fields and types of real answers. Only `exerciseNotes` had no real example in the seed.
- **CI after the dark-mode fix** (51479079535, on `8b248e1`): Build, Swift, script and light-mode UI tests green, secret scan too. `LoggerUITests.testAFailedFinishKeepsTheLog` passed only on the automatic repeat, as on 51437991255: the simulator stopped answering the test tool (`kAXErrorIPCTimeout`; the first time it did not launch the app). It runs first on a fresh simulator, and stopped here before the workout was opened. That run has no dark mode; the full run after the merge shows the white button text.
- **Not run:** anything on a device, and iOS 18 (the simulators run iOS 26).
- **Merge of `main` into the branch (user's go-ahead, 2026-12-24):** `origin/main` at `76fc810`, with A5; 8 conflicts resolved. `JSONValue` keeps A5's one number case (5 and 5.0 are the same number), and one `decodeByID` is left of two. CI has a ninth UI group, `extras`, since the groups end after 40 minutes. 1073 Swift and 38 script tests pass locally. The full CI run (51509206525, on `3032d0b`) is green: Build, Swift and script tests, all 18 UI groups in light and dark mode with large text, secret scan. Three tests passed on the automatic repeat after simulator timeouts: `CalendarUITests.testLargeText`, `HomeUITests.testLargeText` and `ActivityLinkUITests.testConflictAndUncertainWrites`. The longest group took 37 of its 40 minutes (`training`, dark): split it before adding tests to it. A3's screenshots compared with the run before the merge: only clocks and the More badge differ; the white button text in dark mode is confirmed.
- **Released (2026-12-24):** with the user's approval, `main` fast-forwarded to `ea9dfba` and Adaptiv 0.1.8 published for dev. The published ipa holds the dev API URL and no UI-test mock, its checksum matches, and the SideStore source offers 0.1.8.
- **On-device checklist (user, after the release):**
  1. SideStore installs the update, and the app still opens signed in.
  2. Strength: typing is smooth, the number keyboard closes with Done, and a set and a note are still there after closing the app in the app switcher.
  3. In airplane mode: log a set, and Finish fails but keeps everything. Back online, Finish works.
  4. The first rest asks for permission to send notifications. The rest shows on the Lock Screen and in the Dynamic Island, and changes to "Rest over" by itself.
  5. With the phone locked, "Rest over" comes once, with sound. With the app open there is a sound and a vibration, but no banner.
  6. With the phone locked: +30 s, Skip and "Log set" work, also after the app was closed. A double tap on "Log set" logs one set.
  7. Cardio, with the phone locked: "Start step" and Next work, also after the app was closed, and a double tap moves one step. "Step done" comes at the end of a timed step, also while paused, and goes away on Next.
  8. Tapping the activity opens the running workout. Finish and Discard remove it. Swiped away, it stays away.
  9. The Lock Screen and Dynamic Island are readable in light and dark mode and with large text.
  10. On a finished workout: change a note, the results and the time, copy it, and save it as a general workout.
- **Known limits:** iOS ends a Live Activity after 8 hours and the app does not restart it. Signing out removes neither the activity nor a pending alert. A tap on Skip or +30 s just as the rest ends may land on "Log set"; the set can be unticked.
- **Follow-up outside A3:** the builders still lack the PWA's "Manage exercises" link.

## Milestone A4 — History, activities, exercises and records (approved 2026-12-22)

Plan: `docs/migration-plan.md` A4, §0.3 and the shared A-milestone rules. Branch `milestone/A4-history` from `milestone/A2-planning` at T-112 (`e13ebe4`), in the worktree `.claude/worktrees/A4-history`. The go-ahead covers T-130–T-136 without stops, starting before A2 and A3 are done, running alongside A2's subagent, and commits and pushes to this branch only. Merging, releasing and production are not covered. A2 merges first. T-120–T-129 are kept for A3.

`../adaptiv` is read-only for A4. The **local** database is shared with A2 and B5: ask the user before using it; A4 only signs in and reads.

Decisions (user, 2026-12-22):
- **A4-1** The finished-workout page is built here, read-only. Editing notes, times and results is A3.
- **A4-2** No history filters: neither the PWA nor the API has any.
- **A4-3** The activity page shows Garmin's laps, which the API sends and the PWA's page does not show. No splits and no best efforts.
- **A4-4** (Opus) No A4 view is stored in `ViewCache`, so no Garmin activity data reaches the device (adaptiv P34-2).

**Checks for every task:** local `swift test` in `AdaptivKit`; script tests; CI Build (with Swift tests and light UI tests) and Secret scan green on the pushed branch; Opus reads the diff and reviews new screenshots. Since T-135, dark mode and large text run once, in T-136.

### T-130 Data layer and display logic — DONE (2026-12-22)
- **Scope:** models and calls for history, history/garmin, activities, activity, exercises, exercise, records and finished sessions; the link and exercise writes A2 lacks; Swift ports of the display logic for activities, charts, route, records and exercise history; recorder rows, fixtures and mock routes.
- **Excluded:** screens; the live-session shapes (A3); finished-workout display logic (T-135).
- **Acceptance:** a decode test per endpoint, including missing values; ported tests give the PWA's strings; request bodies match `docs/api.md`; no A4 view conforms to `CacheableView`.
- **Part 1 done (Opus, 2026-12-22):** models, calls, ports, recorder and mock; all code read; 232 Swift tests and 29 script tests pass on Windows.
- **Part 2 (Opus, 2026-12-22):** 12 fixtures recorded read-only from the local database with the user's OK (fictional data only); 237 Swift and 30 script tests pass on Windows. The secret scan took the comparison cards' `key` (a random row id) for a key, so the recorder replaces those ids with placeholders. CI green on `75b0432`, UI tests in both modes included.
- **Not in the seed, so UI tests give it with a route body:** an activity with a suggested link, one with power, Garmin strength sets, a session with deviations, a one-rep max.
- **For later tasks:** the text of Garmin's strength sets (T-132) and `describeStepChange` (T-135) are not ported yet.

### T-131 History and Garmin activity lists — DONE (2026-12-22)
- **Scope:** History and Garmin activities, with paging, from More.
- **Acceptance:** rows and paging match the PWA; a failed Garmin load only adds a note; an empty older page leads back to the newest.
- **Excluded:** activity detail (T-132), finished workout (T-135): rows open their routes, which stay placeholders.
- **Result (Opus):** diff and 16 screenshots (light, dark, large text) reviewed; 264 Swift and 30 script tests pass; CI green on `56b4f81`. Not covered by a UI test: a failed load of an older page (the mock cannot tell pages apart).

### T-132 Activity detail — DONE (2026-12-22)
- **Scope:** MapKit route, stats, Garmin scores, HR zones, strength sets, charts, laps (A4-3), new records.
- **Acceptance:** numbers match the PWA for 3 seeded activities, one without GPS and one without heart rate; the route's point count equals the stored track's; gaps show as gaps; calculated values say so.
- **Excluded:** linking and review actions (T-133); the finished-workout page (T-135), which reuses this task's Garmin sections.
- **Result (Opus):** diff and screenshots in both modes and large text reviewed; 278 Swift and 30 script tests pass; CI green on `6dada23` (the first run, on `698cd35`, hit the 30-minute limit, so the UI tests now run in more groups).
- **On-device check (A4 close-out):** a vertical drag that starts on a chart scrolls the page; a sideways drag reads values and does not go back; swipe-back works elsewhere; a long activity scrolls smoothly.

### T-133 Activity linking — DONE (2026-12-22)
- **Scope:** confirm, reject, link, unlink, add, replace, dismiss and undo.
- **Acceptance:** every state and its wording match the PWA; a 409 shows the server's sentence, then the activity reloads; an uncertain write reloads before any error is shown.
- **Excluded:** completing a plan from the activity page (the PWA offers it only in the review sheet); the finished workout and planned workout pages the links open.
- **Result (Opus):** diff and screenshots in both modes and large text reviewed; 336 Swift and 30 script tests pass; CI green on `86e0f40`, including A2's review sheet, whose action rows are now shared. Reject, remove rejection and a successful add have unit tests but no UI test on this page.

### T-134 Exercises and records — DONE (2026-12-22)
- **Scope:** exercise list and detail; add, edit, archive, restore; the records page.
- **Acceptance:** values match the PWA; a taken name that is archived offers restore; records are labelled as calculated by Adaptiv, not Garmin's.
- **Excluded:** adding from the exercise catalog (the PWA offers it only in the workout editor's picker, A2); the finished workout that history and record rows open (T-135).
- **Result (Opus):** diff and screenshots in both modes and large text reviewed; 350 Swift and 30 script tests pass; CI green on `e1f467a`, which also builds the UI tests once for all groups. A tap on a library row opens the exercise's page instead of expanding the row.

### T-135 Finished workout — DONE (2026-12-22)
- **Scope:** read-only strength and cardio results (A4-1).
- **Acceptance:** plan vs actual, totals, muscles, reps and Garmin labels match the PWA.
- **Part 1:** the page and its Workout, Garmin, Insights and Notes tabs; strength in full except muscles; for cardio the reps, entered results and records.
- **Part 2, after A2's T-115 is done and merged:** muscles worked, cardio plan vs actual, structure with the pace line, steps as done and step changes, all on T-115's `MuscleSummary`, `CardioPlan` and chart; A2's `SessionScreen` shows this page when the workout is not running.
- **Result (Opus):** diff and light screenshots reviewed; 438 Swift and 31 script tests pass; CI green on `cf2c105`, which includes the merge of A2's T-115. The Notes tab has no screenshot.
- **Differences from the PWA:** the steps are the planned page's ruled list under a "Steps" heading, not collapsible cards; new records that could not be read are said to be so.
- **Excluded (A3):** editing results, notes or time, saving as a general workout, and the running workout.

### T-136 Close-out (Opus) — DONE
- **Scope:** the full UI run (dark mode and large text) with its screenshots reviewed, plan §0.3, A4 porting tests, docs. Merge, release and device checks need the user.
- **A2 merged in** at `4eef650`, the commit released as 0.1.5, so the checks below cover both milestones together.
- **A4 porting tests:**
  - Every text of the activity page equals the PWA's own rendered page for 3 recorded activities, one without GPS and one without heart rate, in km and in miles (`ActivityParityTests`): pass.
  - The route has as many points as the stored track (563): pass.
  - Decode tests for every A4 view, and the ported formatting tests: pass.
- **This repo:** the full run (51232357180, on `291fa0b`) is green: Build, 534 Swift tests, 37 script tests, UI tests in light and dark mode with large text. One UI test (`HomeUITests.testLargeText`, a screenshot timeout) passed on its second attempt. Secret scan green; gitleaks over the branch finds nothing. A4's screenshots in both modes and large text were reviewed.
- **adaptiv,** which A4 does not change, on an exported copy of `development` (`291e773`): lint, typecheck, build (`check-bundle-secrets: OK`, without its comparison with real values, which the copy does not have), 3692 web tests (2 skipped), and in `api/` typecheck, build and 620 unit tests pass. The API bundle is 1,899,065 B of the free plan's 2 MB.
- **Released (2026-12-23):** with the user's approval, `main` fast-forwarded to `4854fe8` and Adaptiv 0.1.6 published for dev. The published ipa holds the dev API URL and no UI-test mock, and the SideStore source offers 0.1.6.
- **Device checks (2026-12-23):** the user reported that the phone checks pass.
- **Not run for A4:** `supabase test db`, the `api/` local tests and the function smoke test, which need the shared local database; A2 ran them on the same adaptiv commit and they passed (T-119). Also not run: the app beside the PWA in a browser, and iOS 18 (the simulators run iOS 26).
- **Fixed here:** `-retry-tests-on-failure` leaves out the second attempt when the test runner restarted after a failure. CI now makes it (`scripts/tests-to-repeat.mjs`). A test that failed twice, or a run that did not finish, still fails.
- **No UI test:** a failed load of an older history page; Reject, Remove rejection and a successful Add on the activity page (unit tests only); the "edit in Exercises" link; the Notes tab has no screenshot.
- **Follow-ups:**
  - The builders lack the PWA's "Manage exercises" link, which T-116 left for A4: it has to ask about unsaved changes first.
  - Adding an exercise whose answer is lost, when the check after it fails too, can say on the next try that the name is taken.
  - The order of several edited step fields follows the order the server sends them in.
- **On-device checklist (user, after the release):** the chart, swipe and scrolling checks of T-132; the route looks right; History, a finished strength workout and a finished run; confirm and undo a link on an activity; add, edit, archive and restore an exercise; Records.

## Milestone A5 — Recovery, goals and coach (approved 2026-12-23)

Plan: `docs/migration-plan.md` A5, §0.3 and the shared A-milestone rules. Branch `milestone/A5-recovery-coach` from `main` (`8a00558`), in the worktree `.claude/worktrees/A5-recovery-coach`. The go-ahead covers T-140–T-147 without stops, starting before A3 and B6, commits and pushes to this branch, and replacing the local database's demo data for T-140. Merging, releasing and production are not covered. T-120–T-129 are A3's.

`../adaptiv` is read-only for A5: no edits, branch switches or builds there. The **local** database is shared with A3: ask the user before T-147 resets it.

Decisions (user, 2026-12-23):
- **A5-1** Pending coach changes show as a count on the More tab and its Coach row, and as one line on Home (D-9). The PWA has neither.
- **A5-2** Stored on the phone, as in the PWA: `/recovery` (health metrics), `/goals`, `/coach`. In memory only: `/recovery/garmin` (P34-2), every detail page, reports and coach memory.
- **A5-3** Edit goal is a screen of its own, not a form on the goal page.
- **A5-4** No goal photo (as A2-3) and no "turn on notifications" hint (no push, D-9). Links to Settings and Integrations open their "coming later" screens until A6.

**Checks for every task:** local `swift test` in `AdaptivKit`; script tests; CI Build (with Swift tests and light UI tests) and Secret scan green on the pushed branch; Opus reads the diff and reviews new screenshots. Dark mode and large text run once, in T-147.

### T-140 Data layer, fixtures and mock server — DONE
- **Scope:** models, requests and write bodies for `/recovery`, `/recovery/garmin`, `/goals…`, `/coach…`, `/plan-requests…`, `/plans/:id/cancel`, `/plan-proposals…`; recorder cases, fixtures, mock routes; cache rules (A5-2).
- **Acceptance:** every endpoint decodes from a recorded fixture and with missing values as nil; unknown server values do not fail a decode; every write body equals `docs/api.md` (lower-case ids, explicit nulls); fixtures hold synthetic data only.
- **Excluded:** screens, display logic, navigation.
- **Result (Opus):** diff read against `docs/api.md`; 578 Swift tests (Windows) and 38 script tests pass. 23 new fixtures from the synthetic seed; none of the older ones was recorded again.
- **For later tasks:** Recovery is cached per range (`ViewVariant`); a plan with a kind of workout this build does not know has no `plan`, so it must never be acceptable; the mock knows only the recorded ids.

### T-141 Recovery — DONE
- **Scope:** the Recovery screen: sleep, HRV, tiles, today's values, trends beside training load, 7/30/90 days, metrics Garmin does not provide.
- **Acceptance:** for 14 seeded days every chart series equals the view JSON; gaps stay gaps; a night sits on its wake-up date; Garmin scores are labelled; a failed training load leaves the rest.

### T-142 Goals — DONE
- **Scope:** list, detail, create, edit, status, make primary, milestones.
- **Acceptance:** roles, day counts, validation and wording match the PWA; an edit names `expected_updated_at` and a conflict asks for a reload; a create is never sent twice.

### T-143 Plan requests and plan card — DONE
- **Scope:** questionnaire, request states, retry, cancel request, plan card and overview, cancel plan.
- **Acceptance:** questions, order, visibility and validation equal the PWA's code for all 9 goal types; another `questionnaireVersion` is refused with a message; blank is unanswered, never 0.

### T-144 Plan review — DONE
- **Scope:** review page and its week list (shared with T-146), accept, reject, request changes.
- **Acceptance:** stale, closed and unreadable plans cannot be accepted; decisions equal the PWA's for the same choices; weeks follow `weekStart`.
- **Differences from the PWA:** a leave guard; own wording for an unsupported plan and for lost answers; "Describe what you would like changed."; a wider date picker range.

### T-145 Coach, reviews and memory — DONE
- **Scope:** Coach page, reviews list and page, Markdown, memory, badge and Home line (A5-1).
- **Acceptance:** Markdown blocks equal the PWA parser's and are never HTML; every paused reason is shown; memory notes delete once.
- **Differences from the PWA:** an unknown memory category sits under "Other"; the status link has its own line; "Older reviews" shows only with more than 20 earlier reviews. Tables and links in reviews are not rendered, as in the PWA.

### T-146 Coach proposals — DONE
- **Scope:** proposal page: policy check, before/after, approve, reject, outcome.
- **Acceptance:** all change types render; a blocked proposal cannot be approved but can be rejected; a lost answer is checked by reading again, never resent.
- **Differences from the PWA:** own wording for an unknown change or state, lost answers and a plan whose goal cannot be named; `canApprove` and `canReject` are obeyed too; a leave guard; no "View the workout" link after a lost answer; the first blocker is not bold.

### T-147 Close-out (Opus) — DONE
- **Scope:** the full UI run with its screenshots reviewed, plan §0.3, A5 porting tests (chart values, gaps, overnight sleep, audit rows of approve and reject equal the PWA's from the same reset), docs. Merge, release and device checks need the user.
- **A5 porting tests:**
  - For 14 seeded days every chart series equals the recovery view JSON (`seededSeriesEqualTheView`), a night without data is a gap, and an overnight sleep sits on its wake-up date: pass.
  - Approving and rejecting writes the same rows, audit rows included, as the PWA's actions from the same reset: 104 of 104 comparisons in B4's `parity:writes -- --only proposals` (coach and plan proposals, refusals included). It sends the bodies that `CoachingRequestTests` pins for the app (`{}`, `{"note":null}`, a note); the app itself was not run against the API: pass.
  - Decode tests for every A5 view, and the parity suites for goals, the plan questionnaire, plan review, coach and proposals: pass.
- **This repo:** the full run (51323938255, on `d9b3875`) is green: Build, Swift tests (719, also run on Windows), script tests, UI tests in light and dark mode with large text. Three UI tests passed on their second attempt: `ExerciseUITests.testAddNameConflictRestoreAndFieldError` and `CalendarUITests.testLargeText` (simulator timeouts) and `CardioBuilderUITests.testCreateARunWithARepeat` (the new workout's screen was missing; cause not looked into). Secret scan green; gitleaks over the branch finds nothing. A5's screenshots in both modes and large text were reviewed.
- **adaptiv,** which A5 does not change, on an exported copy of `development` (`291e773`): lint, typecheck, build (`check-bundle-secrets: OK`, without its comparison with real values, which the copy does not have) pass; 3691 web tests pass, 2 are skipped and 1 fails, the known `report-markdown` speed test (1206 ms against 1000 under load; it passes alone). In `api/` typecheck, build and 620 unit tests pass. The API bundle is 1,899,065 B of the free plan's 2 MB.
- **Local database** (reset with the user's approval): `supabase test db` (2386 tests), the `api/` local tests (133) and the function smoke test pass. It was left with fresh demo data.
- **Fixed here:** the plan review and, at large text, the proposal page froze while scrolling. Both pages were lazy stacks; they no longer are, and both pass in the full run. The root cause is not proven (CI kept no trace of the hang). Also: the status in three columns and a cut-off sheet title.
- **Released (2026-12-23):** with the user's approval, `main` fast-forwarded to `7ad1721` and Adaptiv 0.1.7 published for dev. The published ipa holds the dev API URL and no UI-test mock, and the SideStore source offers 0.1.7.
- **Device checks (2026-12-23):** the user reported that the phone checks pass.
- **Not run:** the app beside the PWA in a browser, and iOS 18 (the simulators run iOS 26).
- **No UI test:** lost answers and conflicts on proposals, the hand-over from a proposal to the plan review, the leave guards. The app's write models have no unit tests. The 90-day charts have no mock data, and scrolling a 24-week plan was not tried.
- **Follow-up:** `GoalsUITests` hard-codes the fixture's `updated_at`, so recording that fixture again breaks it.
- **Merging:** A3 also changes the navigation, the test mock and this file, so whichever milestone merges second needs a merge by hand.
- **On-device checklist (user, after the release):** Recovery at 7, 30 and 90 days against the PWA; create and edit a goal, tick a milestone; scroll a plan review and a proposal to the end with large text, no freeze; approve one proposal and reject another; the pending count on More, Coach and Home; open a review; delete a memory note. Sending a plan request on dev may start a real coach run.

## Milestone A6 — Settings, integrations, export, weight and the weekly widget (approved 2026-12-23)

Plan: `docs/migration-plan.md` A6, §0.3 and the shared A-milestone rules. Branch `milestone/A6-settings-widget` from `main` (`76fc810`), in the worktree `.claude/worktrees/A6-settings-widget`. The go-ahead covers T-150–T-155 without stops, in parallel with A3's chat, with one subagent at a time here, and commits and pushes to this branch. Merging, releasing and production are not covered.

- `../adaptiv` is read-only for A6.
- The **local** database is shared with the other chats. Approved: signing in as the demo user and reading. Ask the user before any reset or other write.
- A3 also changes the widget extension and local notifications: edits to `AdaptivWidgetsBundle.swift` and `project.yml` stay small, and the weigh-in reminder has its own files and no notification delegate.
- **Open until A3 is merged:** "the widget updates after finishing a workout" (on the device). A6 is not DONE before it passes.

Decisions (user, 2026-12-23):
- **A6-1** The weigh-in reminder is off until turned on, then Sundays at 18:00; day and time can be changed. Until A3 is merged, tapping it only opens the app. (Since the merge a tap opens the Weight page, as in the PWA.)
- **A6-2** The widget is medium only and always dark, as the PWA's image.
- **A6-3** The widget is refreshed only when the app runs. After its week has ended it asks to open the app and shows no old numbers.
- **A6-4** The App Group holds the week's hours per sport, which can include time from Garmin workouts, and no individual activity.
- **A6-5** Widgy links stay in the web app until it is retired.

**Checks for every task:** local `swift test` in `AdaptivKit`; script tests; CI Build (with Swift tests and light UI tests) and Secret scan green on the pushed branch; Opus reads the diff and reviews new screenshots. Dark mode and large text run once, in T-155.

### T-150 Data layer — DONE
- **Scope:** models and calls for `/settings/weight`, `/integrations`, `/export`, `/export/:dataset` and `/week-summary`; the settings, coach switch, coach token, key-date and sync writes; recorder rows, fixtures, mock routes.
- **Excluded:** screens, display text, the App Group, notifications.
- **Acceptance:** a decode test per endpoint, including missing and unknown values; write bodies equal `docs/api.md` (explicit nulls, `updated_at` sent back unchanged); CSV bytes are returned untouched with the server's file name; sync and export have a long timeout and a sync is never resent; a new token appears in no description or log and cannot be cached; none of the new views is stored in `ViewCache`.
- **Result:** `50d8dda`. 745 Swift tests and 38 script tests pass; Build (all six light UI groups) and Secret scan are green. `ExerciseUITests.testEditAndArchive` failed once and passed on its automatic second attempt; T-150 changes no exercise code.

### T-151 Weekly widget — DONE
- **Scope:** the week summary in the App Group, written by the app; the medium widget in place of the spike; a Widgets page with a live preview.
- **Acceptance:** numbers, percent, rings and texts equal the PWA's code for 3 seeded weeks and the "+N untimed" and part-finished cases; a past week is never shown as this week, also across time zones; sign-out clears it; a failed load keeps the last numbers; loading and error states on the page.
- **Result:** `8b343fc`. 764 Swift tests pass, with the PWA code's texts and rings for four seeded and five made-up weeks (`week-widget-expected.json`). Build (all six light UI groups) and Secret scan are green; the preview screenshot was reviewed. Two UI tests passed only on their second attempt: the simulator timed out taking a screenshot in two jobs at the same minute.
- **To check on the device (T-155):** the size of the smallest text on the Home Screen, a tinted Home Screen, the numbers after a restart, and that the App Group works there.

### T-152 Settings form — DONE
- **Scope:** profile, units, timezone, week start, max heart rate, thresholds, theme; date pickers follow the profile's week start (A2 follow-up).
- **Acceptance:** the PWA's checks and wording; an untouched threshold is sent back as stored; a conflict asks for a reload; a stored timezone the device does not know is kept; a saved change reaches every screen.
- **Result:** `d625f65`, `57142b4`. 789 Swift tests and 38 script tests pass; Build (all six light UI groups) and Secret scan are green; screenshots reviewed. The first CI run failed on a scroll helper that tapped a field below the screen; `revealFully` (`FormTestSupport.swift`) replaces it for forms. Sign out stays on More; the PWA's "Rest notifications" section is left out.
- **To check on the device (T-155):** the theme on sheets and alerts and after a sign-out.
- **Known:** a load already running when a save finishes could store the old answer as fresh.

### T-153 Coach access, weight and weigh-in — DONE
- **Scope:** the three coach switches, coach tokens, the weight page, the weigh-in reminder (A6-1).
- **Acceptance:** automatic changes ask first; a token is shown once and revoking asks first; a day without a weigh-in is a gap; one repeating reminder at most, removed at sign-out; blocked notifications are explained.
- **Result:** `c718bdd`, `9b65482`. 812 Swift tests and 38 script tests pass; Build and Secret scan are green; screenshots reviewed. The first CI run cut off the `screens` group at its 40 minutes, so the settings tests have a group of their own (`settings`).
- **To check on the device (T-155):** iOS asks for permission only when the reminder is turned on; the reminder arrives at the chosen day and time; turning it off and signing out remove it; blocking notifications shows the notice, and its button opens the app's page in iOS Settings; a copied token can be pasted on the iPhone, not on another device, and is gone after 2 minutes.
- **Since A3 is merged:** the weigh-in shows its banner while the app is open, and a tap opens the Weight page. The workout's alerts keep their sound without a banner.

### T-154 Integrations and export — DONE
- **Scope:** Garmin and MyNetDiary status, recent syncs, metrics, sync now, key date; CSV export through the share sheet.
- **Acceptance:** every status, reason and error has the PWA's words; data is read again after any sync answer; a lost sync answer is not resent; the shared file is byte-identical to the API's and is deleted afterwards.
- **Result:** `3b5296a`, `fa84bf2`. 830 Swift tests and 38 script tests pass; Build (all seven light UI groups) and Secret scan are green; screenshots reviewed. The first CI run did not compile: a new view had the name of one on Home.
- **Own wording:** lost answers of a sync and of the key date, a failed export list, a file that cannot be saved, and "Not set", "Set date" and "Clear" for the key date.
- **To check on the device (T-155):** the share sheet shows the file's name; Save to Files and AirDrop get the whole file; cancelling one action and picking another works; sharing survives locking the phone.
- **Known:** if iOS suspends the app during a sync its answer can be lost; the page then says so and points to Recent syncs.

### T-155 Close-out (Opus) — IN REVIEW
- **Scope:** the full UI run with its screenshots reviewed, plan §0.3, A6 porting tests, docs. The `adaptiv` database tests are not run: A6 does not change that repo, and they passed on the same commit in A5. Merge, release and device checks need the user.
- **A6 porting tests:**
  - The widget's numbers, percent, rings and texts equal the PWA code's for four seeded weeks and five made-up ones, with the "+N untimed" and part-finished cases (`matchesTheWebAppForEveryRecordedCase`): pass.
  - Export: the recorded CSV bytes come through the API client and into the shared file unchanged (Swift tests): pass. The app was not run against a live API for this.
  - A decode test for every A6 endpoint, and the ports of the PWA's settings, weight and integrations wording: pass.
- **This repo:** the full run (51465004907, on `fa84bf2`) is green: Build, 830 Swift tests (also run on Windows), script tests, all UI groups in light and dark mode with large text. Two UI tests passed on their second attempt after simulator timeouts: `CoachAccessUITests.testLargeText` and `HomeUITests.testLargeText`, both dark. Gitleaks over the branch finds nothing. A6's screenshots in both modes and with large text were reviewed.
- **After that run:** one line changed ("Use this device's timezone" is left-aligned when it wraps). Only the light run on push covers it, and that run takes no large-text screenshot.
- **Not run:** all of adaptiv's checks (lint, typecheck, tests, build, `api/`, database). A6 does not change that repo, and they ran on the same commit (`291e773`) in A5, with the one failure noted there. Also not run: the app beside the PWA in a browser, a real Garmin sync, and iOS 18 (the simulators run iOS 26).
- **CI time:** the dark `settings` group took 37 of its 40 minutes, so it is now two groups, `settings` and `integrations`: eleven in all.
- **Merge of `main` with A3 into the branch (2026-12-24, `ea9dfba`):** 7 conflicts, all resolved by keeping both sides; the spike widget is gone. Two names existed on both sides (a test helper and a UI-test class), so A6's were renamed. The weigh-in's banner and tap are new (T-153). Finishing a strength or cardio workout announces a data change, which refreshes the widget; the device check confirms it. 1184 Swift and 38 script tests pass locally, and gitleaks finds nothing. The full CI run (51587777455, on `69ebb56`) is green: Build, Swift and script tests, all 22 UI groups in light and dark mode with large text; secret scan too. Three tests passed on the automatic repeat after simulator timeouts: `CardioSessionUITests.testAFailedFinishKeepsTheLog`, `LoggerUITests.testAFailedFinishKeepsTheLog` and `EditFinishedUITests.testCopyOpensTheNewSession`. The longest group took 36 of its 40 minutes (`training`, dark). A6's 66 screenshots equal the reviewed ones but for one scroll shadow; a sample of A3's screens was looked at again, since they now follow the theme setting. No test covers the weigh-in's banner and tap, or the widget refresh after a finished workout: both are on the device checklist.
- **Released (2026-12-24):** with the user's approval, `main` fast-forwarded to `c6d69ae` and Adaptiv 0.1.9 published for dev. The published ipa holds the dev API URL, the week widget and the Live Activity, no spike widget and no UI-test mock; its text holds no secret. The SideStore source offers 0.1.9. The dev API has B5's code (adaptiv T-467); A6's pages were not called there with a real sign-in, so the device check is the first time.
- **On-device checklist (user, after the release):**
  - Widget: remove the old test widget and add the medium "This Week" widget; its smallest text is readable, a tinted Home Screen looks right, the numbers match the PWA and survive a restart, and the Widgets page shows no data-sharing notice.
  - **The widget updates after finishing a workout** (needed for DONE).
  - Weigh-in: iOS asks for permission only when it is turned on, unless a workout's first rest asked before; it arrives at the chosen day and time, with a banner also while the app is open; a tap opens the Weight page; turning it off or signing out stops it; with notifications blocked, the notice's button opens iOS Settings.
  - Settings: change a unit and see it elsewhere; switch the theme and look at sheets, alerts and the sign-in screen.
  - Coach token: create, copy, paste on the iPhone, revoke; the clipboard is empty after 2 minutes and the token does not reach another device.
  - Integrations: the status matches the PWA. Sync now on dev reads real Garmin data, so only on purpose.
  - Export: Save to Files gives a complete CSV; cancel one share action and pick another; lock the phone while sharing.

## Milestone B7 — Usage log (user, 2026-12-24)

The user asked for the order A3, A6, B7, A8, then B6, to be worked through without stops except for input. The old UI tests are gone and CI is short (CLAUDE.md §4).

### T-160 CI and UI tests — DONE (2026-12-24)
- One Linux job (Swift and script tests) and one Mac job (build, then the UI tests of the changed screens, light mode). XcodeGen is downloaded directly, pinned by checksum.
- The 29 old test classes are replaced by one small class per area. Tests start signed in on their screen.

### T-161 Counting, reports and the Usage page — IN REVIEW
- **API** (adaptiv `feature/B7-usage-log`): `usage_daily`, counting by route pattern after the answer, coach tools, `GET` and `POST /v1/usage`. Scheduled jobs are not counted: `sync_runs` and `coach_runs` already hold them.
- **App:** `UsageCounter` keeps counts in a file and sends each batch until it is answered; opened screens, tabs and the Lock Screen buttons are counted. Failed decodes, refused writes, crashes and hangs go to `POST /v1/log`, without ids or text.
- **Changed from the plan:** no report script; the Usage page in the app shows and shares the list.
- **Checks:** 17 database tests, the API's own tests for usage, log, MCP and docs, 7 new Swift tests; CI green on `f05ec6b` with all 17 UI tests.
- **adaptiv-dev (user's go-ahead, 2026-12-24):** migration `20261224100000` applied and the function deployed together with A8.0. Health is 200 and `/v1/usage` refuses a call without a sign-in. Not checked: counting with a real sign-in.
- **Known gap (user, 2026-12-24: leave it):** 29 of the 77 app features are on the list but never counted, so they always show 0: every `log.*`, the four `cardio.*`, `finished.garmin`, `.insights`, `.notes`, `.copy`, `.save.template` and `.edit.time`, `widget.open`, `records.shown`, `garmin.review`, `week.start.adhoc`. The review must not take their 0 for non-use.
- **Review:** the user shares the Usage page after about a week, Opus recommends what to remove, the user approves or denies each one.

## Milestone A8 — UI redesign (user, 2026-12-24)

Approved mockups for almost every page (private canvas "Adaptiv"). Rules, requests and stored data stay as they were unless a task says so.

### T-170 A8.0 API additions — IN REVIEW
- adaptiv `feature/A8-api` (on `feature/B7-usage-log`): last sets, last step averages, goal build, training days, insights of finished workouts, workout details, fatigue 0 to 5, the weight unit in the exercises answer. `docs/api.md` describes them.
- **Checks:** typecheck of both projects, all 638 API tests, all 2,415 database checks, the docs check against a local database. Not run: parity, `next build`.
- **adaptiv-dev (user's go-ahead, 2026-12-24):** migrations `20261224110000` and `20261224110100` applied, the only ones pending besides B7's, and the function deployed from `80c1f2f`. The views refuse a call without a sign-in. Not checked: the new values with a real sign-in.
- `feature/A8-api` is not merged into adaptiv's `development` yet.
- The fixtures have the new fields **by hand**; the next recording replaces them.

### T-171 A8.1 Foundation — IN REVIEW
DM Sans, colours for light and dark, own icons, floating nav bar (Home, Calendar, Workouts, Settings), page tops, popups, tabs, pills. `Adaptiv/Design/`.

### T-172 A8.2 Home, Recovery, Goal — IN REVIEW
Swipe down for the recovery graphs, up for the goal. Notices behind the bell.

### T-173 A8.3 Calendar, Workouts, create pages — IN REVIEW
Week with the open day, month rings, half a year as a heat map. Workouts and Exercises with one search. One builder for lifting and one for all cardio.

### T-174 A8.4 Planned, live and finished workouts, records — IN REVIEW
The live workout is a card with its own top row. Insights compare with the last times. One rep maxes and cardio records get a screen each after Finish, late ones on the next open (`RecordWatch`).

### T-175 A8.5 Settings, widgets, remaining screens — IN REVIEW
Settings as a menu of pages where every change saves by itself. New widgets: days to go, consistency, weeks in a row, and for the Lock Screen the next workout, the sleep score and HRV. The screens without a mockup (history, activity, recovery details, goals, coach, exercise, sign-in, sheets) use the same parts.

### T-176 A8.6 First feedback from the phone (user, 2026-12-24) — IN REVIEW
- Every graph shows what is under a held finger, and follows it while it moves: the four recovery graphs, the Recovery page, weight, the Garmin charts, the goal's weeks, Consistency, the insights of a finished workout, planned and actual, and the bars of a planned workout. Letting go brings the graph back. A quick tap no longer pins a value.
- Dragging the card from a workout, or from anything else on it, no longer opens it.
- The week and the goal keep to the bottom of the card. An arrow above the goal's name nudges upwards when Home appears.
- New app icon from the user ("peak"), light, dark and tinted, also on the sign-in page and in the SideStore source.
- API: `paceLine` also has the pace at each point (`538b793`). An older API leaves it out, and planned and actual then reads the step only.
- **adaptiv-dev (user's go-ahead, 2026-12-24):** API `538b793` deployed, no migration. Health is 200 and the routes refuse a call without a sign-in.
- **Released** as 0.1.11 (11) for dev from `f3dda33`. CI green on that commit.

### T-177 A8.7 Exercises (user, 2026-12-24) — IN REVIEW
- **Page of one exercise** as in the mockup ("Exercise", board D): bests and the front and back of the body on the blue top, the volume of the last times (held and dragged to read), then each time with its sets, the last one open. Without a weight it counts repetitions.
- **Categories:** the equipment (barbell, dumbbell, cable, machine, kettlebell, bodyweight, other) and the main muscles are chosen in the form and are not in the name. Both are filters, and the search finds them: "barbell bench press", "dumbbell". The server's own category follows from the main muscles. An exercise is unique by name and equipment.
- **New exercise** is the first line of every exercise picker, filled in from what was searched.
- **API** (adaptiv `feature/A8-api`, `131426b`): migration `20261224120000`, the equipment in records and the export, and in the names the coach sees and chooses by.
- **Start over** (user's choice, 2026-12-24): the built-in list is no longer offered. `supabase/clear-exercises.sql` in adaptiv deletes it and every exercise nothing uses, and archives the ones that workouts use. Run on adaptiv-dev (below); on production in B6, with its own go-ahead.
- **Checks:** 1,220 Swift tests, 36 script tests, all adaptiv unit and API tests, 2,421 database checks; the clearing script tried on the local database and rolled back. Not run: parity, dark mode, large text.
- **adaptiv-dev (user's go-ahead, 2026-12-24):** migration `20261224120000` applied and API `131426b` deployed; health is 200 and the routes refuse a call without a sign-in. Then the clearing script: 878 deleted (876 built-in, 2 unused), 51 archived. The counts of sessions, sets, planned exercises, steps and templates are the same before and after.
- **Released** as 0.1.12 (12) for dev from `9112a93`. CI green on that commit.
- **Common exercises (user approved the list, 2026-12-25):** 138 active on adaptiv-dev, 123 new and 15 archived ones brought back with their history; 36 stay archived. Every entry was compared with the list. Production needs the same list after the clearing in B6: copy it from adaptiv-dev, with the user's go-ahead.

**On the device, together with the open lists of A3 and A6:**
- Home: swipe down for recovery, up for the goal, and back; both also after opening another tab.
- Graphs: hold, drag to both sides and up and down, let go. The page still scrolls when a drag starts up or down on a graph.
- A lifting workout from Start to Finish: small and big again, rest bar, leave the app and come back, notes, Finish, the record screen if there is one.
- A run with steps: Start, Next, back, the alert at the end of a step, change the steps, Finish.
- Create a lifting and a cardio workout with a repeat, plan both, change one.
- Widgets: add each one to the Home Screen and the Lock Screen; days to go change at midnight.
- Dark mode and large text on Home, a live workout and the builder.

**Different from the mockups, for the user to judge:**
- Steps have no name of their own ("Tempo"): the plan has no field for it, so they are called Active, Recovery and so on.
- The live cardio step has no "+1 min" and "−1 min": changing a planned step needs a reason today.
- A finished cardio workout shows pace and heart rate per effort, not for the warm up and the easy parts.
- The live workouts have a three-dots menu beside pause, for what the mockups had no place for (add, replace, reorder, end early, discard).
- History, coach reviews, goals and usage are a last group in Settings until they get a place.
