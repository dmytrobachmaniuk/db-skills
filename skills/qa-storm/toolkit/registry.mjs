// Registry of a qa-storm run (bugs/B-NNN.json + repro/B-NNN.mjs). Numbers continue after every bug the
// previous runs found, so a new B-NNN never collides with a ticket name «(B-NNN): …» already in the tracker.
//   node registry.mjs next                         next free number
//   node registry.mjs known <words…>               previous runs' bugs whose title has all the words (dedup check)
//   node registry.mjs add candidates/D/C-D-03      copy C-D-03.json to bugs/B-NNN.json and wrap C-D-03.mjs as repro/B-NNN.mjs
//   node registry.mjs check                        every record has the required fields and its repro file
//   node registry.mjs md                           BUGS.md from bugs/*.json
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const QA = dirname(fileURLToPath(import.meta.url));
const KNOWN = JSON.parse(readFileSync(join(QA, 'known-bugs.json'), 'utf8')).bugs;
const REQUIRED = ['title', 'severity', 'area', 'roles', 'env', 'kind', 'steps', 'actual', 'expected', 'basis', 'repro', 'runs', 'control', 'ui'];
const num = id => Number(id.match(/^B-(\d+)/)?.[1] ?? 0);
const own = () => (existsSync(join(QA, 'bugs')) ? readdirSync(join(QA, 'bugs')).filter(f => /^B-\d+\.json$/.test(f)).sort() : []);
const read = f => JSON.parse(readFileSync(join(QA, 'bugs', f), 'utf8'));
const next = () => `B-${String(Math.max(0, ...KNOWN.map(b => num(b.id)), ...own().map(num)) + 1).padStart(3, '0')}`;

const [cmd, ...args] = process.argv.slice(2);
if (cmd === 'next') console.log(next());
else if (cmd === 'known') {
  const words = args.map(w => w.toLowerCase());
  for (const b of KNOWN.filter(b => words.every(w => `${b.title} ${b.area}`.toLowerCase().includes(w))))
    console.log(`${b.id} [${b.status}${b.ticket ? ' ' + b.ticket : ''}] ${b.area}: ${b.title}`);
} else if (cmd === 'add') {
  const base = join(QA, args[0].replace(/\.(json|mjs)$/, ''));
  const rec = JSON.parse(readFileSync(base + '.json', 'utf8'));
  if (!existsSync(base + '.mjs')) throw new Error(`no script ${base}.mjs`);
  const id = next();
  mkdirSync(join(QA, 'bugs'), { recursive: true }); mkdirSync(join(QA, 'repro'), { recursive: true });
  rec.repro = `node scripts/local/qa-storm/repro/${id}.mjs`;
  rec.candidate = relative(QA, base).replaceAll('\\', '/');
  writeFileSync(join(QA, 'bugs', id + '.json'), JSON.stringify(rec, null, 2) + '\n');
  writeFileSync(join(QA, 'repro', id + '.mjs'), `// ${id}: ${rec.title}\n// Wrapper: the seat's script stays next to its helpers. Exit codes: 1 bug present, 0 absent, 2 could not tell.\n`
    + `import { spawnSync } from 'node:child_process';\nimport { fileURLToPath } from 'node:url';\n`
    + `const script = fileURLToPath(new URL('../${rec.candidate}.mjs', import.meta.url));\n`
    + `const r = spawnSync(process.execPath, [script, ...process.argv.slice(2)], { stdio: 'inherit' });\nprocess.exit(r.status ?? 2);\n`);
  console.log(`${id} ← ${rec.candidate}`);
} else if (cmd === 'check') {
  let bad = 0;
  for (const f of own()) {
    const r = read(f), id = f.slice(0, -5);
    const miss = REQUIRED.filter(k => r[k] === undefined || r[k] === '');
    if (!existsSync(join(QA, 'repro', id + '.mjs'))) miss.push('repro file');
    if (r.runs !== '2/2') miss.push('runs≠2/2');
    if (miss.length) { bad++; console.log(`${id}: ${miss.join(', ')}`); }
  }
  console.log(bad ? `${bad} record(s) incomplete` : `${own().length} record(s) ok`); process.exit(bad ? 1 : 0);
} else if (cmd === 'md') {
  const sev = { blocker: 0, high: 1, medium: 2, low: 3 };
  const recs = own().map(f => ({ id: f.slice(0, -5), ...read(f) })).sort((a, b) => (sev[a.severity] ?? 9) - (sev[b.severity] ?? 9) || num(a.id) - num(b.id));
  let md = `# Баги прогону\n\nФайл збирає \`registry.mjs md\` з \`bugs/*.json\`. Записів: ${recs.length}.\n`;
  for (const r of recs) md += `\n## ${r.id} · ${r.severity} · ${r.area}\n\n${r.title}\n\nРоль: ${r.roles} · Середовище: ${r.env} · Через інтерфейс: ${r.ui ? 'так' : 'ні'}\n\nКроки:\n\n${[].concat(r.steps).map(s => `* ${s}`).join('\n')}\n\nФР: ${r.actual}\n\nОР: ${r.expected}\n\nДжерело: ${r.basis}\n\nВідтворення (${r.runs}): \`${r.repro}\` · Контроль: ${r.control}\n`;
  writeFileSync(join(QA, 'BUGS.md'), md); console.log(`BUGS.md: ${recs.length}`);
} else { console.error('usage: node registry.mjs next|known <words>|add <candidate>|check|md'); process.exit(2); }
