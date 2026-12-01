#!/usr/bin/env bash
# Stagne zadané cesty a vytvoří commit se zprávou přečtenou ze stdin.
# Bez cest commitne to, co už staged je.
#
# Použití:
#   bash scripts/commit.sh <cesta>... <<'MSG'
#   feat(skills): add make-commit skill
#
#   Co-Authored-By: …
#   MSG
#
# Zpráva jde do gitu přes stdin, takže se nikde neexpanduje a do historie
# dorazí doslova. Skript záměrně neumí --amend, --no-verify ani force push:
# historie se jen rozrůstá, nikdy nepřepisuje.
#
# Cestu, která není ve worktree ani v indexu, skript přeskočí a vypíše
# skipped=<cesta>. Je to stará cesta po `git mv` nebo soubor smazaný přes
# `git rm`: změna je už staged a `git add` by na ní skončil chybou pathspec
# (běh vectro-blast M1, F6). `git add -A` to neřeší, selže stejně.
#
# Návratové kódy: 0 = commit vytvořen, 2 = prázdná zpráva nebo není repozitář,
# 3 = není co commitnout, 4 = stagování selhalo (commit nevznikl, nepushuj),
# 5 = commit selhal, typicky ho odmítl hook (commit nevznikl, nepushuj).

set -euo pipefail

root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
  echo "error=not_a_git_repository" >&2
  exit 2
}
cd "$root"

message="$(cat)"
if [ -z "${message//[[:space:]]/}" ]; then
  echo "error=empty_message" >&2
  exit 2
fi

paths=()
for p in "$@"; do
  if [ -e "$p" ] || git ls-files --error-unmatch -- "$p" >/dev/null 2>&1; then
    paths+=("$p")
  else
    echo "skipped=$p"
  fi
done

if [ "${#paths[@]}" -gt 0 ]; then
  git add -- "${paths[@]}" || {
    echo "error=add_failed" >&2
    echo "hint=commit nevznikl; nepushuj a oprav cesty" >&2
    exit 4
  }
fi

if git diff --cached --quiet; then
  echo "error=nothing_staged" >&2
  echo "hint=předej cesty ke stagování, nebo nejdřív něco stagni" >&2
  exit 3
fi

printf '%s\n' "$message" | git commit -F - || {
  echo "error=commit_failed" >&2
  echo "hint=commit nevznikl (často ho odmítl hook); nepushuj" >&2
  exit 5
}

git --no-pager log -1 --format='commit=%h%nsubject=%s'
