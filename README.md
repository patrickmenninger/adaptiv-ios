# Adaptiv iOS

A native SwiftUI client for Adaptiv, a personal training dashboard. Built for one user, sideloaded with SideStore on a free Apple ID. See [architecture.md](architecture.md) for the approach and [TASKS.md](TASKS.md) for progress.

## Secret protection

This repo is public. After cloning, enable the gitleaks pre-commit hook:

```sh
git config core.hooksPath .githooks
```

The hook needs [gitleaks](https://github.com/gitleaks/gitleaks) (`winget install Gitleaks.Gitleaks` on Windows) and blocks the commit if gitleaks is missing. CI runs gitleaks on every push, and GitHub push protection is on.

## Build configuration

The app is built with public values only, taken from GitHub Actions **variables** (Settings > Secrets and variables > Actions > Variables):

| Variable | Value |
|---|---|
| `DEV_API_URL`, `PROD_API_URL` | The `api` function URL, `https://<ref>.supabase.co/functions/v1/api`, without a trailing slash |
| `DEV_SUPABASE_URL`, `PROD_SUPABASE_URL` | The project URL of the same project, `https://<ref>.supabase.co` |
| `DEV_SUPABASE_ANON_KEY`, `PROD_SUPABASE_ANON_KEY` | The publishable key (`sb_publishable_...`) or the legacy anon key |

These values end up in the public `.ipa`. **Never** put the service-role key or a secret key (`sb_secret_...`) in them; the generator refuses both.

The Build workflow uses the `DEV_` set. The Release workflow asks for `dev` (default) or `prod`.

`scripts/make-config.mjs` turns the values into `Config.xcconfig` (gitignored), which XcodeGen requires. To generate it locally (PowerShell):

```powershell
$env:ADAPTIV_ENV = 'dev'
$env:ADAPTIV_API_URL = 'https://<ref>.supabase.co/functions/v1/api'
$env:ADAPTIV_SUPABASE_URL = 'https://<ref>.supabase.co'
$env:ADAPTIV_SUPABASE_ANON_KEY = '<publishable key>'
node scripts/make-config.mjs
```

Its tests run with `node --test scripts/make-config.test.mjs`.

## UI tests and screenshots

The Build workflow builds the tests once (`ui-build`); its `ui-test` jobs run `AdaptivUITests` on an iOS simulator against a mock server inside the Debug app (`Adaptiv/UITestSupport`), so it needs no configuration variables and sends nothing over the network. A push runs them in light mode, split into seven groups that run at the same time (`foundation`: sign-in, profile, calendar and Garmin review; `training`: history and activities; `workouts`: linking an activity to a workout; `builders`: the workout builders and general workouts; `library`: exercises, records and finished workouts; `settings`: settings, coach access, weight, integrations, export and the Widgets page; `screens`: every other test). Dark mode and large text run once per milestone: `gh workflow run build.yml --ref <branch> -f full=true`. Each job uploads screenshots as `screenshots-<mode>-<group>`. Release builds do not contain the mock.

## Status

Setup and the SideStore pipeline spike (T-101) are done. Development follows [docs/migration-plan.md](docs/migration-plan.md): backend milestones B1–B6, then app milestones A1–A7.
