#!/usr/bin/env bash
# Usage: flake-update-plan.sh
#
# Run at the repository root, with Nix and jq, lib.sh's environment (FORGEJO_TOKEN: bot-cecil's) and GITHUB_OUTPUT.
# Works out which flake inputs have an update and writes the matrix `["input", ...]` of those to
# refresh this run to $GITHUB_OUTPUT. Never commits anything.
#
# - An input with no update any more (merged, or moved back) has its open `flake-update/<input>`
#   pull request closed and its branch deleted.
# - At most MAX_OPEN (8) update pull requests are open at once, so the single nixos lane is not
#   queued for hours. Inputs that already have one come first, then nixpkgs and unstable, then the
#   rest by how long their locked commit has stood, oldest first, so every input gets a slot in
#   turn (by name, the late ones never did); the others wait for a slot on a later night.
set -euo pipefail
# shellcheck disable=SC1091 # lib.sh, beside this script
. "$(dirname "$0")/lib.sh"

max_open="${MAX_OPEN:-8}"
prefix="flake-update/"

old="$(mktemp)"
cp flake.lock "$old"
nix flake update

# Root inputs whose locked content moved. Node names are renumbered between locks (nixpkgs_3), so
# each side is read through its own root; an input that only follows another is a list: skipped.
changed="$(jq -c --slurpfile old "$old" '
  .nodes as $n | $old[0] as $o
  | [.nodes.root.inputs | to_entries[] | select(.value | type == "string")
    | . as $e | ($o.nodes.root.inputs[$e.key] // null) as $was
    | select($was == null or ($was | type) != "string"
        or $o.nodes[$was].locked.narHash != $n[$e.value].locked.narHash)
    | .key]' flake.lock)"
git checkout -- flake.lock
echo "Inputs with updates: $(jq -r 'join(" ") | if . == "" then "none" else . end' <<<"$changed")"

open="$(api_pages '/pulls?state=open' |
	jq -c --arg p "$prefix" '[.[] | select(.head.ref | startswith($p)) | {number, input: (.head.ref | ltrimstr($p))}]')"

# Updates that are gone: close them and delete their branches.
while read -r number input; do
	echo "Closing #$number: $input has no update any more"
	api POST "/issues/$number/comments" --data "$(jq -n --arg i "$input" \
		'{body: "Nothing to update in `\($i)` any more: the lock already has its newest commit."}')" >/dev/null
	api PATCH "/pulls/$number" --data '{"state":"closed"}' >/dev/null
	api DELETE "/branches/$prefix$input" >/dev/null || echo "branch $prefix$input was already gone"
done < <(jq -r --argjson changed "$changed" '.[] | select(.input as $i | $changed | index($i) | not) | "\(.number) \(.input)"' <<<"$open")

matrix="$(jq -c --argjson changed "$changed" --argjson max "$max_open" --slurpfile old "$old" '
  $old[0].nodes as $o
  | [.[] | .input | select(. as $i | $changed | index($i))] as $have
  | ($changed - $have
    | sort_by(if . == "nixpkgs" or . == "unstable" then 0 else 1 end,
        ($o.root.inputs[.] as $was | if ($was | type) == "string" then $o[$was].locked.lastModified // 0 else 0 end))
    ) as $new
  | $have + $new[: ([$max - ($have | length), 0] | max)]' <<<"$open")"
echo "Refreshing: $(jq -r 'join(" ") | if . == "" then "none" else . end' <<<"$matrix")"
echo "matrix=$matrix" >>"$GITHUB_OUTPUT"
