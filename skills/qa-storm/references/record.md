# Запис бага

Файл `bugs/B-NNN.json` (номер дає `registry.mjs next`), поруч `repro/B-NNN.mjs`. Повний опис полів: `цей розділ`.

```json
{
  "title": "Що не працює, одним реченням",
  "severity": "blocker | high | medium | low",
  "area": "модуль із surface.md",
  "roles": "ролі з plan.md",
  "env": "<стенд> | local | both",
  "kind": "flow | boundary | access | model | contract | state | race | time | network | realtime | recovery | consistency | locale | layout | integrity | chaos",
  "found": "2026-11-12",
  "url": "сторінка, де видно",
  "account": "акаунт сидіння",
  "path": "ID пункту surface.md",
  "steps": ["кроки так, як їх зробить людина"],
  "actual": "ФР",
  "expected": "ОР",
  "basis": "джерело очікуваного: файл, рядок матриці, текст UI",
  "repro": "node <qa>/repro/B-NNN.mjs",
  "output": "останні рядки виводу команди",
  "ui": true,
  "runs": "2/2",
  "control": "що зробив запуск з --control і що він вийшов з кодом 0",
  "build": "коміт origin/<base> або збірка стенду",
  "seed": 12345,
  "needsDecision": false,
  "note": "де ще проявляється той самий корінь"
}
```

Критичність:

| Рівень | Коли |
|---|---|
| blocker | Роль не проходить критичний шлях; втрата чи витік даних; обхід оплати або чужий доступ |
| high | Функція не працює, обхід є |
| medium | Працює з дефектом, користувач помітить |
| low | Косметика |

`registry.mjs check` має бути зеленим перед звітом користувачу.

