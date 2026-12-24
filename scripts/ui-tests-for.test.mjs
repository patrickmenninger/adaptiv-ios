import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { ALL, testsFor } from "./ui-tests-for.mjs";

test("documents and Swift tests need no UI test", () => {
  assert.deepEqual(testsFor(["TASKS.md", "AdaptivKit/Tests/AdaptivKitTests/UnitFormatTests.swift"]), []);
});

test("a changed screen runs its class and the smoke tests", () => {
  assert.deepEqual(testsFor(["Adaptiv/Screens/Calendar/WeekList.swift"]), ["SmokeUITests", "CalendarUITests"]);
  assert.deepEqual(testsFor(["Adaptiv/Theme/Theme.swift"]), ["SmokeUITests"]);
  assert.deepEqual(testsFor(["AdaptivWidgets/WeekWidget.swift"]), ["SmokeUITests", "LiveActivityUITests"]);
});

test("a changed test file runs its own classes", () => {
  const read = () => "final class GoalsUITests: UITestCase {\n}\nfinal class CoachUITests: UITestCase {\n}";
  assert.deepEqual(testsFor(["AdaptivUITests/ScreenUITests.swift"], read), [
    "SmokeUITests", "GoalsUITests", "CoachUITests",
  ]);
});

test("the full run names every class there is, and no other", () => {
  const folder = new URL("../AdaptivUITests/", import.meta.url);
  const classes = readdirSync(folder).flatMap((file) =>
    [...readFileSync(new URL(file, folder), "utf8").matchAll(/^final class (\w+): UITestCase/gm)].map((m) => m[1]),
  );
  assert.deepEqual([...ALL].sort(), classes.sort());
});
