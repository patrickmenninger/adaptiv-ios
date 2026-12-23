import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { planCopies } from "./collect-screenshots.mjs";

const ID = "0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0";

function attachment(file, name, extra = {}) {
  return { exportedFileName: file, suggestedHumanReadableName: name, isAssociatedWithFailure: false, ...extra };
}

test("names the files after the attachments and keeps them unique", () => {
  const manifest = [
    { attachments: [attachment("a.png", `01-sign-in-light_0_${ID}.png`)] },
    { attachments: [attachment("b.png", `01-sign-in-light_1_${ID}.png`)] },
  ];
  assert.deepEqual(planCopies(manifest), [
    { from: "a.png", to: "01-sign-in-light.png" },
    { from: "b.png", to: "01-sign-in-light-2.png" },
  ]);
});

test("keeps failure images, and drops other attachments", () => {
  const manifest = [
    {
      attachments: [
        attachment("a.txt", "Debug description_0.txt"),
        attachment("b.png", `Screenshot_0_${ID}.png`),
        attachment("c.png", `UI Snapshot_1_${ID}.png`, { isAssociatedWithFailure: true }),
        attachment("../d.png", "02-home-light.png"),
      ],
    },
  ];
  assert.deepEqual(planCopies(manifest), [{ from: "c.png", to: "failure-UI-Snapshot.png" }]);
});

test("the command copies the files and fails when there are none", () => {
  const script = fileURLToPath(new URL("./collect-screenshots.mjs", import.meta.url));
  const directory = mkdtempSync(join(tmpdir(), "screenshots-"));
  try {
    const output = join(directory, "out");
    const run = () =>
      execFileSync(process.execPath, [script, "--in", directory, "--out", output], { stdio: "pipe" });

    writeFileSync(join(directory, "manifest.json"), "[]");
    assert.throws(run);

    writeFileSync(join(directory, "a.png"), "image");
    writeFileSync(
      join(directory, "manifest.json"),
      JSON.stringify([{ attachments: [attachment("a.png", `02-home-dark_0_${ID}.png`)] }]),
    );
    run();
    assert.deepEqual(readdirSync(output), ["02-home-dark.png"]);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test("keeps three-digit screenshot numbers", () => {
  const manifest = [{ attachments: [attachment("d.png", `100-builder-dark_0_${ID}.png`)] }];
  assert.deepEqual(planCopies(manifest), [{ from: "d.png", to: "100-builder-dark.png" }]);
});
