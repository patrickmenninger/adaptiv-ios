#!/usr/bin/env node
// Copies the screenshots of `xcrun xcresulttool export attachments` into files named after the attachment.
// Node built-ins only.
//
// Usage: node scripts/collect-screenshots.mjs --in <export dir> --out <dir>
import { copyFileSync, mkdirSync, readFileSync, realpathSync } from "node:fs";
import { extname, join } from "node:path";
import { fileURLToPath } from "node:url";

const IMAGE = /^\.(png|jpe?g|heic)$/i;
// xcresulttool adds "_<index>_<UUID>" to the attachment's name.
const SUFFIX = /_\d+_[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/i;
// The tests name their screenshots "01-sign-in-light".
const OURS = /^\d{2,3}-/;

/**
 * The copies to make from the export's manifest.json: our screenshots, and the images Xcode attached to
 * a failure. Names are safe as file names and unique.
 */
export function planCopies(manifest) {
  if (!Array.isArray(manifest)) throw new Error("manifest.json is not a list");
  const used = new Set();
  const copies = [];
  for (const test of manifest) {
    for (const attachment of test.attachments ?? []) {
      const from = attachment.exportedFileName;
      if (typeof from !== "string" || /[\\/]/.test(from)) continue;
      const extension = extname(from).toLowerCase();
      if (!IMAGE.test(extension)) continue;

      const suggested = String(attachment.suggestedHumanReadableName ?? from);
      let name = suggested.slice(0, suggested.length - extname(suggested).length).replace(SUFFIX, "");
      if (!OURS.test(name)) {
        if (!attachment.isAssociatedWithFailure) continue;
        name = `failure-${name}`;
      }
      name = name.replace(/[^A-Za-z0-9._-]+/g, "-");

      let unique = name;
      for (let number = 2; used.has(unique); number += 1) unique = `${name}-${number}`;
      used.add(unique);
      copies.push({ from, to: `${unique}${extension}` });
    }
  }
  return copies;
}

function main(argv) {
  if (argv.length !== 4 || argv[0] !== "--in" || argv[2] !== "--out") {
    throw new Error("Usage: collect-screenshots.mjs --in <export dir> --out <dir>");
  }
  const [, input, , output] = argv;
  const copies = planCopies(JSON.parse(readFileSync(join(input, "manifest.json"), "utf8")));
  if (copies.length === 0) throw new Error("The export holds no screenshots");
  mkdirSync(output, { recursive: true });
  for (const { from, to } of copies) copyFileSync(join(input, from), join(output, to));
  console.log(`Collected ${copies.length} screenshots into ${output}`);
}

// realpath: import.meta.url has symlinks resolved, and a mismatch would skip the command silently.
if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(`ERROR: ${error.message}`);
    process.exit(1);
  }
}
