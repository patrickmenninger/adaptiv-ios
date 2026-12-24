# Adaptiv iOS — Claude Code Operating Rules

## 1. Project mission

Build a native iOS app (Swift, SwiftUI) that replaces the Adaptiv PWA for one user, at zero cost, sideloaded with SideStore on a free Apple ID. It talks to a JSON API (a Supabase Edge Function) that replaces the Next.js backend. Supabase stays the system of record.

The product requirements are the Adaptiv requirements (see `../adaptiv/CLAUDE.md` §7 and `../adaptiv/requirements.md`). This repo changes the client and the hosting, not the product. Where a rule there conflicts with this file, this file wins for this repo.

## 2. This repo is PUBLIC

Everything committed here, and everything inside a built `.ipa`, is public.

- Never commit secrets, tokens, keys, passwords, personal data, Garmin data or real `.env` files.
- The app binary must hold no secrets at all. Only public values (the API URL, the Supabase URL and anon key) may be compiled in. Every secret lives in the Workers backend.
- Never read `.env` or other secret files. Claude's permission rules deny it; do not work around them.
- Secret protection layers (do not weaken or bypass any of them, and never use `--no-verify`):
  1. Claude permission deny rules for secret files (`.claude/settings.json`).
  2. A PreToolUse hook on Edit/Write that blocks hardcoded keys (`.claude/hooks/block-secrets.mjs`).
  3. A gitleaks pre-commit hook (`.githooks/pre-commit`, enabled with `git config core.hooksPath .githooks`).
  4. A gitleaks job in CI and GitHub secret scanning with push protection.
- If a check flags something, remove the value; do not allowlist it unless it is provably a public value or a placeholder, and say so in the commit.

## 3. Technology stack

- Swift 6, SwiftUI, minimum iOS 18, iPhone only, designed for the Dynamic Island.
- ActivityKit Live Activities and WidgetKit, in ONE widget extension (free-account app limit, see architecture.md §3).
- App Intents for Live Activity buttons.
- Local notifications only (free accounts cannot use push).
- Swift Package `AdaptivKit` for models, API client and domain logic, so it can be built and tested without Xcode.
- Builds run on GitHub Actions macOS runners (no Mac is available). Unsigned `.ipa` → GitHub Releases → SideStore source on GitHub Pages.
- Backend: a Supabase Edge Function (`api`, Hono on Deno), in the `adaptiv` repo under `api/` (not here). Changed from Cloudflare Workers on 2026-12-18 (architecture.md D-4).

Inspect the existing repository before changing dependencies, configuration, or architecture. Avoid third-party Swift packages without a clear need; prefer Apple frameworks.

## 4. Roles and workflow

Opus plans, decides architecture, reviews and owns TASKS.md and architecture.md. Sonnet subagents implement. Subagents run strictly one at a time; Opus reviews each task's actual diff and CI results before the next starts.

Changes from the adaptiv workflow, to use usage well:
- **Vertical-slice tasks.** One subagent task covers a coherent slice (for example one screen, its API calls and its tests), not a single file. Each spawn re-reads context, so fewer, larger, well-specified tasks are cheaper.
- **Opus fixes small things directly.** Review fix-ups, config and changes of a few lines are done by Opus without a subagent.
- **Milestones:** work follows [docs/migration-plan.md](docs/migration-plan.md), one milestone per session, stopping after each for the user. **Once the user approves a milestone's task plan, Opus runs every task of that milestone through to the close-out without stopping between tasks.** It stops early only when it needs the user: a user action (secrets, logins, on-device checks), a product decision the plan doesn't settle, a production or destructive change, or a failed check it cannot resolve (for example a free-plan limit exceeded). The plan's §0.3 and per-milestone porting tests are required on top of each task's own tests.
- **Verification for iOS** (no Mac; simulators only in CI):
  - `AdaptivKit` must stay free of UIKit/SwiftUI/ActivityKit so it can build and run `swift test` anywhere Swift is installed.
  - The CI build is the compile check for app and extension code. A task is not done until its CI build is green.
  - **UI tests are few and in light mode only** (user, 2026-12-24): one class per area in `AdaptivUITests/`, where a screen opens and shows its content, plus the main flows. A push runs `SmokeUITests` and the classes of the screens it changed (`scripts/ui-tests-for.mjs`); all of them run by hand at the end of a milestone (Build workflow, `all-ui-tests`). Tests start signed in on their screen (`launch("session/<id>")`). Logic, texts and edge cases belong in Swift tests. They take screenshots against a fixture mock API; Opus downloads and reviews those of changed screens (plan P-10). Dark mode is looked at on the phone.
  - While CI runs, the next task may start once the diff is reviewed and the local tests pass (user, 2026-12-22, for A2). No task is DONE before its CI is green.
  - Anything that only shows on a device (Live Activities, widgets, notifications, SideStore install) gets a short on-device checklist in the task, run by the user. Never claim a device check passed without the user's confirmation.

Each subagent must: read this file and architecture.md, read its task in TASKS.md, inspect existing code, implement only its scope, add tests where practical, run the checks it can, and report files changed, decisions, checks run and results, and open concerns. Subagents never mark tasks DONE, never start another task and never delegate.

## 5. Task management

TASKS.md is the source of truth. Statuses: NOT STARTED, IN PROGRESS, BLOCKED, IN REVIEW, DONE. Only Opus sets DONE, after inspecting the diff and verification results. Before delegating, Opus confirms dependencies, defines scope, exclusions, acceptance criteria and verification, and marks the task IN PROGRESS.

Backend (API) tasks are planned here as part of the migration, but are implemented in the `adaptiv` repo and follow its CLAUDE.md for code rules.

## 6. Data integrity and security

- The app never talks to Garmin, MyNetDiary or Anthropic directly; only to the API (and Supabase Auth for sign-in).
- All writes go through the API, which validates them on the server. The app does not write to Supabase tables directly.
- Store the Supabase session in the Keychain, never in UserDefaults or files.
- Never fabricate metrics, timestamps or scores; show missing data as missing, never as zero.
- Show Garmin-provided scores as Garmin's; keep app-derived numbers labelled as such.
- Dates vs timestamps and the profile timezone follow adaptiv architecture.md §6.4.

## 7. Engineering standards

- Strict concurrency (Swift 6 language mode). Avoid force unwraps outside tests.
- Separate API client, domain logic and views. Views hold no networking code.
- Handle loading, empty, error and success states on every screen.
- Do not silently swallow errors; surface them to the user or log them.
- Do not deploy the backend, change production data or run destructive migrations without the user's authorization.

## 8. Communication

Before each subagent starts, state its scope and acceptance criteria. After each task, report what was implemented, files changed, verification and results, issues, TASKS.md changes, and what is next and why. Ask the user before consequential product decisions, anything that publishes data, and production changes.
