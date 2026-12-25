#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC2016
# Serve `mira lab panel` and check its JSON against the running lab (13100 belongs to the video kit).
# Run from the repo root, with a lab of this course started. env: MIRA, LAB_CONTEXT, JQ (a jq command).
set -eu
: "${MIRA:?}" "${LAB_CONTEXT:?}" "${JQ:?}"
export MIRA_LAB_HOME="${MIRA_LAB_HOME:-$PWD/.dev/home}" MIRA_DOCKER_CONTEXT="$LAB_CONTEXT"
port=13111
log=.dev/panel.log

fail() {
	echo "panel-smoke: FAIL $*"
	exit 1
}

get() { curl -sf --max-time 10 -H "Host: 127.0.0.1:$port" "http://127.0.0.1:$port$1"; }

# assert JSON STEP FILTER [jq options]
assert() {
	json=$1
	step=$2
	filter=$3
	shift 3
	# shellcheck disable=SC2086
	printf '%s\n' "$json" | $JQ -e "$@" "$filter" >/dev/null || fail "$step: $(printf '%.400s' "$json")"
}

mkdir -p .dev
! curl -s --max-time 2 "http://127.0.0.1:$port/" >/dev/null || fail "port $port is already in use"
"$MIRA" --context "$LAB_CONTEXT" lab panel --no-open --port "$port" >"$log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || :' EXIT

i=0
until course=$(get /api/course); do
	kill -0 "$pid" 2>/dev/null || fail "panel exited: $(tail -n3 "$log")"
	[ "$i" -lt 50 ] || fail "panel did not answer"
	sleep 0.2
	i=$((i + 1))
done
labs=$(for d in labs/*/; do basename "$d"; done | grep -c .)
assert "$course" "lab count" '.labs | length == ($n | tonumber)' --arg n "$labs"
assert "$course" "lab summaries" 'all(.labs[]; (.summary // "") != "")'

status=$(get /api/status) || fail "no status: is a lab running?"
assert "$status" "tasks" '.tasks | length > 0'
assert "$status" "task text (README split)" 'all(.tasks[]; (.readme // "") != "")'
assert "$status" "check descriptions" 'all(.tasks[].checks[]; (.desc | length) > 0 and (.desc | length) <= 70)'
assert "$status" "hints" 'all(.tasks[].checks[]; .hints_total >= 2)'

echo "panel-smoke: PASS"
