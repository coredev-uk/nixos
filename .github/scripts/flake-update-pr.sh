#!/usr/bin/env bash
# Usage: flake-update-pr.sh INPUT TITLE BODY_FILE
#
# Run at the repository root with GH_TOKEN (bot-cecil's) and GITHUB_REPOSITORY, after
# flake-update-input.sh has left the updated flake.lock in the work tree. Puts that lock on
# `flake-update/INPUT` as one commit on top of main's head and opens the pull request, or rewrites
# the open one's title and body (which also clears the rebase box).
#
# The commit goes through GitHub's API, so it is Verified as the bot, and a push by the bot's
# token triggers the checks, which GITHUB_TOKEN's would not.
set -euo pipefail

input="$1"
title="$2"
body_file="$3"
branch="flake-update/$input"
repo="$GITHUB_REPOSITORY"

base="$(gh api "repos/$repo/git/ref/heads/main" --jq .object.sha)"

# Start the branch again from main's head; a stale one is replaced, not rebased.
if gh api "repos/$repo/git/ref/heads/$branch" >/dev/null 2>&1; then
	gh api -X PATCH "repos/$repo/git/refs/heads/$branch" -f sha="$base" -F force=true >/dev/null
else
	gh api -X POST "repos/$repo/git/refs" -f ref="refs/heads/$branch" -f sha="$base" >/dev/null
fi

# shellcheck disable=SC2016 # a GraphQL document, not shell
jq -n \
	--arg repo "$repo" --arg branch "$branch" --arg base "$base" --arg title "$title" \
	--arg lock "$(base64 -w0 flake.lock)" \
	'{query: "mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }",
	  variables: {input: {branch: {repositoryNameWithOwner: $repo, branchName: $branch}, expectedHeadOid: $base,
	    message: {headline: $title}, fileChanges: {additions: [{path: "flake.lock", contents: $lock}]}}}}' |
	gh api graphql --input - >/dev/null

if [ -n "$(gh pr list --repo "$repo" --head "$branch" --state open --json number --jq '.[0].number // empty')" ]; then
	gh pr edit "$branch" --repo "$repo" --title "$title" --body-file "$body_file"
else
	gh pr create --repo "$repo" --base main --head "$branch" --title "$title" --body-file "$body_file"
fi
