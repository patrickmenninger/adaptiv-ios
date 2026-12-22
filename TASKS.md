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
| B5 | adaptiv | Jobs on Workers: Garmin sync, weekly review, MCP, export, log (on dev) | NOT STARTED |
| B6 | adaptiv | Production cutover of jobs and integrations | NOT STARTED |
| A1 | adaptiv-ios | App foundation: AdaptivKit, sign-in, shell, CI screenshots | IN PROGRESS (branch `milestone/A1-foundation`; run ahead of B4–B6, user decision 2026-12-22) |
| A2 | adaptiv-ios | Today, calendar and planning | NOT STARTED |
| A3 | adaptiv-ios | Logging and Live Activities | NOT STARTED |
| A4 | adaptiv-ios | History, activities, exercises and records | NOT STARTED |
| A5 | adaptiv-ios | Recovery, goals and coach | NOT STARTED |
| A6 | adaptiv-ios | Settings, integrations, export, weight, weekly widget | NOT STARTED |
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

### T-110 (A1.4) UI tests and screenshots — IN REVIEW
- **Scope:** `URLProtocol` mock in a UI-test launch mode; CI job uploading light and dark screenshots.
- **Acceptance:** sign-in, tabs, error state and sign-out are covered; Opus reviews every screenshot against the PWA; the mock is not in Release builds.

### T-111 Close-out (Opus) — NOT STARTED
- **Scope:** plan §0.3, A1 porting tests, docs, then the user's go-ahead for merge and release, and the on-device checklist (update in SideStore; sign in; kill and reopen; still signed in). A1 stays IN REVIEW until the user confirms the device checks.
