#!/usr/bin/env node
// Writes a SideStore / AltStore source JSON. Node built-ins only.
//
// Usage:
//   node scripts/make-source.mjs --out _site/source.json --version 0.1.0 --build 12 --size 123456 \
//     --download-url https://github.com/<owner>/<repo>/releases/download/v0.1.0-12/Adaptiv.ipa \
//     [--date 2026-12-17T12:00:00Z] [--releases releases.json] [--pages-url https://<owner>.github.io/<repo>]
//     [--environment dev|prod]
//
// Each version's description says which environment it was built for; for older entries it is read
// from the release notes.
//
// --releases is the output of `gh api repos/<owner>/<repo>/releases?per_page=100`; every release tagged
// v<version>-<build> with an .ipa asset becomes an older entry, so the source keeps its history.
// The entry given by the flags always wins over the same build found in --releases.
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";

const args = {};
for (let i = 2; i < process.argv.length; i += 2) {
  const key = process.argv[i];
  if (!key.startsWith("--")) throw new Error(`Unexpected argument: ${key}`);
  args[key.slice(2)] = process.argv[i + 1];
}

function need(name) {
  if (!args[name]) throw new Error(`Missing --${name}`);
  return args[name];
}

const repo = process.env.GITHUB_REPOSITORY ?? "patrickmenninger/adaptiv-ios";
const [owner, repoName] = repo.split("/");
const pagesUrl = (args["pages-url"] ?? `https://${owner}.github.io/${repoName}`).replace(/\/$/, "");

const BUNDLE_ID = "io.github.patrickmenninger.adaptiv"; // the original, unsuffixed ID; SideStore adds its own suffix
const MIN_OS = "18.0";

const describe = (environment) => ({ localizedDescription: `Built for the ${environment} environment.` });
if (args.environment !== undefined && !["dev", "prod"].includes(args.environment)) {
  throw new Error("--environment must be dev or prod");
}

const current = {
  version: need("version"),
  buildVersion: String(need("build")),
  date: args.date ?? new Date().toISOString(),
  downloadURL: need("download-url"),
  size: Number(need("size")),
  minOSVersion: MIN_OS,
  ...(args.environment ? describe(args.environment) : {}),
};
if (!Number.isInteger(current.size) || current.size <= 0) throw new Error("--size must be a positive integer");

const versions = new Map([[current.buildVersion, current]]);

if (args.releases) {
  const releases = JSON.parse(readFileSync(args.releases, "utf8"));
  for (const release of Array.isArray(releases) ? releases : []) {
    const match = /^v(\d+\.\d+\.\d+)-(\d+)$/.exec(release.tag_name ?? "");
    const asset = (release.assets ?? []).find((a) => a.name?.endsWith(".ipa"));
    if (!match || !asset || release.draft || release.prerelease) continue;
    const [, version, build] = match;
    if (versions.has(build)) continue;
    const environment = /Built for the (dev|prod) environment/.exec(release.body ?? "")?.[1];
    versions.set(build, {
      ...(environment ? describe(environment) : {}),
      version,
      buildVersion: build,
      date: release.published_at ?? release.created_at,
      downloadURL: asset.browser_download_url,
      size: asset.size,
      minOSVersion: MIN_OS,
    });
  }
}

// Newest first, by build number.
const sorted = [...versions.values()].sort((a, b) => Number(b.buildVersion) - Number(a.buildVersion));
const latest = sorted[0];

const source = {
  name: "Adaptiv",
  identifier: `io.github.${owner.toLowerCase()}.adaptiv.source`,
  subtitle: "Personal workout app",
  iconURL: `${pagesUrl}/icon.png`,
  website: `https://github.com/${repo}`,
  apps: [
    {
      name: "Adaptiv",
      bundleIdentifier: BUNDLE_ID,
      developerName: owner,
      subtitle: "Workout planning and logging",
      localizedDescription: "Adaptiv: a personal workout app with Live Activities.",
      iconURL: `${pagesUrl}/icon.png`,
      tintColor: "F0613A",
      versions: sorted,
      // Legacy single-version fields, for older source parsers.
      version: latest.version,
      versionDate: latest.date,
      downloadURL: latest.downloadURL,
      size: latest.size,
    },
  ],
  news: [],
};

const out = args.out ?? "source.json";
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify(source, null, 2) + "\n");
console.log(`Wrote ${out} with ${sorted.length} version(s); latest ${latest.version} (${latest.buildVersion}).`);
