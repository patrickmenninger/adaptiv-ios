# Fixtures

Answers of the API, recorded by `scripts/record-fixtures.mjs` from a **local** Supabase stack holding
adaptiv's synthetic seed data. The person in them ("Alex") is fictional; there is no real person's data,
token or key. `recording.json` says when they were recorded.

Record again with the local stack running:

```
node scripts/record-fixtures.mjs --adaptiv <path to the adaptiv checkout>
```

Cases the seed does not have (missing data, unknown values) are made in the tests by editing these files in
memory, not stored here.
