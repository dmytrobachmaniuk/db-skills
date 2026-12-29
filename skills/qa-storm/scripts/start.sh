#!/usr/bin/env bash
# qa-storm: a fresh run from zero, in the repository the session runs in. bash / git-bash.
#   bash <skill>/scripts/start.sh        run dir + toolkit + known bugs + sandbox worktree, then the project's hooks/start.sh
# Run from anywhere inside the repository. Needs <repo>/.qa-storm/profile.env (made by `/qa-storm init`).
# Refuses when the run dir already exists: finish or clean the previous run first (cleanup.sh).
set -euo pipefail
R=$(git rev-parse --show-toplevel)
SK=$(cd "$(dirname "$0")/.." && pwd)
P=$R/.qa-storm
[ -f "$P/profile.env" ] || { echo "no $P/profile.env — run /qa-storm init first"; exit 1; }
BASE_BRANCH=main; RUN_DIR=.qa-storm/run; WORKTREE=.claude/worktrees/qa-storm
# shellcheck disable=SC1091
. "$P/profile.env"
Q=$R/$RUN_DIR
W=$R/$WORKTREE
[ -e "$Q" ] && { echo "run dir exists: $Q — previous run not cleaned (cleanup.sh)"; exit 1; }

mkdir -p "$Q"/{candidates,bugs,repro,states}
cp -r "$SK"/toolkit/. "$Q"/
[ -d "$P/toolkit" ] && cp -r "$P"/toolkit/. "$Q"/
if [ -f "$P/known-bugs.json" ]; then cp "$P/known-bugs.json" "$Q/"; else echo '{"bugs":[]}' > "$Q/known-bugs.json"; fi
echo "run dir: $Q ($(date +%F)), base $BASE_BRANCH" > "$Q/RUN.md"

git -C "$R" fetch -q origin "$BASE_BRANCH"
if [ -d "$W" ]; then git -C "$W" checkout -q --detach "origin/$BASE_BRANCH"; else git -C "$R" worktree add -q --detach "$W" "origin/$BASE_BRANCH"; fi

export R Q W SK P BASE_BRANCH
[ -f "$P/hooks/start.sh" ] && bash "$P/hooks/start.sh"
echo "ready: worktree $(git -C "$W" rev-parse --short HEAD) = origin/$BASE_BRANCH $(git -C "$R" rev-parse --short "origin/$BASE_BRANCH")"
