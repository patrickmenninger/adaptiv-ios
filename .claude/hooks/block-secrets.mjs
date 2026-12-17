#!/usr/bin/env node
// PreToolUse hook for Edit|Write|MultiEdit|NotebookEdit.
// Blocks (exit 2) any edit that would write a hardcoded secret or a secret file.
// This repo is public: see CLAUDE.md §2. Never print the matched value.

import { readFileSync } from 'node:fs';
import { basename } from 'node:path';

const PREFIXED_RULES = [
  ['AWS access key', /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/],
  ['GitHub token', /\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,}/],
  ['GitHub fine-grained token', /\bgithub_pat_[A-Za-z0-9_]{50,}/],
  ['Anthropic key', /\bsk-ant-[A-Za-z0-9_-]{20,}/],
  ['OpenAI-style key', /\bsk-(?:proj-)?[A-Za-z0-9_-]{32,}/],
  ['Stripe key', /\b(?:sk|rk)_(?:live|test)_[A-Za-z0-9]{20,}/],
  ['Slack token', /\bxox[abposr]-[A-Za-z0-9-]{10,}/],
  ['Google API key', /\bAIza[0-9A-Za-z_-]{35}\b/],
  ['Supabase secret key', /\bsb_secret_[A-Za-z0-9_-]{20,}/],
  ['Private key block', /-{5}BEGIN[A-Z ]*PRIVATE KEY-{5}/],
  ['JWT (Supabase keys, access tokens)', /\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/],
  ['URL with embedded credentials', /\b[a-z][a-z0-9+.-]*:\/\/[^\s:@/]+:[^\s:@/]{8,}@/i],
];

// name = "value" / name: 'value' / "name": "value"
const ASSIGNMENT =
  /(api[_-]?key|apikey|secret|token|passw(?:or)?d|passwd|private[_-]?key|access[_-]?key|client[_-]?secret|signing[_-]?key|auth[_-]?key)["']?\s*[:=]\s*["'`]([^"'`\s]{16,})["'`]/gi;

const PLACEHOLDER = /(example|placeholder|changeme|change_me|dummy|redacted|your[_-]|xxxx|<|>|\$\{|\$\(|\\\(|\*\*\*|\.\.\.)/i;

const SECRET_FILE = /^(?:\.env(?:\..+)?|\.dev\.vars|.+\.(?:p12|p8|pem|key|mobileprovision|cer)|Secrets\.xcconfig)$/i;
const ALLOWED_FILE = /^\.env\.example$/i;

function entropy(s) {
  const counts = new Map();
  for (const c of s) counts.set(c, (counts.get(c) ?? 0) + 1);
  let h = 0;
  for (const n of counts.values()) {
    const p = n / s.length;
    h -= p * Math.log2(p);
  }
  return h;
}

function textsFrom(toolInput) {
  const out = [];
  if (typeof toolInput.content === 'string') out.push(toolInput.content);
  if (typeof toolInput.new_string === 'string') out.push(toolInput.new_string);
  if (typeof toolInput.new_source === 'string') out.push(toolInput.new_source);
  if (Array.isArray(toolInput.edits)) {
    for (const e of toolInput.edits) if (typeof e?.new_string === 'string') out.push(e.new_string);
  }
  return out;
}

export function findSecrets(toolInput) {
  const findings = [];
  const filePath = typeof toolInput.file_path === 'string' ? toolInput.file_path
    : typeof toolInput.notebook_path === 'string' ? toolInput.notebook_path : '';
  const name = basename(filePath.replace(/\\/g, '/'));
  if (name && SECRET_FILE.test(name) && !ALLOWED_FILE.test(name)) {
    findings.push(`writing a secret file (${name})`);
  }
  for (const text of textsFrom(toolInput)) {
    for (const [label, re] of PREFIXED_RULES) {
      if (re.test(text)) findings.push(label);
    }
    for (const m of text.matchAll(ASSIGNMENT)) {
      const value = m[2];
      if (PLACEHOLDER.test(value)) continue;
      if (entropy(value) < 3.5) continue;
      findings.push(`hardcoded value assigned to "${m[1]}"`);
    }
  }
  return [...new Set(findings)];
}

function main() {
  let input;
  try {
    input = JSON.parse(readFileSync(0, 'utf8'));
  } catch (err) {
    // Fail closed: if the hook cannot read its input, block the edit.
    process.stderr.write(`block-secrets: could not parse hook input (${err.message}); blocking.\n`);
    process.exit(2);
  }
  const findings = findSecrets(input.tool_input ?? {});
  if (findings.length === 0) process.exit(0);
  process.stderr.write(
    'Blocked by .claude/hooks/block-secrets.mjs: this repo is public (CLAUDE.md §2).\n' +
      `Found: ${findings.join('; ')}.\n` +
      'Keep secrets in the Workers backend (wrangler secrets) and never in this repo or the app binary. ' +
      'If this is a placeholder, use an obvious placeholder such as "<your-key>".\n',
  );
  process.exit(2);
}

main();
