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

The recovery, goal, plan and coach files need adaptiv's `supabase/seed-parity.sql` on top of the demo
seed. The ids of the goals, proposals and reports are found from the list answers; `proposal-*.json` are one of
each kind of change, and `plan-review*.json` a reviewable, a stale and an unreadable plan.

`session-live-strength.json`, `session-live-cardio.json` and `performance.json` were **written by hand** from the
types in adaptiv's `docs/api.md`, not recorded: a running session needs writes, and the database was not to be
used. Their values are made up (ids such as `00000000-0000-4000-8000-000000000101`; the exercises and their library
rows are those of `planning.json`). `recording.json` does not list them. They were compared with
real local answers on 2026-12-23: same fields and types (the seed has no example of `exerciseNotes`). The
recorder can read `performance.json` (a plain read), so the next recording replaces the hand-made one; it cannot
make the two live sessions.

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

`plan-questionnaire-expected.json` is what the web app's `domain/coaching/questionnaires.ts` says: the questions
of all nine goal types, what `validateAnswers` gives for made-up answers, `prefill` and `eventDateDiffers`. It was
made by a Node 24 script that runs that file (with `zod` from the web app's modules and `isRealIsoDate` from its
goal schema); make it again when the questionnaire changes. `PlanQuestionnaireParityTests` compares the app with it.

`plan-review-expected.json` is what the web app's plan review says about `plan-review.json`,
`plan-review-stale.json` and a made-up plan written in the file: the weeks for both week starts with each
workout's lines, the decision bodies and refusals for some choices, phase lengths and staleness. It was made by a
Node 24 script that runs `domain/coaching/plan-proposal.ts` and the format functions `weeks.tsx` calls; make it
again when those files are recorded again. `PlanReviewParityTests` compares the app with it.

`coach-expected.json` is what the web app's own code says about made-up coach data: the blocks its
`domain/coaching/report-markdown.ts` reads from the texts in the file (the recorded report among them), the subject,
targets and goal of made-up proposals (`proposal-diff.ts`, `proposal-targets.ts`), the labels, the order of
recommendations (`recommendations.ts`), the "Covers … written …" line (`report-body.tsx`) and the cursor
(`report-list.ts`). It was made by a Node 24 script that bundles those files with rolldown from the web app's
modules; make it again when they or `coach-report.json` change. `CoachParityTests` compares the app with it.

`proposal-expected.json` is what the web app's own proposal page says: `coach/proposals/[id]/page.tsx`, with its
`diff-view.tsx` and `decision-forms.tsx`, rendered to static HTML for the `proposal-*.json` recordings and for
views made from them by editing (decided, stale, unreadable diff, unknown rules; kept in the file), one line for
each block. The week list is replaced by a marker. It was made by a Node 24 script that bundles the page with
rolldown from the web app's modules, with the data loading stubbed; make it again when the page or those
recordings change. `ProposalParityTests` compares the app with it.

`cardio-expected.json` is the same for the cardio builder: form states with the payload or problems the web app's
`cardio-builder`, `schema` and `plan-issues` modules give for them, its step summaries and preview, and how typed
digits become times. All of it is made up apart from the states loaded from `workout-cardio.json`.

`week-widget-expected.json` is what the web app's own widget code says: `loadWeekSummary` for four weeks of the demo
seed, and `buildWeekSummary` for made-up weeks (nothing planned, "+N untimed", part-finished, real time, quarter
hours), each with the texts of `lib/widget/render.tsx` and the arcs of `lib/widget/rings.ts`. It was made on
2026-12-23 by a Node 24 script that bundles those files with rolldown; make it again when that code changes.

`usage.json` is written by hand after `GET /v1/usage` in `docs/api.md`.

The fields the redesign added (A8.0) were **put in by hand** into the recorded answers, with made-up values: `detail`,
`training`, `plannedDurationS`, `last`, `build`, `thisWeek`, `insights` and `lastSteps`. The next recording replaces them.
