#!/usr/bin/env node
// Which UI test classes a push has to run: `SmokeUITests` always, and the class of each changed screen.
// Node built-ins only.
//
// Usage: git diff --name-only <base> HEAD | node scripts/ui-tests-for.mjs   (or `--all`)
// Prints class names, one per line. Prints nothing when no app code changed.
import { readFileSync, realpathSync } from "node:fs";
import { fileURLToPath } from "node:url";

/** The first match wins. Anything else in the app is covered by the smoke tests. */
export const AREAS = [
  [/^Adaptiv\/Screens\/Home\//, "HomeUITests"],
  [/^Adaptiv\/Screens\/Calendar\//, "CalendarUITests"],
  [/^Adaptiv\/Screens\/(Workout|FinishedWorkout)\//, "WorkoutUITests"],
  [/^Adaptiv\/Screens\/(Builder|Exercises|Templates|Library)\//, "LibraryUITests"],
  [/^Adaptiv\/Screens\/Recovery\//, "RecoveryUITests"],
  [/^Adaptiv\/Screens\/Goals\//, "GoalsUITests"],
  [/^Adaptiv\/Screens\/Coach\//, "CoachUITests"],
  [/^Adaptiv\/Screens\/(History|Activity|Records)\//, "HistoryUITests"],
  [/^Adaptiv\/Screens\/(Settings|Integrations|Export|Weight|Widgets)\//, "SettingsUITests"],
  [/^Adaptiv\/Screens\/Session\//, "LoggingUITests"],
  [/^Adaptiv\/Data\/(Session|Strength|Cardio|Workout(Coordinator|Activities))/, "LoggingUITests"],
  [/^AdaptivWidgets\//, "LiveActivityUITests"],
  [/^Adaptiv\/UITestSupport\/ActivityGallery/, "LiveActivityUITests"],
];

/** What can change the app or its tests. */
const APP = /^(Adaptiv|AdaptivWidgets|AdaptivUITests|Shared)\/|^AdaptivKit\/Sources\/|^project\.yml$|^\.github\/workflows\/build\.yml$/;

export const ALL = ["SmokeUITests", ...new Set(AREAS.map(([, name]) => name))];

/** `read` gives the text of a changed test file, to find the classes in it. */
export function testsFor(files, read = () => "") {
  const changed = files.filter((file) => APP.test(file));
  if (changed.length === 0) return [];
  const names = new Set(["SmokeUITests"]);
  for (const file of changed) {
    const area = AREAS.find(([pattern]) => pattern.test(file));
    if (area) names.add(area[1]);
    // A changed test runs, whatever it is about.
    if (/^AdaptivUITests\//.test(file)) {
      for (const [, name] of read(file).matchAll(/^final class (\w+): UITestCase/gm)) names.add(name);
    }
  }
  return [...names];
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv[2] === "--all") {
    console.log(ALL.join("\n"));
  } else {
    const files = readFileSync(0, "utf8").split(/\r?\n/).filter(Boolean);
    const read = (file) => {
      try {
        return readFileSync(file, "utf8");
      } catch {
        return ""; // deleted
      }
    };
    const names = testsFor(files, read);
    if (names.length > 0) console.log(names.join("\n"));
  }
}
