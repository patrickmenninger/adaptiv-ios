# Adaptiv iOS — Tasks

Statuses: NOT STARTED, IN PROGRESS, BLOCKED, IN REVIEW, DONE. Only Opus sets DONE.

The migration runs milestone by milestone from [docs/migration-plan.md](docs/migration-plan.md). This file holds the milestone status table and the tasks of app milestones (A1–A7). Backend milestone tasks (B1–B6) are tracked in `../adaptiv/TASKS.md` (see the plan, §0).

## Milestones

| Milestone | Repo | Summary | Status |
|---|---|---|---|
| B1 | adaptiv | API foundation and free-plan check (Supabase Edge Function since 2026-12-18) | DONE (2026-12-18; hosted cold/warm latency not measured, user decision) |
| B2 | adaptiv | Read API for every screen, plus the parity harness | DONE (2026-12-21; merged into `development`; signed-in calls and latency on adaptiv-dev not run; one older speed test fails, see adaptiv TASKS.md) |
| B3 | adaptiv | Write API, part 1: training (sessions, workouts, templates, exercises, activity links) | DONE (2026-12-22; merged into `development`; signed-in calls and latency on adaptiv-dev not run; one older speed test fails, see adaptiv TASKS.md) |
| B4 | adaptiv | Write API, part 2: goals, coaching, settings, integrations | DONE (2026-12-22; merged into `development`; signed-in calls and latency on adaptiv-dev not run; two older tests fail under load or on speed, see adaptiv TASKS.md) |
| B5 | adaptiv | Jobs in the Edge Function: Garmin sync, weekly review, MCP, export, log (on dev) | DONE (2026-12-22), except Garmin sync testing, deferred by the user to the end of the migration (adaptiv T-462); needed before the B6 cutover |
| B6 | adaptiv | Production cutover of jobs and integrations | NOT STARTED |
| A1 | adaptiv-ios | App foundation: AdaptivKit, sign-in, shell, CI screenshots | DONE (2026-12-22; merged into `main`, released as 0.1.4 for dev; run ahead of B5 and B6, user decision; adaptiv database tests not run) |
| A2 | adaptiv-ios | Today, calendar and planning | DONE (2026-12-23; merged into `main`, released as 0.1.5 for dev; run ahead of B6, user decision) |
| A3 | adaptiv-ios | Logging and Live Activities | NOT STARTED |
| A4 | adaptiv-ios | History, activities, exercises and records | DONE (2026-12-23; merged into `main`, released as 0.1.6 for dev; device checks passed, confirmed by the user; run before A3, user decision) |
| A5 | adaptiv-ios | Recovery, goals and coach | DONE (2026-12-23; merged into `main`, released as 0.1.7 for dev; device checks passed, confirmed by the user; run ahead of A3 and B6, user decision) |
| A6 | adaptiv-ios | Settings, integrations, export, weight, weekly widget | IN REVIEW (built in parallel with A3 and ahead of B6, user decision; open: A3 merged, merge, release and device checks) |
| A7 | both | Parity review and PWA retirement | NOT STARTED |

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
| T-103 | Cardio step advance in the background (`HKWorkoutSession` under SideStore) | Moved to A3.5 |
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
- **A6-1** The weigh-in reminder is off until turned on, then Sundays at 18:00; day and time can be changed. Until A3 is merged, tapping it only opens the app.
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
- **When A3 is merged:** its notification delegate plays a sound without a banner for every notification while the app is open. The weigh-in (`WeighInReminder.identifier`) should show its banner. A3 also changes the test groups in `build.yml`.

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
- **CI time:** the dark `settings` group took 37 of its 40 minutes. Split it before adding tests to it.
- **When A3 is merged:** expect conflicts in the navigation, the test mock, `build.yml` and this file; show the weigh-in's banner (T-153); remove `PlaceholderView` if nothing uses it.
- **On-device checklist (user, after the release):**
  - Widget: remove the old test widget and add the medium "This Week" widget; its smallest text is readable, a tinted Home Screen looks right, the numbers match the PWA and survive a restart, and the Widgets page shows no data-sharing notice.
  - **After A3 is merged: the widget updates after finishing a workout.**
  - Weigh-in: iOS asks for permission only when it is turned on; it arrives at the chosen day and time; turning it off or signing out stops it; with notifications blocked, the notice's button opens iOS Settings.
  - Settings: change a unit and see it elsewhere; switch the theme and look at sheets, alerts and the sign-in screen.
  - Coach token: create, copy, paste on the iPhone, revoke; the clipboard is empty after 2 minutes and the token does not reach another device.
  - Integrations: the status matches the PWA. Sync now on dev reads real Garmin data, so only on purpose.
  - Export: Save to Files gives a complete CSV; cancel one share action and pick another; lock the phone while sharing.
