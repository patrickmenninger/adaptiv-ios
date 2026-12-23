import assert from "node:assert/strict";
import { test } from "node:test";
import { testsToRepeat } from "./tests-to-repeat.mjs";

const line = (name, event) => `Test Case '-[AdaptivUITests.HomeUITests ${name}]' ${event}`;
const started = (name, iteration = 1) => line(name, `started (Iteration ${iteration} of 2).`);
const passed = (name) => line(name, "passed (1.000 seconds).");
const failed = (name) => line(name, "failed (1.000 seconds).");
const restarted = "Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.";
const ended = "Test Suite 'Selected tests' passed at 2026-12-23 02:30:05.911.";
const log = (...lines) => lines.join("\n");

test("a test that failed once, before the runner restarted, is repeated", () => {
  assert.deepEqual(
    testsToRepeat(log(started("testA"), failed("testA"), restarted, started("testB"), passed("testB"), ended)),
    ["AdaptivUITests/HomeUITests/testA"]);
});

test("a test that the restart cut off is repeated", () => {
  assert.deepEqual(
    testsToRepeat(log(started("testA"), restarted, started("testB"), passed("testB"), ended)),
    ["AdaptivUITests/HomeUITests/testA"]);
});

test("a test that passed its second attempt is left alone", () => {
  assert.deepEqual(
    testsToRepeat(log(
      started("testA"), failed("testA"), started("testA", 2), passed("testA"),
      started("testB"), failed("testB"), restarted, started("testC"), passed("testC"), ended)),
    ["AdaptivUITests/HomeUITests/testB"]);
});

test("a test that failed twice stops everything", () => {
  assert.throws(
    () => testsToRepeat(log(
      started("testA"), failed("testA"), started("testA", 2), failed("testA"),
      started("testB"), failed("testB"), restarted, started("testC"), passed("testC"), ended)),
    /failed twice: AdaptivUITests\/HomeUITests\/testA/);
});

test("a run that did not finish may miss tests, so nothing is repeated", () => {
  assert.throws(() => testsToRepeat(log(started("testA"), failed("testA"), restarted)), /did not finish/);
  assert.throws(
    () => testsToRepeat(log(started("testA"), failed("testA"), ended, restarted, started("testB"))),
    /did not finish/);
  assert.throws(() => testsToRepeat(""), /did not finish/);
});

test("a failure without a failed test is not hidden", () => {
  assert.throws(() => testsToRepeat(log(started("testA"), passed("testA"), ended)), /something else did/);
});
