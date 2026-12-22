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
| A1 | adaptiv-ios | App foundation: AdaptivKit, sign-in, shell, CI screenshots | NOT STARTED |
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
| T-105 | Swift toolchain on Windows and AdaptivKit | Moved to A1.1 |

### T-101 results (on device, 2026-12-17)

What the spike established (full spec in git history, commit e920599):
- **Install:** SideStore installs Adaptiv from `https://patrickmenninger.github.io/adaptiv-ios/source.json`.
- **App Group:** the app finds its re-signed group by method **a** (reading `embedded.mobileprovision`). The widget extension reads the same timestamp from shared defaults and from the shared file.
- **Refresh:** manual refresh works with WireGuard + EMProxy, after the fix in `docs/sidestore-setup.md` §5 (Start EMProxy; Device IP `10.7.0.1`).
- **Updates:** they work once the version itself increases. SideStore's `InstalledApp.hasUpdate` ignores the build number, so releases use `<major>.<minor>.<build>`. Update 0.1.0 → 0.1.3 kept the app's data.
- **Setup quirks:** setup needed the Apple sign-in workaround (`docs/sidestore-setup.md` §3a) and the UDID fix (§5).
- **App IDs:** SideStore reports 2 App IDs in use. Its source counts an app's App IDs as 1 + its extensions, so whether the widget takes a slot of its own is unconfirmed. Plan for SideStore + Adaptiv + one extension = 3 (D-11). Not blocking.
- **Still to observe:** whether background refresh happens on its own over a day on Wi-Fi with the tunnel on. Not blocking.
