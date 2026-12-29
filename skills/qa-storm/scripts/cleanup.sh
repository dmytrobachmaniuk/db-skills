#!/usr/bin/env bash
# qa-storm: remove what a run left on this machine. bash / git-bash.
# Stop the preview servers the project's hooks registered BEFORE running this.
#   bash <skill>/scripts/cleanup.sh          project's hooks/cleanup.sh (sandbox: servers, DBs, launch.json) + worktree
#   bash <skill>/scripts/cleanup.sh --run    also delete the run dir (after the report is handed over)
# Shared environments (staging/dev) are NOT touched here: see SKILL.md «Прибирання».
set -uo pipefail
R=$(git rev-parse --show-toplevel)
SK=$(cd "$(dirname "$0")/.." && pwd)
P=$R/.qa-storm
BASE_BRANCH=main; RUN_DIR=.qa-storm/run; WORKTREE=.claude/worktrees/qa-storm
# shellcheck disable=SC1091
[ -f "$P/profile.env" ] && . "$P/profile.env"
Q=$R/$RUN_DIR
W=$R/$WORKTREE
export R Q W SK P BASE_BRANCH

[ -f "$P/hooks/cleanup.sh" ] && bash "$P/hooks/cleanup.sh"
if [ -d "$W" ]; then
  if command -v powershell >/dev/null 2>&1; then
    # node_modules paths are too long for git's own delete on Windows
    powershell -NoProfile -Command "Remove-Item -LiteralPath '\\\\?\\$(cygpath -w "$W")' -Recurse -Force"
  else
    rm -rf "$W"
  fi
  git -C "$R" worktree prune
fi
if [ "${1:-}" = --run ]; then rm -rf "$Q"; fi
echo "worktree: $([ -d "$W" ] && echo left || echo gone); run dir: $([ -d "$Q" ] && echo kept || echo gone)"
