#!/usr/bin/env bash
# Usage: nix-github-token.sh
#
# With NIX_GITHUB_TOKEN set, lets Nix call GitHub's API with it for `github:` flake references
# (5000 requests an hour instead of 60 shared by the cluster's address; a lock with this many
# inputs and every job's nixpkgs lookup use them up). A user config file, so the lane's own
# nix.conf and NIX_CONFIG are left as they are. Without the token it does nothing.
set -euo pipefail

[ -n "${NIX_GITHUB_TOKEN:-}" ] || {
	echo "NIX_GITHUB_TOKEN is not set: Nix calls GitHub's API anonymously"
	exit 0
}
conf="${XDG_CONFIG_HOME:-$HOME/.config}/nix"
mkdir -p "$conf"
umask 077
echo "access-tokens = github.com=$NIX_GITHUB_TOKEN" >>"$conf/nix.conf"
