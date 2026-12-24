# Adaptiv iOS — Architecture and Migration Approach

Status: approach agreed with the user on 2026-12-17; T-101 spike passed on the device. The milestone plan is [docs/migration-plan.md](docs/migration-plan.md).

## 1. Goal and constraints

Replace the Adaptiv PWA with a native Swift iOS app, and the Next.js backend on Vercel with a JSON API running as a Supabase Edge Function (D-4, changed 2026-12-18).

- One user, personal use. No App Store.
- No costs: no paid Apple Developer Program, free tiers only.
- Sideloaded with SideStore on a free Apple ID, refreshed on the phone so the 7-day signing limit needs no computer.
- Live Activities are required.
- No Mac is available. The user works on Windows.
- The product requirements do not change (adaptiv CLAUDE.md §7).

## 2. Decisions

| # | Decision | Notes |
|---|---|---|
| D-1 | Build on GitHub Actions macOS runners | The repo is public, so runner minutes are free. Codemagic is not needed. |
| D-2 | Public `adaptiv-ios` repo with four secret-protection layers | Claude deny rules, Claude PreToolUse hook, gitleaks pre-commit, GitHub push protection + gitleaks CI (CLAUDE.md §2). |
| D-3 | Retire the PWA once the iOS app reaches parity | The PWA keeps running on Vercel until then. |
| D-4 | JSON API as one **Supabase Edge Function `api`** per Supabase project (Hono, Deno); the app calls only this API | Changed 2026-12-18 from Cloudflare Workers (adaptiv ADR-011): Workers' free plan caps CPU at 10 ms, and Home measured 12–13 ms. Reuses adaptiv `src/domain` and `src/data`; every write stays validated on the server. |
| D-5 | API first, iOS second | iOS is built against a stable API. |
| D-6 | API code lives in the `adaptiv` repo under `api/` (bundled into `supabase/functions/api/`) | The `adaptiv` repo stays private. Next.js is removed from it after D-3. |
| D-7 | Garmin FIT files are downloaded and parsed in the Edge Function; no Vercel route | Decided 2026-12-22 (B5). About 0.1 s of CPU for a synthetic 6-hour ride on a PC, against 2 s per request. Hosted CPU is measured in adaptiv T-462, before B6. |
| D-8 | Live Activities: rest timer, active strength workout, cardio intervals | Started and updated by the app only (no push, §3). |
| D-9 | Local notifications only | Rest-end alarms and the weekly weigh-in are scheduled on the phone. Coach proposals show as badges and banners inside the app. QStash rest alarms and Web Push are retired with the PWA. |
| D-10 | Online only | Like the PWA. No offline logging queue. |
| D-11 | One widget extension holds the Live Activities and a native weekly widget | Replaces Widgy and the PNG endpoint. |
| D-12 | iOS 18 minimum, Dynamic Island, own design since A8 (before: native look in the PWA's colours) | Approved mockups, 2026-12-24. |
| D-13 | Distribution through a SideStore source | CI uploads the `.ipa` to GitHub Releases and updates a source JSON on GitHub Pages. |
| D-14 | Opus plans and reviews, Sonnet implements, one subagent at a time, vertical-slice tasks | CLAUDE.md §4. |

## 3. Free Apple ID limits and what they mean

| Limit | Effect on this app |
|---|---|
| Signing expires after 7 days | SideStore re-signs on the phone (WireGuard tunnel + SideStore's EMProxy + pairing file; Wi-Fi only). LocalDevVPN was removed from the App Store on 2026-12-10. |
| 3 active sideloaded apps | SideStore counts an app's App IDs as 1 + its extensions. On device (T-101) SideStore shows 2 App IDs used; which two is still being confirmed. Plan for SideStore + Adaptiv + one extension = 3 until confirmed (D-11). |
| Updates need a higher version | SideStore offers an update only when `CFBundleShortVersionString` increases; it ignores the build number (`InstalledApp.hasUpdate`). Releases use `<major>.<minor>.<build>`. |
| 10 App IDs per 7 days | Avoid changing bundle IDs; install and reinstall carefully during spikes. |
| No Push Notifications capability | No remote notifications and no push-updated Live Activities. Everything is driven by the app on the device. |
| Capabilities are limited | App Groups (to share data with the extension) and HealthKit under SideStore: App Groups verified in T-101; HealthKit is not used (user decision, 2026-12-23). |
| Re-signing renames IDs | SideStore gives the app `<bundle>.<TEAMID>`, the extension `<bundle>.<TEAMID>.widgets` and each app group `<group>.<TEAMID>`, and reads the requested groups from the binary's code-signature entitlements (verified in SideStore's source, 2026-12-17). So builds are ad-hoc signed with entitlements, and code never hardcodes the group ID: `Shared/AppGroup.swift` resolves it at runtime from `embedded.mobileprovision`, falling back to the bundle-ID suffix. |

One-time setup the user does on Windows: install SideStore (iloader), create the pairing file, install WireGuard and import SideStore's exported tunnel config, sign in with the Apple ID inside SideStore (docs/sidestore-setup.md). Claude never handles the Apple ID password.

## 4. System overview (target)

```
 iPhone
  ├─ Adaptiv app (SwiftUI)
  │    ├─ AdaptivKit (Swift package: models, API client, domain logic)
  │    ├─ Supabase Auth (email + password) → session in Keychain
  │    └─ HTTPS + bearer JWT ──────────────────────────────┐
  └─ AdaptivWidgets extension (Live Activities + weekly widget)
       └─ reads shared state through an App Group           │
                                                            ▼
 Supabase Edge Function `api` (adaptiv repo, api/; ADR-011)
   ├─ JSON API (zod-validated, RLS-scoped Supabase client per request)
   ├─ pg_cron + pg_net → function: Garmin sync (every 10 min), weekly review gate (B5)
   ├─ /mcp coaching MCP server (coach token, proposals only)
   └─ CSV export
        │
        ▼
 Supabase Postgres + Auth

 GitHub Actions (macOS) → unsigned .ipa → GitHub Releases → SideStore source (GitHub Pages) → SideStore on the phone
```

Replaced pieces: Next.js pages and server actions (→ SwiftUI + the API), Upstash QStash (→ pg_cron and local notifications), Web Push (→ local notifications), the Widgy PNG widget (→ WidgetKit).

## 5. App structure

```
adaptiv-ios/
  AdaptivKit/          Swift package; no UIKit/SwiftUI/ActivityKit; `swift test` runs anywhere
  Adaptiv/             App target: SwiftUI screens, view models, App Intents
  AdaptivUITests/      UI tests against a mock server; they also take the screenshots
  AdaptivWidgets/      Widget extension: Live Activities, Home Screen and Lock Screen widgets
  scripts/             config generator, fixture recorder, screenshot export, ipa build
  project.yml          XcodeGen spec (the .xcodeproj is generated in CI, not hand-edited)
  .github/workflows/   secrets scan, build, release
  docs/                setup guides (SideStore, on-device checklists)
```

The Xcode project is generated with XcodeGen so it can be written and reviewed as text on Windows. Confirmed in T-101.

How the foundation works (A1):
- **Configuration:** `scripts/make-config.mjs` writes the public values for dev or production into a gitignored `Config.xcconfig`; they reach the app through its Info.plist. The build fails on a missing value or a secret key.
- **Session:** `AuthClient` (AdaptivKit) is the only owner of the Supabase session. It stores it in the Keychain, one item per environment, and never runs two refreshes at once. Sign-out ends this device's session only.
- **View cache:** `ViewCache` keeps the last answer of each cacheable view as files per user, excluded from backup. Sign-out or another user deletes them. Only types that conform to `CacheableView` can be stored, and Garmin activity views must never conform (adaptiv P34-2).
- **UI tests:** a Debug-only `URLProtocol` mock answers the app from recorded fixtures. `scripts/build-ipa.sh` fails if the mock is found in a Release app.

How planning works (A2):
- **Rules in AdaptivKit:** calendar markers, builder drafts, payloads and their problems, day picking and replacing are ports of the PWA's domain code. Swift tests compare them with the output of that code for the same recorded answers.
- **Writes:** a write is never sent twice. After a lost answer the app reads the view again and says what it found (`PlanSaves`, `TemplateSaves`, `StartRules`); an edit names the revision it was made from. Creating and assigning cannot be checked that way, so the app says where to look instead.
- **Builders:** one `BuilderShell` holds the loading, day fields, leave question and saving for planned workouts, general workouts and "Start workout"; the strength and cardio screens add their content. A builder is a pushed screen without the tab bar, so no tab can drop a half-filled form.
- **After a write:** `DataChanges` tells every open screen to read again.
- **Kept in memory only:** Calendar, workout and general workout answers, since they hold training that came from Garmin.

How history and activities work (A4):
- **Read-only results:** `SessionScreen` shows the running workout, or the finished-workout page of any other session. Its notes, results and times can be changed (A3); Garmin's values cannot.
- **Rules in AdaptivKit:** charts, route, records, reps and labels are ports of the PWA's code; `ActivityParityTests` compares the activity page with the PWA's own rendered page.
- **Kept in memory only:** no A4 view conforms to `CacheableView`.

How logging works (A3):
- **The log is a file:** `SessionLogStore` (AdaptivKit) keeps one log per running session in the app's container, readable after the first unlock, left out of backups and without Garmin data. Every change is written at once, so a killed app loses nothing. The log stays until the workout is finished or discarded.
- **One write at the end:** nothing is sent while logging, except cardio results on "Save results". Finish sends the whole log in one transactional write that is safe to repeat; a failed Finish keeps the log.
- **Other devices:** a running session that this device did not start shows a warning, since its log may be elsewhere.
- **Finished workouts:** notes save as they are typed, one save at a time, newest value last (`NotesAutosave`). Unsaved input is held in memory only. A copy is never sent twice. "Save as a general workout" fills in the builder and is saved from there.

How recovery, goals and coach work (A5):
- **Kept on the phone:** `/recovery` (one copy per range), `/goals` and `/coach`, as in the PWA. The Garmin table, detail pages, reviews and coach memory stay in memory only.
- **Gaps:** a day without a value is missing in a chart, never zero. Chart values and labels are built in AdaptivKit.
- **Decisions and plan requests** are sent once, because a plan request can start a real coach run. After a lost answer the app reads the view again, and a pure rule in AdaptivKit (`PlanWrite`, `ProposalWrite`, `CoachMemoryDelete`) says what came of it.
- **Accept and approve** are offered only when the server allows it and this build can show the whole change. An unknown kind of change can be rejected, not approved.
- **Review text is untrusted:** `ReportMarkdown` ports the PWA's parser to plain blocks. HTML stays text, and links and images are not opened or loaded.
- **Pending changes:** one shared `CoachModel` feeds the Coach page, the More tab's badge and Home's line (not in the PWA).

How settings, the widget and export work (A6):
- **Weekly widget:** the app reads the week summary and writes it to the App Group: the week's hours per sport and the timezone, no single activity. The widget never calls the API and holds no session. It is refreshed only when the app runs; once its week has ended it asks to open the app. Sign-out deletes the data.
- **Weigh-in reminder:** one repeating local notification with a fixed identifier (`WeighInKeeper`), off until turned on and removed at sign-out. The setting lives on the phone, not on the server. Its banner also shows while the app is open, and a tap opens the Weight page, as in the PWA. The app has one notification delegate, `RestNotificationPresenter`, which also serves the workout's alerts.
- **Coach tokens:** a new token is shown once and never stored, cached or logged. Copying keeps it on this device's clipboard for 2 minutes.
- **Sync:** sent once with a long timeout. The app reads the page again after any answer, a lost one included.
- **Export:** the CSV bytes from the API go unchanged into a temporary file with complete file protection, which is deleted after sharing and at sign-out.
- **Kept in memory only:** the weight, integrations and export views. Settings is in the view cache, as since A1.

How the redesign works (A8):
- **Design parts:** `Adaptiv/Design/` holds the colours' use, page tops, tabs, pills, popups and the floating bar; screens are put together from them. Text is DM Sans in fixed steps that grow with Dynamic Type (`Font.dm`), icons are the app's own.
- **Navigation:** four tabs under a bar that the app draws. Pages with a button at the bottom, forms and the live workout hide it. A form says that leaving would lose something through `leaveGuard`, which the back button and the swipe both obey.
- **One value or a range:** a cardio target typed as one value is sent as low and high (`forSaving`), and shown as one again (`forEditing`). Swims are typed and shown per 100 m; stored values stay seconds per km.
- **Reading a graph:** every graph is read by holding or dragging a finger on it, through `ChartScrub.swift` (`chartScrub` for Swift Charts, `holdToRead` for graphs the app draws). What it says comes from AdaptivKit, and it goes away with the finger. UIKit recognizers do it, because a SwiftUI drag would stop the page from scrolling.
- **Home's card** follows the finger with its rows, so a row opens through `HomeDrag.tap`, which ignores the end of a drag. New buttons on the card have to use it too.
- **Moving a step:** "Move up" and "Move down" also take a step into and out of a repeat (`shift`).
- **Insights and "last time"** come from the API. An older API leaves them out, and so does the app.
- **Widgets:** `WidgetSnapshot.extras` adds the goal, the training time per day and the morning (next workouts, sleep score, HRV) to the file in the App Group. They hold dates and amounts, so the widget works out the day itself and never shows yesterday's morning as today's. Still no single Garmin activity.
- **Records:** `RecordWatch` remembers the ids of workouts finished on this phone for three days, to show their records once.

## 6. Live Activities without push

- **Rest timer:** the countdown uses `Text(timerInterval:)`, which ticks on its own. Buttons (+30 s, skip) are `LiveActivityIntent`s that run in the app process and update the activity. A local notification fires at the end of the rest.
- **Active strength workout:** shows the current exercise, set and target. "Log set" is a `LiveActivityIntent` that updates the local log on the device, like ticking the set in the app; nothing is sent until Finish. While resting, the same activity shows the rest countdown (one activity per workout).
- **Cardio intervals:** each step's countdown ticks on its own. A local notification fires when a timed step ends, and the user taps Next (in the app or on the activity, a `LiveActivityIntent`) to advance, as in the PWA. Steps do not advance by themselves while the phone is locked: that would need an iPhone `HKWorkoutSession`, and HealthKit was dropped (user decision, 2026-12-23).
- **One source:** the log is the only state, the running rest and step included. `WorkoutCoordinator` follows the store and derives the activity and the pending alert from it (`WorkoutOutside`, AdaptivKit), so a change made in the app, by a button or found after a relaunch ends up the same.
- **Buttons:** the intents run in the app's process and change the log through the coordinator, also after the app was killed. "Log set" and Next carry what the activity showed, so an outdated button changes nothing, and a second tap within 1.5 s is ignored.
- **Opening the app:** a tap opens `adaptiv://session/<id>`; the scheme is not registered with iOS, so that no other app can use it.
- **Limits:** iOS ends an activity after 8 hours and the app does not restart it. An activity that the user swipes away stays away for that workout.

## 7. Backend notes (Supabase Edge Function, D-4)

- **Free plan limits (Supabase docs, 2026-12-18):** 2 s CPU per request (I/O waits excluded), 150 s wall time, 256 MB memory and 500k calls a month. **Function size (checked 2026-12-24):** 20 MB when bundled locally with the CLI, 5 MB when bundled on Supabase's servers; the API's build fails above 4.5 MB. B1 deployed 169 kB.
- **Measured:**
  - **Cloudflare Workers (T-436, T-438):** each subrequest costs about 0.43 ms of the 10 ms CPU cap, and Home's 16 reads put it at 12–13 ms. That is why the API moved.
  - **Supabase, T-437 quick run:** warm median 281 ms, and the first, cold call took 7.6 s.
  - **T-441:** the function was deployed to adaptiv-dev at 169 kB. The user chose not to run the cold and warm measurement (2026-12-18), so cold starts are unmeasured. A pg_cron keep-warm ping is the fallback if the app feels slow.
- **Scheduled jobs (B5):** pg_cron + pg_net call the function's `/v1/jobs/*` routes with a secret from Supabase Vault. pg_cron runs in UTC, so the weekly review ("Sunday 18:07 local") is called hourly on Sundays and Mondays UTC, which covers every timezone, and checks the local time in code. Nothing is switched on before B6.
- **Secrets** (Garmin API key, coach tokens, routine tokens, MyNetDiary, Axiom) go in with `supabase secrets set`. The service-role key is built into the function.
- **API auth:** the app sends the Supabase access token. The function verifies it with `getClaims` (`verify_jwt = false` at the gateway) and uses an RLS-scoped client.

## 8. What is public

The repo, the GitHub Releases `.ipa` and the SideStore source are public. The `.ipa` contains the API URL and the Supabase URL and anon key; these are public by design, so Supabase sign-ups must stay disabled and every table must keep RLS. No other configuration is compiled in.

## 9. Risks and open questions

| Risk | Plan |
|---|---|
| Apple keeps removing apps SideStore depends on (LocalDevVPN, 2026-12-10) | WireGuard is the replacement. If on-device refresh breaks entirely, fall back to reinstalling with iloader from the PC once a week (whether that keeps app data is unverified). Nothing in the app or backend depends on SideStore itself. |
| SideStore may not sign the extension or App Group correctly | Resolved by T-101: both work on the device. |
| Cardio step changes while the app is in the background | Resolved without background running: a notification at each timed step end and a Next button (§6). |
| Edge Function cold starts (7.6 s first call in T-437) | T-441 measures them; a pg_cron keep-warm ping if needed. The app shows cached data first (A1). |
| No local simulator | The GitHub macOS runner has simulators: a CI UI-test job screenshots every screen against a fixture mock API for review (plan P-10). Keep logic in AdaptivKit with tests; on-device checklists only for Live Activities, notifications and the widget. |
| CI simulators run iOS 26 only | The minimum is iOS 18, but behaviour there is not tested; on-device checks cover only the user's iOS version. |
