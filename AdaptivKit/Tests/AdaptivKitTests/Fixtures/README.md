# Fixtures

Answers of the API, recorded by `scripts/record-fixtures.mjs` from a **local** Supabase stack holding
adaptiv's synthetic seed data. The person in them ("Alex") is fictional; there is no real person's data,
token or key. `recording.json` says when they were recorded and from which path.

Record again with the local stack running:

```
node scripts/record-fixtures.mjs --adaptiv <path to the adaptiv checkout>
```

`--only calendar-week.json,planning.json` writes just those files. The ids of the workouts and general
workouts are found from the list answers. `catalog.json` is cut to its first 40 items.

The dates are those of the recording day, so tests that compare them change when the files are recorded again.

`session-live-strength.json`, `session-live-cardio.json` and `performance.json` were **written by hand** from the
types in adaptiv's `docs/api.md`, not recorded: a running session needs writes, and the database was not to be
used. Their values are made up (ids such as `00000000-0000-4000-8000-000000000101`; the exercises and their library
rows are those of `planning.json`). `recording.json` does not list them. They were compared with
real local answers on 2026-12-23: same fields and types (the seed has no example of `exerciseNotes`). The recorder can read `performance.json` (a plain read), so the next recording replaces the
hand-made one; it cannot make the two live sessions.

Cases the seed does not have (missing data, unknown values) are made in the tests by
editing these files in memory, not stored here.

The UI tests bundle these files too and serve them from the app's mock (`Adaptiv/UITestSupport`).

Samples are cut to their first 1000 points. In `session-strength.json` the ids of the comparison cards and
their blocks are placeholders, because a secret scan takes `"key": "<random id>"` for a key.

`calendar-expected.json` is not an API answer: it holds the markers, summaries and totals that the web app's own
code (`src/domain/calendar`) gives for `calendar-month.json` and `calendar-week.json`. It was made by running that
code on the two files, and must be made again whenever they are recorded again.

`workout-expected.json` is not an API answer either: it holds what the web app's own code says about the three
recorded workouts (`workout-strength`, `-cardio`, `-completed`): header, stats, sets, step rows, chart bars and
words, muscles, delete warning and Garmin line. It was made by a Node 24 script that runs the web app's
`src/domain` modules, and the small helpers cut out of its `.tsx` files, on the three answers. Make it again
whenever they are recorded again.

`activity-expected.json` is not an API answer either: it holds the texts of the web app's own activity page
(`garmin-details.tsx`, rendered on 2026-12-22 from `activity-gps`, `activity-no-gps` and `activity-no-hr`), in
kilometres and in miles. `ActivityParityTests` compares the app with it.

`cardio-expected.json` is the same for the cardio builder: form states with the payload or problems the web app's
`cardio-builder`, `schema` and `plan-issues` modules give for them, its step summaries and preview, and how typed
digits become times. All of it is made up apart from the states loaded from `workout-cardio.json`.
