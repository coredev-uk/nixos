#!/usr/bin/env bash
# Usage: sticky-comment.sh PR MARKER FILE
#
# Posts FILE as a comment on pull request PR, or edits the one this workflow posted before (found
# by the hidden marker `<!-- MARKER -->`, written by bot-cecil). An empty FILE posts nothing, and
# turns an earlier comment into "Nothing to report any more." Needs lib.sh's environment with a
# token that has write:issue. The body is cut at 60000 characters.
set -euo pipefail
# shellcheck disable=SC1091 # lib.sh, beside this script
. "$(dirname "$0")/lib.sh"

pr="$1"
marker="$2"
if [ -s "$3" ]; then
	body="$(head -c 60000 "$3")

<!-- $marker -->"
else
	body="Nothing to report any more.

<!-- $marker -->"
fi

id="$(api_pages "/issues/$pr/comments?" |
	jq -r --arg m "<!-- $marker -->" 'first(.[] | select(.user.login == "bot-cecil" and (.body | contains($m))) | .id) // empty')"

if [ -n "$id" ]; then
	api PATCH "/issues/comments/$id" --data "$(jq -n --arg body "$body" '{body: $body}')" >/dev/null
elif [ -s "$3" ]; then
	api POST "/issues/$pr/comments" --data "$(jq -n --arg body "$body" '{body: $body}')" >/dev/null
fi
