#!/usr/bin/env bash
# Usage: poseidon-result.sh JOB
#
# Exits 0 when this run's job named JOB passed, or was cancelled without ever getting a runner
# (GitHub gives up on a macOS job after 15 minutes: no runner, no steps). Anything else exits 1: a
# failed build, one cancelled while it ran, or no such job. Needs gh with GH_TOKEN (actions: read),
# and GITHUB_REPOSITORY and GITHUB_RUN_ID, the runner's.
set -euo pipefail

name="$1"
job="$(gh api --paginate "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs" |
	jq -c --arg name "$name" '.jobs[] | select(.name == $name)
		| {conclusion, runner: (.runner_id // 0), steps: (.steps | length), html_url}')"
[ -n "$job" ] || {
	echo "::error::this run has no job named $name"
	exit 1
}

conclusion="$(jq -r .conclusion <<<"$job")"
if [ "$conclusion" = success ]; then
	echo "$name passed"
elif jq -e '.conclusion == "cancelled" and .runner == 0 and .steps == 0' <<<"$job" >/dev/null; then
	echo "::warning::GitHub had no macOS runner for $name: poseidon was not built"
else
	echo "::error::$name: $conclusion ($(jq -r .html_url <<<"$job"))"
	exit 1
fi
