#!/usr/bin/env bash
# Usage: flake-update-pr.sh INPUT TITLE BODY_FILE
#
# Run at the repository root (a checkout of main's head) with lib.sh's environment (FORGEJO_TOKEN:
# bot-cecil's), after flake-update-input.sh has left the updated flake.lock in the work tree. Puts
# that lock on `flake-update/INPUT` as one commit on top of main's head and opens the pull request,
# or rewrites the open one's title and body (which also clears the rebase box).
#
# The branch is pushed with git over HTTPS, the token in a header only (never in the URL: it would
# reach the logs the masking misses), as bot-cecil. A push by the job's own token would start no
# workflow; bot-cecil's does, so the pull request gets its checks. A stale branch is replaced, not
# rebased.
set -euo pipefail
# shellcheck disable=SC1091 # lib.sh, beside this script
. "$(dirname "$0")/lib.sh"

input="$1"
title="$2"
body_file="$3"
branch="flake-update/$input"

base="$(git rev-parse HEAD)"
git -c user.name=bot-cecil -c user.email=bot-cecil@noreply.git.coredev.uk commit --quiet -m "$title" flake.lock
git -c "http.extraHeader=Authorization: Bearer $FORGEJO_TOKEN" \
	push --quiet --force origin "HEAD:refs/heads/$branch"
# The work tree goes back to main's head for the next input.
git reset --quiet --hard "$base"

number="$(api_pages '/pulls?state=open' | jq -r --arg b "$branch" 'first(.[] | select(.head.ref == $b) | .number) // empty')"
if [ -n "$number" ]; then
	api PATCH "/pulls/$number" \
		--data "$(jq -n --arg title "$title" --rawfile body "$body_file" '{title: $title, body: $body}')" >/dev/null
	echo "Updated #$number: $title"
else
	number="$(api POST /pulls \
		--data "$(jq -n --arg title "$title" --arg head "$branch" --rawfile body "$body_file" \
			'{title: $title, head: $head, base: "main", body: $body}')" | jq -r .number)"
	echo "Opened #$number: $title"
fi
