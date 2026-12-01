#!/usr/bin/env bash
# Přečte issue včetně komentářů. Vypisuje JSON tak, jak ho vrátí gh, aby si
# volající vytáhl, co potřebuje, bez dalšího kola.
#
# Použití: bash scripts/gh/issue-read.sh -R owner/repo <number> [--body | --jq V]
#
# S --body vypíše jen tělo issue jako prostý text, aby šlo rovnou přesměrovat
# do souboru (třeba pro criteria-tests.sh) bez parsování JSON.
#
# --jq <výraz> předá výraz do gh (gh má jq vestavěné), takže pole jde vytáhnout
# i tam, kde jq ani python nejsou — typicky Windows s Git Bash (běh vectro-blast
# M1, F10): `--jq '.[] | "(.number) (.state)"'`.
#
# Vrácená pole: number, title, body, state, labels, milestone, assignees,
# author, url, createdAt, updatedAt, comments,
# closedByPullRequestsReferences. To poslední GitHub plní jen u PR do výchozí
# větve; PR do integrační větve v něm chybí — ten najde gh/pr-for-issue.sh.
#
# Návratové kódy: 0 = v pořádku, 2 = chybný argument, 7 = gh chybí nebo není
# přihlášené. Nenulový kód od gh (typicky 1 u chybějícího issue nebo
# chybějícího oprávnění) propadá ven beze změny.

set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

FIELDS="number,title,body,state,labels,milestone,assignees,author,url,createdAt,updatedAt,comments,closedByPullRequestsReferences"

repo=""
number=""
body_only=false
jq_expr=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -R|--repo) require_value "$1" "${2:-}"; repo="$2"; shift 2 ;;
    --body) body_only=true; shift ;;
    --jq) require_value "$1" "${2:-}"; jq_expr="$2"; shift 2 ;;
    -*) die_usage "unknown_option" "neznámý přepínač $1" ;;
    *)
      if [ -z "$number" ]; then number="$1"; shift
      else die_usage "unexpected_argument" "přebývá argument '$1'"; fi
      ;;
  esac
done

require_repo "$repo"
require_number "$number"
gh_require

if [ "$body_only" = true ]; then
  gh issue view "$number" -R "$repo" --json body --jq .body
elif [ -n "$jq_expr" ]; then
  gh issue view "$number" -R "$repo" --json "$FIELDS" --jq "$jq_expr"
else
  gh issue view "$number" -R "$repo" --json "$FIELDS"
fi
