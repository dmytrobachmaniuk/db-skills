# Доповнення до брифу interrogate

Додається в кінець брифу кожного суперника після тексту interrogate. У фігурних дужках — що підставити з профілю й рев'ю. Бриф — англійською, як і в interrogate; звіт суперник пише англійською.

---

## Where you are

Your worktree must be at commit `{HEAD інтеграційної гілки}` (check with `git log -1 --oneline`; if not, `git checkout {sha}`). It is {N} pull requests merged into one branch, in this order: {PR: гілка → база, одним рядком кожен, з однофразовим описом}. Scope: `git diff origin/{база}...HEAD`; ignore {згенеровані теки з профілю}.

## Where to look first

- The seams between the pull requests: merge commits {sha} and the fixup {sha}. A fix that a lower pull request made (a filter, a limit, a permission check) may not cover code of the same kind that a higher one adds.
- Who may see what: every route the change adds or touches, with the wrong role, the wrong tenant, a spoofed tenant header, a deleted parent object, the personal or system workspace.
- Invariants the change states in its own docs or comments (sums that must reconcile, limits it promises, what it never shows). A stated invariant that a run breaks is a finding.
- Time: period edges, the day boundary in the product's time zone, daylight saving, caches keyed by day.
- Cost: a request a single user can repeat without limit that runs heavy queries.
{Гарячі місця з профілю, якщо є}

## How to run things here

{Розділ «Як запускати» профілю дослівно}

Your own test database is `{ім'я БД цього суперника}`. Nobody else uses it; the shared test database must not be used. Build it from your worktree's migrations, run tests against it, drop it at the end:

{Розділ «Тестова БД» профілю з підставленим іменем}

A new failing test next to the existing integration tests is the best proof. Keep it uncommitted in your worktree and paste its full code into your report.

## Traps of this machine

{Розділ «Пастки» профілю}

Never print secrets: no `.env` values, no connection strings, no tokens. Filter them out of any log you show.
