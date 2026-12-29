// LOCAL ONLY. Запобіжник пам'яті для сидінь qa-storm. ПК має 16 ГБ; 12.11.2026 сесії тричі падали всі разом, коли
// Windows вичерпувала ліміт виділеної пам'яті (commit: оперативна + файл підкачки, 31,9 ГБ), хоча вільна оперативна була.
// Тому запобіжник дивиться на обидва числа: вільну оперативну пам'ять і запас до ліміту виділеної.
//   node scripts/local/qa-storm/mem.mjs                 скільки вільно зараз
//   node scripts/local/qa-storm/mem.mjs --wait 2.5      чекати, поки вільно стане не менше 2.5 ГБ і запас до ліміту не менше 3 ГБ
//                                                       (до 10 хв); код 3, якщо не дочекався
// У скрипті:  import { roomFor } from '<шлях>/mem.mjs';  await roomFor(2.5);  // перед chromium.launch()
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import { pathToFileURL } from 'node:url';

export const COMMIT_RESERVE_GB = 3;
export const freeGb = () => os.freemem() / 2 ** 30;

// Запас до ліміту виділеної пам'яті, ГБ. null, якщо лічильник недоступний (не Windows або замір не вдався):
// тоді запобіжник спирається лише на вільну оперативну пам'ять.
export function commitFreeGb() {
  if (process.platform !== 'win32') return null;
  try {
    const out = execFileSync('powershell', ['-NoProfile', '-NonInteractive', '-Command',
      "(Get-Counter '\\Memory\\Committed Bytes','\\Memory\\Commit Limit').CounterSamples | ForEach-Object { [long]$_.CookedValue }"],
      { encoding: 'utf8', timeout: 20000, windowsHide: true });
    const [used, limit] = out.trim().split(/\s+/).map(Number);
    return Number.isFinite(used) && Number.isFinite(limit) ? (limit - used) / 2 ** 30 : null;
  } catch { return null; }
}

// STORM_ROOM_GB=1.5 lowers the free-RAM bar for ONE browser at a time (the moderator hands the slot out), never
// below 1.2 GB. A lowered bar asks for twice the commit reserve: commit exhaustion is what killed the sessions.
export async function roomFor(gb = 2.5, timeoutSec = 600) {
  const cap = Number(process.env.STORM_ROOM_GB);
  const lowered = Number.isFinite(cap) && cap > 0 && cap < gb;
  if (lowered) gb = Math.max(1.2, cap);
  const reserve = lowered ? COMMIT_RESERVE_GB * 2 : COMMIT_RESERVE_GB;
  const until = Date.now() + timeoutSec * 1000;
  for (;;) {
    const free = freeGb();
    const commit = commitFreeGb();
    if (free >= gb && (commit === null || commit >= reserve)) return free;
    if (Date.now() > until) {
      throw new Error(`пам'яті замало: вільно ${free.toFixed(1)} ГБ (потрібно ${gb}), запас до ліміту виділеної ${commit === null ? '?' : commit.toFixed(1)} ГБ (потрібно ${reserve}); не дочекався за ${timeoutSec} с`);
    }
    await new Promise(r => setTimeout(r, 10000));
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const i = process.argv.indexOf('--wait');
  const c = commitFreeGb();
  if (i < 0) console.log(`вільно ${freeGb().toFixed(1)} ГБ з ${(os.totalmem() / 2 ** 30).toFixed(1)}; запас до ліміту виділеної пам'яті ${c === null ? 'невідомий' : c.toFixed(1) + ' ГБ'}`);
  else roomFor(Number(process.argv[i + 1]) || 2.5).then(g => console.log(`вільно ${g.toFixed(1)} ГБ`), e => { console.error(e.message); process.exit(3); });
}
