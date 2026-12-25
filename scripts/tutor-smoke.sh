#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC2016
# Drive `mira mcp` over stdio (newline-delimited JSON-RPC) against the running lab. No model, no API key.
# Run from the repo root, with a lab of this course started. env: MIRA, LAB_CONTEXT, LAB_DOCKER, JQ (a jq command).
set -eu
: "${MIRA:?}" "${LAB_CONTEXT:?}" "${LAB_DOCKER:?}" "${JQ:?}"
export MIRA_LAB_HOME="${MIRA_LAB_HOME:-$PWD/.dev/home}" MIRA_DOCKER_CONTEXT="$LAB_CONTEXT"
out=.dev/mcp.out
err=.dev/mcp.err
pid=

fail() {
	echo "tutor-smoke: FAIL $*"
	exit 1
}

# shellcheck disable=SC2086
jqr() { $JQ "$@"; }

cleanup() {
	exec 3>&-
	if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || :; fi
	rm -f .dev/mcp.in
}

lab=$("$MIRA" --context "$LAB_CONTEXT" lab status --json | jqr -r .lab) || fail "no running lab"
case $lab in "" | null) fail "no running lab" ;; esac
node=clab-mira-storage-$lab-node
# shellcheck disable=SC2086
$LAB_DOCKER exec "$node" mira-storage snapshot >/dev/null || fail "snapshot on $node"

# the commands the teacher notes give the tutor: list items and fenced lines of "## Tutor commands"
cmds=$(awk '/^## / {on = ($0 == "## Tutor commands"); next}
	!on {next}
	/^```/ {fence = !fence; next}
	fence {print; next}
	/^- `/ {split($0, a, "`"); print a[2]}' "labs/$lab/teacher.md" | sed 's/^show //' | grep -v '<' || :)
# a results file the learner has not written yet would only say "no such file"
for f in $(printf '%s\n' "$cmds" | tr ' ' '\n' | grep '^/root/results/[a-z0-9._-]*$' || :); do
	# shellcheck disable=SC2086
	$LAB_DOCKER exec "$node" sh -c "mkdir -p /root/results && touch $f"
done

mkdir -p .dev
[ -p .dev/mcp.in ] || mkfifo .dev/mcp.in
: >"$out"
: >"$err"
"$MIRA" mcp --course storage --context "$LAB_CONTEXT" <.dev/mcp.in >"$out" 2>"$err" &
pid=$!
exec 3>.dev/mcp.in
trap cleanup EXIT

send() { printf '%s\n' "$1" >&3; }

n=0
# rpc METHOD PARAMS: send a request and set reply to its response line.
rpc() {
	n=$((n + 1))
	send "{\"jsonrpc\":\"2.0\",\"id\":$n,\"method\":\"$1\",\"params\":$2}"
	i=0
	while [ "$i" -lt 300 ]; do
		reply=$(grep -E "\"id\":${n}[,}]" "$out" | grep -E '"(result|error)":' | head -n1 || :)
		[ -z "$reply" ] || return 0
		kill -0 "$pid" 2>/dev/null || fail "server exited during $1: $(tail -n3 "$err")"
		! grep -qE 'level=fatal|panic' "$err" || fail "server error during $1: $(tail -n3 "$err")"
		sleep 0.2
		i=$((i + 1))
	done
	fail "no reply to $1 in 60s"
}

# assert STEP FILTER [jq options]: the filter must hold for the last reply.
assert() {
	step=$1
	filter=$2
	shift 2
	printf '%s\n' "$reply" | jqr -e "$@" "$filter" >/dev/null || fail "$step: $(printf '%.400s' "$reply")"
}

tool() { rpc tools/call "{\"name\":\"$1\",\"arguments\":$2}"; }
ok='(.result.isError != true) and ([.result.content[]?.text] | join("") | length > 0)'

rpc initialize '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"tutor-smoke","version":"1"}}'
assert initialize '.result.instructions | contains("## This course: Linux Storage")'
send '{"jsonrpc":"2.0","method":"notifications/initialized"}'

rpc tools/list '{}'
patterns=$(sed -n '/^show_allowlist:/,/^[a-z]/s/^ *- *"\(.*\)"$/\1/p' course.yaml)
[ -n "$patterns" ] || fail "no show_allowlist in course.yaml"
while IFS= read -r p; do
	assert "show pattern '$p'" '.result.tools[] | select(.name == "show") | .description | contains($p)' --arg p "$p"
done <<EOF
$patterns
EOF

labs=$(for d in labs/*/; do basename "$d"; done)
tool course_status '{}'
assert course_status '[.result.content[0].text | fromjson | .course.labs[]] | length == ($n | tonumber)' \
	--arg n "$(printf '%s\n' "$labs" | grep -c .)"

for l in $labs; do
	for part in teacher readme real-vs-modelled; do
		tool lab_info "{\"lab\":\"$l\",\"part\":\"$part\"}"
		assert "lab_info $l $part" "$ok"
	done
done

while IFS= read -r c; do
	[ -n "$c" ] || continue
	tool show "{\"node\":\"node\",\"cmd\":\"$c\"}"
	assert "show '$c'" "$ok"' and ([.result.content[].text] | join("") | test("\\[exit [0-9]+\\]") | not)'
done <<EOF
$cmds
cat /root/results/snapshot.txt
EOF

for c in 'df -h' 'cat /proc/mdstat'; do
	tool show "{\"node\":\"node\",\"cmd\":\"$c\"}"
	assert "refuse '$c'" '.result.isError == true and ([.result.content[].text] | join("") | contains("read-only"))'
done

tool run_checks '{"task":"t1"}'
assert run_checks "$ok"

echo "tutor-smoke: PASS ($lab)"
