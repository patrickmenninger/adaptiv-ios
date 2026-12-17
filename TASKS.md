# Adaptiv iOS — Tasks

Statuses: NOT STARTED, IN PROGRESS, BLOCKED, IN REVIEW, DONE. Only Opus sets DONE.

Repo key: **ios** = this repo; **api** = the `adaptiv` repo (`workers/`).

## Phase 0 — Repository setup

| ID | Repo | Task | Status |
|---|---|---|---|
| T-001 | ios | CLAUDE.md, architecture.md, TASKS.md, README | DONE |
| T-002 | ios | Claude deny rules for secret files and PreToolUse secret hook on Edit/Write | DONE |
| T-003 | ios | gitleaks pre-commit hook and gitleaks CI workflow | DONE |
| T-004 | ios | Public GitHub repo, secret scanning and push protection on | DONE |

## Phase 1 — Spikes (prove the risky parts before the full plan)

| ID | Repo | Task | Status |
|---|---|---|---|
| T-101 | ios | Minimal app + widget extension + App Group, generated with XcodeGen, built unsigned in GitHub Actions, published through a SideStore source, installed and refreshed on the phone | NOT STARTED |
| T-102 | ios | Rest-timer Live Activity with +30 s / skip buttons and an end-of-rest local notification, on the Lock Screen and Dynamic Island | NOT STARTED |
| T-103 | ios | Cardio step advance in the background: test iPhone `HKWorkoutSession` under SideStore, else the notification fallback (architecture.md §6) | NOT STARTED |
| T-104 | api | Workers free-plan check: one Worker with Supabase auth, one Garmin fast-tier sync, measure CPU and subrequests | NOT STARTED |
| T-105 | ios | Swift toolchain on Windows and an `AdaptivKit` package with one test running under `swift test` locally and in CI | NOT STARTED |

## Phase 2+ — Planned after the spikes

Outline only; Opus breaks these into tasks after Phase 1.

1. Workers API: auth, read endpoints for every PWA view, validated writes, Garmin sync crons, weekly review, MCP server, CSV export (api).
2. Switch the PWA's Garmin sync, crons and MCP from Vercel to Workers; keep FIT parsing on Vercel (api).
3. iOS foundation: sign-in, API client, navigation shell, theming (ios).
4. iOS screens by area: Today, strength logger, calendar, workouts and templates, history and activities, recovery, goals and plans, coach, exercises and records, settings and integrations, export (ios).
5. Live Activities (rest, strength, cardio) and the weekly widget (ios).
6. Parity review, then retire the PWA frontend, QStash and Web Push (api + ios).
