#!/usr/bin/env bash
# Usage: flake-update-input.sh INPUT...
#
# Run at the repository root, with Nix and jq, lib.sh's environment (FORGEJO_TOKEN: bot-cecil's),
# RUNNER_TEMP and GITHUB_OUTPUT. Updates the given root inputs of flake.lock in the work tree, one
# at a time so an input that fails to fetch is left out instead of failing the rest, and writes
# what the pull request is made of: `skip` (true: leave the pull request as it is), `title`,
# `body-path` and `failed` (the inputs that could not be updated, space-separated).
#
# The pull request is written the way Renovate writes one, because Clarence (home-ops
# policy-nixos.json) rules on it as it does on Renovate's: the update table (one row per input, a
# digest, the commits shortened; Clarence holds it to the inputs the lock moves), Renovate's
# `<!-- rebase-check -->` box (Clarence ticks it to ask for a rebase), and the `stop-updating`
# label Clarence sets while an input waits out its release age. `<!-- inputs: x y -->` is read by
# the panel's Nix view.
set -euo pipefail
# shellcheck disable=SC1091 # lib.sh, beside this script
. "$(dirname "$0")/lib.sh"

branch="flake-update/all"
pinned_label="stop-updating"

old="$(mktemp)"
cp flake.lock "$old"
moved=() failed=()
for input in "$@"; do
	before="$(mktemp)"
	cp flake.lock "$before"
	if ! nix flake update "$input"; then
		echo "::warning::$input could not be updated; left out"
		cp "$before" flake.lock
		failed+=("$input")
	elif ! cmp -s "$before" flake.lock; then
		moved+=("$input")
	fi
done
echo "failed=${failed[*]}" >>"$GITHUB_OUTPUT"
if [ "${#moved[@]}" -eq 0 ]; then
	echo "Nothing moved"
	echo "skip=true" >>"$GITHUB_OUTPUT"
	exit 0
fi

# The locked input of root input $k in a lock (its node name is not its input name).
# shellcheck disable=SC2016 # a jq program, not shell
locked='.nodes[.nodes.root.inputs[$k]].locked'
lockedin() { jq -c --arg k "$1" "$locked" "$2"; }
short() { jq -r '(.rev // .narHash) | .[0:12]' <<<"$1"; }
rev() { jq -r '.rev // .narHash' <<<"$1"; }
# "input=rev" for every root input of lock $1 that main's lock ($old) doesn't hold the same, sorted:
# what a lock moves, compared between this run and the open pull request.
moves() {
	jq -r --slurpfile o "$old" '
	  .nodes as $n | $o[0].nodes as $on | $o[0].nodes.root.inputs as $oi
	  | .nodes.root.inputs | to_entries[] | select(.value | type == "string")
	  | ($n[.value].locked) as $l | ($oi[.key] // null) as $w
	  | select($w == null or ($w | type) != "string" or $on[$w].locked.narHash != $l.narHash)
	  | "\(.key)=\($l.rev // $l.narHash)"' "$1" | sort
}

# Leave the open pull request alone while it still says what this run would (the same inputs at
# the same commits, no conflict), or while an input waits out its release age (stop-updating),
# and nobody asked for a rebase. Otherwise it is made again from main.
pr="$(api_pages '/pulls?state=open' | jq -c --arg b "$branch" 'first(.[] | select(.head.ref == $b)) // empty')"
if [ -n "$pr" ]; then
	# Forgejo's `mergeable` is false while a conflict check is still queued as well: ask again.
	conflicting="$(jq -r '.mergeable == false' <<<"$pr")"
	if [ "$conflicting" = true ]; then
		sleep 10
		conflicting="$(api GET "/pulls/$(jq -r .number <<<"$pr")" | jq -r '.mergeable == false')"
	fi
	ticked="$(jq -r '.body | test("- \\[x\\]\\s*<!-- rebase-check -->"; "i")' <<<"$pr")"
	pinned="$(jq -r --arg l "$pinned_label" '[.labels[].name] | index($l) != null' <<<"$pr")"
	at_pr="$(mktemp)"
	api GET "/contents/flake.lock?ref=$branch" | jq -r .content | base64 -d >"$at_pr"
	if [ "$conflicting" = false ] && [ "$ticked" = false ] &&
		{ [ "$pinned" = true ] || [ "$(moves "$at_pr")" = "$(moves flake.lock)" ]; }; then
		echo "#$(jq -r .number <<<"$pr") already holds this update (pinned: $pinned); leaving it"
		echo "skip=true" >>"$GITHUB_OUTPUT"
		exit 0
	fi
fi

body="$RUNNER_TEMP/body.md"
commits=()
{
	echo "This PR contains the following updates:"
	echo
	echo "| Package | Type | Update | Change |"
	echo "|---|---|---|---|"
	for input in "${moved[@]}"; do
		from="$(lockedin "$input" "$old")"
		to="$(lockedin "$input" flake.lock)"
		# "[name](https://github.com/owner/repo)" for a GitHub input, else the bare name.
		repo="$(jq -r 'if .type == "github" then "\(.owner)/\(.repo)" else empty end' <<<"$to")"
		package="$input"
		[ -z "$repo" ] || package="[$input](https://github.com/$repo)"
		echo "| $package | flake input | digest | \`$(short "$from")\` → \`$(short "$to")\` |"
		if [ -n "$repo" ] && [ "$(jq -r '.rev // empty' <<<"$from")" != "" ]; then
			commits+=("[$input](https://github.com/$repo/compare/$(rev "$from")...$(rev "$to"))")
		fi
	done
	echo
	if [ "${#commits[@]}" -gt 0 ]; then
		echo "Commits: ${commits[*]}"
		echo
	fi
	echo "Every input with a newer commit moves in this one pull request, so the hosts build once. Clarence merges it once its checks pass and every locked commit has aged (policy-nixos.json); the Hosts workflow comments with what changes in each host's closure. To hold back an input that breaks the build, add it to the repository variable \`FLAKE_UPDATE_SKIP\` and run the workflow again."
	if [ "${#failed[@]}" -gt 0 ]; then
		echo
		echo "Could not be updated this run: \`${failed[*]}\`."
	fi
	echo
	echo "---"
	echo
	echo " - [ ] <!-- rebase-check -->If you want to rebase/retry this PR, check this box"
	echo
	echo "<!-- inputs: ${moved[*]} -->"
} >"$body"

if [ "${#moved[@]}" -le 3 ]; then
	names="$(printf '%s\n' "${moved[@]}" | sed -e ':a' -e 'N' -e '$!ba' -e 's/\n\([^\n]*\)$/ and \1/' -e 's/\n/, /g')"
	title="chore(flake): update $names"
else
	title="chore(flake): update ${#moved[@]} flake inputs"
fi
{
	echo "skip=false"
	echo "title=$title"
	echo "body-path=$body"
} >>"$GITHUB_OUTPUT"
