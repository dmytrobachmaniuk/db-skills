// Repro helpers for qa-storm runs (copied by the qa-storm skill). Seats import it as ../../lib/lib.mjs from candidates/<S>/.
// Contract the repros rely on: exit 1 = bug present, 0 = absent, 2 = could not tell.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

// KEY=VALUE lines; # comments and blanks skipped; surrounding quotes dropped. Never printed.
export function readEnv(file) {
  const out = {};
  for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)\s*$/);
    if (!m) continue;
    out[m[1]] = m[2].replace(/^(['"])(.*)\1$/, '$2');
  }
  return out;
}

// client(base)(path, { method, token, body, headers }) -> { status, json, data, text, headers }
export function client(base) {
  return async (path, opts = {}) => {
    const headers = { ...(opts.headers || {}) };
    if (opts.token) headers.authorization = `Bearer ${opts.token}`;
    let body;
    if (opts.body !== undefined && opts.body !== null) { headers['content-type'] = 'application/json'; body = JSON.stringify(opts.body); }
    const res = await fetch(base + path, { method: opts.method || 'GET', headers, body });
    const text = await res.text();
    let json = null;
    try { json = text ? JSON.parse(text) : null; } catch {}
    const data = json && typeof json === 'object' && !Array.isArray(json) && 'data' in json ? json.data : json;
    return { status: res.status, json, data, text, headers: res.headers };
  };
}

// Playwright resolved from the frontend package (STORM_PW or the given package.json).
export function browser(pwFrom = process.env.STORM_PW) {
  const require = createRequire(pwFrom);
  let pw;
  try { pw = require('playwright'); } catch { pw = require('@playwright/test'); }
  return pw.chromium;
}

export class SetupError extends Error {}
export class Verdict extends Error {
  constructor(expected, observed) { super('verdict'); this.expected = expected; this.observed = observed; }
}
export const need = (cond, what) => { if (!cond) throw new SetupError(what); };
export function verdict(expected, observed) { throw new Verdict(expected, observed); }

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
export async function repro(fn) {
  const control = process.argv.includes('--control');
  try {
    await fn({ control });
    console.log('no verdict reached'); process.exit(2);
  } catch (e) {
    if (e instanceof Verdict) {
      console.log(`expected: ${JSON.stringify(e.expected)}`);
      console.log(`observed: ${JSON.stringify(e.observed)}`);
      if (same(e.expected, e.observed)) { console.log('NO BUG'); process.exit(0); }
      console.log('BUG PRESENT'); process.exit(1);
    }
    console.log(`COULD NOT TELL: ${e instanceof SetupError ? e.message : (e?.stack || e)}`); process.exit(2);
  }
}
