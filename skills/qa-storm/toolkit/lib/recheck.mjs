// Rerun repros: node lib/recheck.mjs B-010 B-019 …
// still = 1 then control 0; fixed = 0 twice; flaky = 1/0 mixed; blocked = could not tell (2) or control failed.
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const QA = fileURLToPath(new URL('..', import.meta.url));
const env = process.env;
const run = (id, ...args) => {
  const r = spawnSync(process.execPath, [`${QA}repro/${id}.mjs`, ...args], { env, encoding: 'utf8', timeout: 300000 });
  return { code: r.status ?? 2, tail: String(r.stdout || '').trim().split('\n').slice(-4).join(' ⏎ ').slice(0, 400) };
};
for (const id of process.argv.slice(2)) {
  const a = run(id);
  let state, extra = '';
  if (a.code === 1) { const c = run(id, '--control'); state = c.code === 0 ? 'still' : 'blocked'; extra = c.code === 0 ? '' : ` control=${c.code}`; }
  else if (a.code === 0) { const b = run(id); state = b.code === 0 ? 'fixed' : b.code === 1 ? 'flaky' : 'blocked'; }
  else state = 'blocked';
  console.log(`${id} ${state}${extra} | ${a.tail}`);
}
