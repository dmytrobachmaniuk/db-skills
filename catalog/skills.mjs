#!/usr/bin/env node
// skills — find the skill for a task in catalog/skills.json (built by catalog/build.mjs).
//   skills <задача словами>     3–5 best matches: what it does, how to call it, what is close
//   skills show <назва>         one skill in full, with the path to its SKILL.md
//   skills                      everything in the menu, by stage (--all adds hidden skills and principles)
//   skills --json <задача>      the same matches as JSON, for an agent
// Search is by words with Ukrainian endings trimmed, weighted: «коли брати» and name first,
// then the Ukrainian line, then the upstream English description.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const { built, skills } = JSON.parse(readFileSync(join(HERE, 'skills.json'), 'utf8'));
const args = process.argv.slice(2);
const json = args.includes('--json');
const all = args.includes('--all');
const words = args.filter(a => !a.startsWith('--'));

const STAGE = { plan: 'Зрозуміти й спланувати', design: 'Спроєктувати', build: 'Писати код і тексти', test: 'Перевірити', ship: 'Оформити й здати', maintain: 'Підтримувати', any: 'Будь-коли', principle: 'Принципи (читає poteto-mode)' };
const STATUS = { menu: 'меню', hidden: 'схований', principle: 'принцип', project: 'у проєкті', user: 'мій', plugin: 'плагін', 'built-in': 'вбудований' };
const GROUP = { pstack: 'pstack', sdd: 'SDD (spec-kit)', ponytail: 'ponytail', personal: 'Особисті', external: 'Cloudflare', builtin: 'Вбудовані Claude Code', plugin: 'Плагіни' };
const groupOf = s => s.pack === 'pstack' ? 'pstack' : s.pack === 'spec-kit' ? 'sdd' : s.pack === 'ponytail' ? 'ponytail'
  : ['db-skills', 'user'].includes(s.pack) ? 'personal' : s.pack === 'cloudflare' ? 'external' : ['built-in', 'anthropic'].includes(s.pack) ? 'builtin' : 'plugin';
const fwd = p => p && p.replace(/\\/g, '/');
const how = s => (s.status === 'hidden' || s.status === 'principle') ? `прочитати ${fwd(s.path)}` : (s.invoke || `/${s.name}`);

const norm = t => (t || '').toLowerCase().replace(/[ʼ’'`]/g, '').replace(/[^\p{L}\p{N}+#]+/gu, ' ');
const toks = t => norm(t).split(' ').filter(Boolean);
const stem = w => (w.length > 6 ? w.slice(0, w.length - 3) : w.length > 4 ? w.slice(0, w.length - 2) : w);
const STOP = new Set(['і', 'й', 'та', 'в', 'у', 'на', 'з', 'до', 'по', 'як', 'що', 'це', 'для', 'мені', 'треба', 'хочу', 'можна', 'чи', 'зробити', 'зроби', 'робити', 'маю', 'мати', 'потрібно', 'щось', 'якось', 'мій', 'моє', 'свій', 'the', 'a', 'to', 'of', 'and', 'for']);

function score(s, q) {
  const fields = [
    [toks(s.name.replace(/-/g, ' ')), 3],
    [toks((s.when || []).join(' ')), 3],
    [toks(s.ua), 2],
    [toks(s.alt), 0.5],
    [toks(s.desc), 1],
  ];
  let total = 0, hit = 0;
  for (const w of q) {
    const st = stem(w);
    let best = 0;
    for (const [ts, wt] of fields) if (ts.some(t => t.startsWith(st) || (t.length >= 4 && st.startsWith(t)))) best = Math.max(best, wt);
    if (best) { total += best; hit++; }
  }
  if (!hit) return 0;
  const weight = s.status === 'principle' ? 0.6 : s.status === 'hidden' ? 0.85 : 1;
  return (total + 2 * hit / q.length) * weight;
}

function card(s, i) {
  const head = `${i ? `${i}. ` : ''}${s.name}  [${s.pack} · ${STATUS[s.status] || s.status}]  ${how(s)}`;
  const lines = [head, `   ${s.ua || s.desc?.slice(0, 160) || ''}`];
  if (s.when?.length) lines.push(`   коли: ${s.when.slice(0, 4).join('; ')}`);
  if (s.guide?.length && !i) {} else if (s.guide?.length) lines.push(`   детально: skills show ${s.name}`);
  if (s.alt) lines.push(`   поруч: ${s.alt}`);
  return lines.join('\n');
}

if (words[0] === 'show' && words[1]) {
  const s = skills.find(x => x.name === words[1]) || skills.find(x => x.name.endsWith(words[1]));
  if (!s) { console.error(`немає скіла «${words[1]}»`); process.exit(1); }
  if (json) { console.log(JSON.stringify(s, null, 1)); process.exit(0); }
  console.log(card(s));
  if (s.when?.length > 4) console.log(`   ще коли: ${s.when.slice(4).join('; ')}`);
  console.log(`   етап: ${STAGE[s.stage] || '—'}`);
  if (s.desc) console.log(`   апстрім: ${s.desc}`);
  if (s.path) console.log(`   файл: ${fwd(s.path)}`);
  if (s.guide?.length) console.log('\n' + s.guide.map(l => `   ${l}`).join('\n'));
  process.exit(0);
}

if (!words.length) {
  const shown = skills.filter(s => all || !['hidden', 'principle'].includes(s.status));
  const order = Object.keys(STAGE);
  for (const [key, title] of Object.entries(GROUP)) {
    const group = shown.filter(s => groupOf(s) === key)
      .sort((a, b) => order.indexOf(a.stage || 'any') - order.indexOf(b.stage || 'any') || a.name.localeCompare(b.name));
    if (!group.length) continue;
    console.log(`
${title} (${group.length})`);
    for (const s of group) console.log(`  ${s.name.padEnd(34)} ${how(s).padEnd(30)} ${(s.ua || s.desc || '').slice(0, 90)}`);
  }
  const rest = skills.length - shown.length;
  console.log(`
${shown.length} скілів${rest ? `; ще ${rest} схованих і принципів — skills --all` : ''}. Каталог від ${built}. Пошук: skills <задача>`);
  process.exit(0);
}

const q = words.flatMap(toks).filter(w => !STOP.has(w));
const ranked = skills.map(s => [score(s, q), s]).filter(([sc]) => sc > 0).sort((a, b) => b[0] - a[0]);
const top = ranked.filter(([sc]) => sc >= ranked[0]?.[0] * 0.5).slice(0, 5).map(([, s]) => s);
if (json) {
  console.log(JSON.stringify(top.map(s => ({ name: s.name, pack: s.pack, status: s.status, call: how(s), what: s.ua || s.desc, when: s.when, alt: s.alt })), null, 1));
} else if (!top.length) {
  console.log('Нічого не знайшов. Спробуй інші слова або skills (увесь список).');
} else {
  console.log(top.map((s, i) => card(s, i + 1)).join('\n\n'));
}
