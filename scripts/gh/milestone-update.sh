#!/usr/bin/env bash
# Zavře nebo znovu otevře milestone, případně přepíše jeho popis. Výstup je
# key=value na stdout.
#
# Použití:
#   bash scripts/gh/milestone-update.sh -R owner/repo <number> \
#     [--state closed|open] [--description-file F|-]
#
# Popis jde souborem nebo stdin: run-milestone k existujícímu textu připisuje
# řádek `Základ: <větev>` a popis se přepisuje celý.
#
# <number> je číslo milestonu z milestone-list.sh nebo milestone-create.sh,
# ne jeho název. Zavření milestonu neuzavírá jeho issues; skript nic
# takového nedělá a ani se na to neptá.
#
# Výstup: number=, state=, url=, open_issues=, closed_issues=. Počty jsou jen za
# issues, přes GraphQL jako v milestone-list.sh: REST je počítá i s pull requesty
# a po zavření milestonu v běhu vectro-blast M1 hlásil closed_issues=17 místo 8
# (nález F9).
#
# Návratové kódy: 0 = upraveno, 2 = chybný argument, 7 = gh chybí nebo není
# přihlášené. Nenulový kód od gh propadá ven beze změny.

set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

repo=""
number=""
state=""
desc_file=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -R|--repo) require_value "$1" "${2:-}"; repo="$2"; shift 2 ;;
    --state) require_value "$1" "${2:-}"; state="$2"; shift 2 ;;
    --description-file) require_value "$1" "${2:-}"; desc_file="$2"; shift 2 ;;
    -*) die_usage "unknown_option" "neznámý přepínač $1" ;;
    *)
      if [ -z "$number" ]; then number="$1"; shift
      else die_usage "unexpected_argument" "přebývá argument '$1'"; fi
      ;;
  esac
done

require_repo "$repo"
require_number "$number"
if [ -z "$state" ] && [ -z "$desc_file" ]; then
  die_usage "nothing_to_update" "zadej --state nebo --description-file"
fi
args=()
if [ -n "$state" ]; then
  case "$state" in
    closed|open) args+=(-f "state=$state") ;;
    *) die_usage "invalid_state" "--state je closed nebo open; dostal '$state'" ;;
  esac
fi
if [ -n "$desc_file" ]; then
  require_body_file "$desc_file"
  args+=(-F "description=@$BODY_FILE")
fi
gh_require

gh api --method PATCH "repos/$repo/milestones/$number" "${args[@]}" \
  --jq '"number=\(.number)\nstate=\(.state)\nurl=\(.html_url)"'

query='query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    milestone(number: $number) {
      openIssues: issues(states: [OPEN]) { totalCount }
      closedIssues: issues(states: [CLOSED]) { totalCount }
    }
  }
}'
gh api graphql -f owner="${repo%%/*}" -f name="${repo#*/}" -F number="$number" \
  -f query="$query" \
  --jq '.data.repository.milestone | "open_issues=\(.openIssues.totalCount)\nclosed_issues=\(.closedIssues.totalCount)"'
