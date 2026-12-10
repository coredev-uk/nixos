# shellcheck shell=bash
# Sourced by the other scripts here and by the workflows' run steps. A small client for this
# repository's Forgejo API.
#
# Needs FORGEJO_TOKEN: a token for the Authorization header. The workflows pass an OIDC JWT of an
# Authorized Integration owned by bot-cecil (see flake-update.yml), which is only ever sent in
# that header, never in a URL (a URL ends up in logs the masking misses). GITHUB_SERVER_URL and
# GITHUB_REPOSITORY are the runner's.
#
#   api METHOD PATH [curl args...]    PATH is under /repos/<owner>/<repo>
#   api_pages PATH                    every page of a list, as one JSON array (PATH has a `?`)

: "${FORGEJO_TOKEN:?FORGEJO_TOKEN is not set}"
: "${GITHUB_SERVER_URL:?GITHUB_SERVER_URL is not set}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"

repo_api="$GITHUB_SERVER_URL/api/v1/repos/$GITHUB_REPOSITORY"

api() {
	local method="$1" path="$2"
	shift 2
	curl --fail --silent --show-error --request "$method" \
		--header "Authorization: Bearer $FORGEJO_TOKEN" --header 'Content-Type: application/json' \
		"$@" "$repo_api$path"
}

api_pages() {
	local path="$1" page=1 chunk
	while :; do
		chunk="$(api GET "$path&limit=50&page=$page")"
		[ "$(jq length <<<"$chunk")" -gt 0 ] || break
		echo "$chunk"
		[ "$(jq length <<<"$chunk")" -ge 50 ] || break
		page=$((page + 1))
	done | jq -s 'add // []'
}
