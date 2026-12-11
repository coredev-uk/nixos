#!/usr/bin/env bash
# Usage: flake-update-plan.sh
#
# Run at the repository root, with Nix and jq, lib.sh's environment (FORGEJO_TOKEN: bot-cecil's) and GITHUB_OUTPUT.
# Works out which root flake inputs have an update and writes them as `inputs=["input", ...]` to
# $GITHUB_OUTPUT. Never commits anything.
#
# - FLAKE_UPDATE_SKIP (the repository variable of that name; space-separated input names) leaves
#   inputs out: the way to hold back one that breaks the build while the rest still move.
# - The update is one pull request, `flake-update/all`. Per-input pull requests (`flake-update/<input>`,
#   how this used to work) are closed and their branches deleted: each queued a full Hosts build on
#   the single nixos lane, eight of them held main's own build for hours.
# - With nothing to update, the open `flake-update/all` is closed too.
set -euo pipefail
# shellcheck disable=SC1091 # lib.sh, beside this script
. "$(dirname "$0")/lib.sh"

prefix="flake-update/"
branch="${prefix}all"

old="$(mktemp)"
cp flake.lock "$old"
nix flake update

# Root inputs whose locked content moved. Node names are renumbered between locks (nixpkgs_3), so
# each side is read through its own root; an input that only follows another is a list: skipped.
changed="$(jq -c --slurpfile old "$old" --arg skip "${FLAKE_UPDATE_SKIP:-}" '
  .nodes as $n | $old[0] as $o | ($skip | split(" ") | map(select(. != ""))) as $skipped
  | [.nodes.root.inputs | to_entries[] | select(.value | type == "string")
    | . as $e | ($o.nodes.root.inputs[$e.key] // null) as $was
    | select($was == null or ($was | type) != "string"
        or $o.nodes[$was].locked.narHash != $n[$e.value].locked.narHash)
    | .key | select(. as $k | $skipped | index($k) | not)]' flake.lock)"
git checkout -- flake.lock
echo "Inputs with updates: $(jq -r 'join(" ") | if . == "" then "none" else . end' <<<"$changed")"
[ -z "${FLAKE_UPDATE_SKIP:-}" ] || echo "Held back (FLAKE_UPDATE_SKIP): $FLAKE_UPDATE_SKIP"

close() {
	local number="$1" ref="$2" why="$3"
	echo "Closing #$number ($ref): $why"
	api POST "/issues/$number/comments" --data "$(jq -n --arg b "$why" '{body: $b}')" >/dev/null
	api PATCH "/pulls/$number" --data '{"state":"closed"}' >/dev/null
	api DELETE "/branches/$ref" >/dev/null || echo "branch $ref was already gone"
}

while read -r number ref; do
	if [ "$ref" != "$branch" ]; then
		close "$number" "$ref" "Flake inputs are now updated together in one pull request (\`$branch\`), so the hosts build once a night instead of once per input."
	elif [ "$changed" = "[]" ]; then
		close "$number" "$ref" "Nothing to update any more: the lock already has every input's newest commit."
	fi
done < <(api_pages '/pulls?state=open' |
	jq -r --arg p "$prefix" '.[] | select(.head.ref | startswith($p)) | "\(.number) \(.head.ref)"')

echo "inputs=$changed" >>"$GITHUB_OUTPUT"
