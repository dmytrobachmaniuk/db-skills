#!/usr/bin/env bash
# Карта стосу PR: що в що вкладено і що розійшлося.
#   bash stack.sh <база> <гілка> [<гілка> …]      (гілки без origin/, порядок будь-який)
# Розійшлося = у гілці A є коміти, яких немає в B, хоча B цілить в A (автор дофіксив
# низ і не перебазував верх). Однакові за змістом коміти (cherry-pick, rebase) не рахуються.
set -euo pipefail
[ $# -ge 2 ] || { echo "usage: stack.sh <base> <branch>..." >&2; exit 2; }
base=${1#origin/}; shift

# STACK_NO_FETCH=1 — без мережі, за наявними origin/* (офлайн або перевірка самого скрипта)
branches=()
for b in "$@"; do
  b=${b#origin/}
  if [ "${STACK_NO_FETCH:-}" != 1 ] && ! git ls-remote --exit-code -q origin "refs/heads/$b" >/dev/null; then
    echo "  ! $b: на ремоуті немає — змержено або видалено (git log --oneline --grep '$b' origin/$base)"
    continue
  fi
  branches+=("$b")
done
[ ${#branches[@]} -gt 0 ] || { echo "Жодної гілки на ремоуті — перевіряти нічого."; exit 0; }
[ "${STACK_NO_FETCH:-}" = 1 ] || git fetch -q origin "$base" "${branches[@]}"

echo "== понад origin/$base"
declare -A ahead
for b in "${branches[@]}"; do
  ahead[$b]=$(git rev-list --count --no-merges "origin/$base..origin/$b")
  behind=$(git rev-list --count "origin/$b..origin/$base")
  printf '  %-45s +%-4s відстає від %s на %s  (%s)\n' "$b" "${ahead[$b]}" "$base" "$behind" "$(git rev-parse --short "origin/$b")"
done

# Верхівка — гілка, що містить найбільше інших; нічия — більше комітів понад базу.
# (Лише за комітами не можна: коли стос уже в базі, в усіх там 0.)
echo "== вкладеність"
declare -A holds
for b in "${branches[@]}"; do holds[$b]=0; done
for a in "${branches[@]}"; do
  for b in "${branches[@]}"; do
    [ "$a" = "$b" ] && continue
    if git merge-base --is-ancestor "origin/$a" "origin/$b"; then
      echo "  $a ⊂ $b"
      holds[$b]=$(( ${holds[$b]} + 1 ))
    fi
  done
done
top=""
for b in "${branches[@]}"; do
  if [ -z "$top" ] || [ "${holds[$b]}" -gt "${holds[$top]}" ] ||
     { [ "${holds[$b]}" -eq "${holds[$top]}" ] && [ "${ahead[$b]}" -gt "${ahead[$top]}" ]; }; then
    top=$b
  fi
done

echo "== розійшлося відносно верхівки ($top)"
clean=1
for a in "${branches[@]}"; do
  [ "$a" = "$top" ] && continue
  git merge-base --is-ancestor "origin/$a" "origin/$top" && continue
  # коміти a, яких немає в top ні буквально, ні за змістом
  extra=$(git log --no-merges --cherry-pick --right-only --format='    %h %s' "origin/$top...origin/$a")
  if [ -n "$extra" ]; then
    clean=0
    echo "  у $a є, у $top немає — долити:"
    echo "$extra"
  else
    echo "  $a: лише копії комітів, що вже є в $top (за змістом)"
  fi
done
[ "$clean" = 1 ] && echo "  стос чистий: $top містить усе"
echo "== верхівка: $top"
