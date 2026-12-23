#!/usr/bin/env node
// Lists the UI tests of an xcodebuild log that failed without their second attempt, one
// "AdaptivUITests/Class/test" per line. `-retry-tests-on-failure` repeats a failed test, but not when the
// test runner restarted first. Node built-ins only.
//
// Usage: node scripts/tests-to-repeat.mjs <log>
// Exits with 1, and prints why, when repeating them cannot make the run pass.
import { readFileSync, realpathSync } from "node:fs";
import { fileURLToPath } from "node:url";

const CASE = /^Test Case '-\[(\w+)\.(\w+) (\w+)\]' (started|passed|failed)\b/;
const RUN_ENDED = /^Test Suite '(Selected|All) tests' (passed|failed) at /;

export function testsToRepeat(log) {
  const tests = new Map();
  let ended = false;
  for (const line of log.split(/\r?\n/)) {
    if (RUN_ENDED.test(line)) ended = true;
    const match = CASE.exec(line);
    if (!match) continue;
    const [, target, suite, name, event] = match;
    const id = `${target}/${suite}/${name}`;
    const test = tests.get(id) ?? { attempts: 0, passed: false };
    if (event === "started") {
      test.attempts += 1;
      ended = false;
    }
    if (event === "passed") test.passed = true;
    tests.set(id, test);
  }
  // Without its end, tests may be missing that never started.
  if (!ended) throw new Error("the test run did not finish");
  const failed = [...tests].filter(([, test]) => !test.passed);
  if (failed.length === 0) throw new Error("no test failed, so something else did");
  const twice = failed.filter(([, test]) => test.attempts > 1).map(([id]) => id);
  if (twice.length > 0) throw new Error(`failed twice: ${twice.join(", ")}`);
  return failed.map(([id]) => id);
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    if (process.argv.length !== 3) throw new Error("Usage: tests-to-repeat.mjs <log>");
    console.log(testsToRepeat(readFileSync(process.argv[2], "utf8")).join("\n"));
  } catch (error) {
    console.error(`Not repeated: ${error.message}`);
    process.exit(1);
  }
}
