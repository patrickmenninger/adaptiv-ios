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
| T-101 | ios | Minimal app + widget extension + App Group, generated with XcodeGen, built unsigned in GitHub Actions, published through a SideStore source, installed and refreshed on the phone | IN REVIEW (on-device checklist pending) |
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

---

## T-101 spec — SideStore pipeline spike

Branch: `spike/T-101`. This is throwaway-quality app code whose purpose is to prove the build → publish → install → refresh pipeline and the shared App Group. The pipeline pieces (project.yml, scripts, workflows, docs) are kept.

### Facts this spec relies on (verified by Opus 2026-12-17)
- SideStore re-signs each target with a new bundle ID (usually `<original>.<TEAMID>`) and renames every app group to `<group>.<TEAMID>` (SideStore `FetchProvisioningProfilesOperation.swift`, `adjustedGroupIdentifier`). It does NOT write the new group IDs into Info.plist. It reads the requested app groups from the entitlements embedded in the binary's code signature, so the `.ipa` must be ad-hoc signed with entitlements; a fully unsigned build would get no app group.
- The `macos-26` runner has Xcode 26.6 (default) at `/Applications/Xcode_26.6.app`.

### Identifiers
- App: `io.github.patrickmenninger.adaptiv`, display name "Adaptiv", version 0.1.0.
- Extension: `io.github.patrickmenninger.adaptiv.widgets` (WidgetKit extension, named `AdaptivWidgets`).
- App group (both targets): `group.io.github.patrickmenninger.adaptiv`.
- Minimum iOS 18.0, iPhone only, Swift 6 language mode.

### Scope
1. `project.yml` (XcodeGen) generating `Adaptiv.xcodeproj` with the two targets, Info.plist properties and entitlements files (`Adaptiv/Adaptiv.entitlements`, `AdaptivWidgets/AdaptivWidgets.entitlements`), both containing only the app group. The extension is embedded in the app. The `.xcodeproj` is not committed.
2. `Shared/AppGroup.swift`, compiled into both targets: resolves the real app group at runtime, in this order, and reports which method worked:
   a. parse `embedded.mobileprovision` in `Bundle.main` (the plist between `<?xml` and `</plist>`), read `Entitlements` → `com.apple.security.application-groups`, take the entry that starts with the compiled group ID;
   b. compiled group ID + "." + the team suffix derived from the bundle ID (`Bundle.main.bundleIdentifier` minus the compiled bundle ID prefix);
   c. the compiled group ID.
   A candidate counts only if `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)` returns non-nil. Expose the resolved ID, the method, and all candidates tried.
