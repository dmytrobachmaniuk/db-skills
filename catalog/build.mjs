#!/usr/bin/env node
// Builds catalog/skills.json: every skill this machine can use, with the hand-written
// Ukrainian part from curated.json. Run after ckit changes what is installed:
//   node catalog/build.mjs            (ckit -Only catalog does the same)
// Sources: the trimmed pstack (menu, hidden/, principles/), ponytail, installed plugins,
// skills/ of this repo, ~/.claude/skills, plus curated-only entries (Claude Code built-ins,
// spec-kit, Anthropic document skills) that live nowhere on disk.
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = dirname(HERE);
const CLAUDE = join(homedir(), '.claude');
const fork = join(CLAUDE, 'custom-plugins');

function frontmatter(file) {
  const text = readFileSync(file, 'utf8').replace(/\r/g, '');
  const m = text.match(/^---\n([\s\S]*?)\n---/);
  if (!m) return {};
  const fm = m[1];
  const name = fm.match(/^name:\s*(.*)$/m)?.[1]?.trim();
  const i = fm.search(/^description:/m);
  let desc = '';
  if (i >= 0) {
    desc = fm.slice(i + 12);
    const j = desc.search(/\n[A-Za-z_-]+:/);
    if (j >= 0) desc = desc.slice(0, j);
    desc = desc.replace(/^\s*>-?\s*/, '').replace(/\s+/g, ' ').trim().replace(/^"(.*)"$/, '$1').replace(/\\"/g, '"');
  }
  return { name, desc };
}

function scan(dir, pack, status, invoke) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir, { withFileTypes: true })
    .filter(d => d.isDirectory() && existsSync(join(dir, d.name, 'SKILL.md')))
    .map(d => {
      const path = join(dir, d.name, 'SKILL.md');
      const { name = d.name, desc } = frontmatter(path);
      return { name, pack, status, invoke: invoke(name), path, desc };
    });
}

// Plugins that serve one other project (for example content-ops) stay out of the catalog:
// they have their own triggers there.
const SKIP_PLUGINS = ['content-ops'];

const installed = (() => {
  try { return Object.keys(JSON.parse(readFileSync(join(CLAUDE, 'plugins', 'installed_plugins.json'), 'utf8')).plugins); }
  catch { return []; }
})();
function pluginSkills(id) {
  const [plugin, market] = id.split('@');
  const base = join(CLAUDE, 'plugins', 'cache', market, plugin);
  if (!existsSync(base)) return [];
  const version = readdirSync(base).sort((a, b) => a.localeCompare(b, undefined, { numeric: true })).pop();
  return scan(join(base, version, 'skills'), plugin, 'plugin', n => `/${plugin}:${n}`);
}

const byPath = n => `прочитати шлях (схований, не в меню)`;
const found = [
  ...scan(join(fork, 'pstack', 'skills'), 'pstack', 'menu', n => `/pstack:${n}`),
  ...scan(join(fork, 'pstack', 'hidden'), 'pstack', 'hidden', byPath),
  ...scan(join(fork, 'pstack', 'principles'), 'pstack', 'principle', () => 'читає poteto-mode; або прочитати шлях'),
  ...scan(join(fork, 'ponytail', 'skills'), 'ponytail', 'menu', n => `/ponytail:${n}`),
  ...installed.filter(id => !/^(pstack|ponytail)@/.test(id) && !SKIP_PLUGINS.includes(id.split('@')[0])).flatMap(pluginSkills),
  ...scan(join(REPO, 'skills'), 'db-skills', 'project', n => `/${n}`),
  ...scan(join(REPO, 'private', 'skills'), 'db-skills', 'project', n => `/${n}`),
  ...scan(join(CLAUDE, 'skills'), 'user', 'user', n => `/${n}`),
];

const curated = JSON.parse(readFileSync(join(HERE, 'curated.json'), 'utf8'));
const seen = new Set();
const out = [];
for (const s of found) {
  if (seen.has(s.name)) {
    // a db-skills skill also present in ~/.claude/skills (done-styles): keep the repo row
    continue;
  }
  seen.add(s.name);
  const c = curated.skills[s.name] || {};
  out.push({ ...s, ...c, curated: Boolean(curated.skills[s.name]) });
}
for (const e of curated.extra) {
  if (seen.has(e.name)) continue;
  seen.add(e.name);
  out.push({ path: null, desc: '', ...e, curated: true });
}
const order = ['plan', 'design', 'build', 'test', 'ship', 'maintain', 'any', 'principle'];
out.sort((a, b) => order.indexOf(a.stage ?? 'any') - order.indexOf(b.stage ?? 'any') || a.name.localeCompare(b.name));

writeFileSync(join(HERE, 'skills.json'), JSON.stringify({ built: new Date().toISOString().slice(0, 10), skills: out }, null, 1) + '\n');
const raw = out.filter(s => !s.curated).map(s => `${s.pack}/${s.name}`);
console.log(`catalog: ${out.length} skills → catalog/skills.json`);
if (raw.length) console.log(`не розібрано (немає в curated.json, шукається лише англійським описом): ${raw.join(', ')}`);