3. App (SwiftUI, one screen titled "Adaptiv spike"): shows bundle ID, version (build), resolved group ID and method, container path, and the last shared value. Buttons: "Write timestamp" (writes the current time to `UserDefaults(suiteName:)` AND to a file in the group container) and "Reload widget" (`WidgetCenter.shared.reloadAllTimelines()`).
4. Widget (systemSmall and systemMedium): shows the resolved group ID and method as seen from the extension, and the last timestamp it reads from both the shared defaults and the file, or "missing" for each.
5. App icon: copy `../adaptiv/src/app/icons/icon-512.png` to `docs/source/icon.png` (the SideStore source icon) and into a single-size `Adaptiv/Assets.xcassets/AppIcon.appiconset/`. Because single-size iOS icons must be 1024×1024, `build-ipa.sh` upscales it in CI with `sips -z 1024 1024` before building if it is smaller. A real icon comes later.
6. `scripts/build-ipa.sh`: `xcodegen generate` → `xcodebuild` (Release, `-sdk iphoneos`, `-destination generic/platform=iOS`, `CODE_SIGNING_ALLOWED=NO`) → copy `Adaptiv.app` into `Payload/` → ad-hoc sign the `.appex` with its entitlements, then the app with its entitlements (`codesign -f -s - --entitlements …`) → print both embedded entitlements (`codesign -d --entitlements :- …`) and fail if the app group is missing → zip to `build/Adaptiv.ipa`. Version comes from project.yml `MARKETING_VERSION`; build number from an argument (CI passes `github.run_number`).
7. `.github/workflows/build.yml`: on push (any branch), pull_request, workflow_dispatch; `runs-on: macos-26`; select Xcode 26.6; install XcodeGen (`brew install xcodegen` unless already present); run the script; upload the `.ipa` as an artifact.
8. `.github/workflows/release.yml`: `workflow_dispatch` only (run on main). Builds via the same script, creates tag `v<version>-<build>` and a GitHub Release with the `.ipa`, generates `source.json` with `scripts/make-source.mjs` (AltStore source format: source `name`, `identifier`, `iconURL`; one app with `name`, `bundleIdentifier` (the original, unsuffixed ID), `developerName`, `localizedDescription`, `iconURL`, and `versions` (newest first) with `version`, `buildVersion`, `date` (ISO), `downloadURL` (the release asset), `size` (bytes), `minOSVersion` "18.0")), and deploys `docs/source/` + `source.json` to GitHub Pages with `actions/upload-pages-artifact` and `actions/deploy-pages`. Permissions: `contents: write`, `pages: write`, `id-token: write`.
9. `docs/sidestore-setup.md`: the one-time Windows + iPhone setup, verified against the current iloader README/wiki (https://github.com/nab138/iloader) and SideStore docs: Developer Mode, LocalDevVPN, iTunes (for usbmuxd), iloader MSI, installing SideStore and the pairing file, signing in to SideStore with the Apple ID (the user does this; never handled by Claude), adding the source URL `https://patrickmenninger.github.io/adaptiv-ios/source.json`, installing Adaptiv, how refresh works and the 3-app / 10-App-ID limits, and what to do when the pairing file breaks. Cite each source link.
10. `docs/checklists/T-101.md`: the on-device checklist (below) as tick boxes.

### Exclusions
No AdaptivKit package (T-105), no Live Activities (T-102), no networking, no Supabase, no real Adaptiv screens. No third-party Swift packages.

### Acceptance criteria
- `build.yml` is green on `spike/T-101`, and its log shows the app group in both embedded entitlement dumps.
- The `.ipa` artifact contains `Payload/Adaptiv.app/PlugIns/AdaptivWidgets.appex`.
- `release.yml` and `make-source.mjs` are written and reviewed (they run only after merge to main).
- Nothing secret is committed; the gitleaks pre-commit hook and the CI secret scan pass.
- On-device checklist, run by the user after release: (1) SideStore installs Adaptiv from the source; (2) the app shows a resolved group with method (a) or (b) and a container path; (3) after "Write timestamp" and "Reload widget", the Home Screen widget shows the same timestamp from both defaults and file; (4) SideStore shows 3 of 3 apps in use; (5) a manual refresh in SideStore succeeds and the shared data survives it; (6) publishing a second release shows as an update in SideStore and updating keeps the data.

### Verification
Opus reviews the diff and the CI run logs; the user runs the on-device checklist.

### T-101 on-device results (user, 2026-12-17)
- Setup needed the sign-in workaround (docs/sidestore-setup.md §3a) and the UDID fix (§5) before SideStore worked.
- (1) PASS: SideStore installed Adaptiv from the source.
- (2) PASS: the app resolved the app group by method **a** (embedded.mobileprovision).
- (3) PASS: the widget shows the same timestamp from shared defaults and the file.
- (4) OPEN: SideStore reports **2 App IDs used**. SideStore's source counts an app's App IDs as 1 + its extensions (`InstalledApp.appIDCount`), so the 2 may be Adaptiv + the widget rather than SideStore + Adaptiv. Waiting for the user to read which bundle IDs are listed.
- (5) PASS after the fix in docs/sidestore-setup.md §5 (Start EMProxy / Device IP `10.7.0.1`): manual refresh works. First attempt failed with "unable to reach device endpoint: VPN tunnel iface is up but tunnel peer IP is not yet reachable … DeviceEndpointNotInitialized". From SideStore/minimuxer source: the device endpoint is the WireGuard peer `10.7.0.1` (SideStore's bundled config: Address `10.7.0.10/24`, AllowedIPs `10.7.0.1/32`, Endpoint `127.0.0.1:51820` served by EMProxy), and minimuxer clears it when it can't derive or reach that peer. Next: Start EMProxy, set Connection Config Device IP override to `10.7.0.1`, check Health Check.
- (5a) Answered from source: AllowedIPs is `10.7.0.1/32`, so the tunnel carries only SideStore's traffic and can stay on.
- (6) Build 2 (`0.1.0`, build 2) was NOT offered as an update: SideStore's `InstalledApp.hasUpdate` compares only the version string, never `buildVersion`. Fixed: build-ipa.sh and release.yml now set the version to `<major>.<minor>.<build>`. Released `0.1.3`; waiting for the user to update and confirm data is kept.
