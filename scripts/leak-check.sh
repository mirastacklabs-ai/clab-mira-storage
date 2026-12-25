#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Host side: map every lab device in the VM kernel to a running node. Devices of nodes that are gone are leaks.
#   leak-check.sh [sweep]
# env: LAB_DOCKER (docker command with its context), IMAGE (node image), STRICT=1 (running nodes fail too)
set -eu
: "${LAB_DOCKER:?}" "${IMAGE:?}"

# shellcheck disable=SC2086
node() { $LAB_DOCKER run --rm --privileged "$IMAGE" sh -c ". /usr/local/lib/mira-storage.sh; $1"; }

# Sets list ("<id> <device line>"), live and orphaned (ids).
scan() {
	# shellcheck disable=SC2016
	list=$(node 'for i in $(_ms_ids); do ms_list "$i" | sed "s/^/$i /"; done')
	# shellcheck disable=SC2086
	running=$($LAB_DOCKER ps -q --no-trunc)
	live=
	orphaned=
	for id in $(printf '%s\n' "$list" | awk 'NF {print $1}' | sort -u); do
		if printf '%s\n' "$running" | grep -q "^${id#mst}"; then
			live="$live $id"
		else
			orphaned="$orphaned $id"
		fi
	done
}

count() {
	# shellcheck disable=SC2086
	set -- $1
	echo "$#"
}

scan
if [ "${1:-}" = sweep ] && [ -n "$orphaned" ]; then
	cmds=
	for id in $orphaned; do cmds="$cmds ms_teardown $id;"; done
	node "$cmds" || echo "sweep: a teardown did not finish" >&2
	scan
fi
echo "leak-check live=$(count "$live") orphaned=$(count "$orphaned")"
for id in $orphaned; do
	printf '%s\n' "$list" | sed -n "s/^$id /orphan $id /p"
done
[ -z "$orphaned" ] || exit 1
[ "${STRICT:-0}" != 1 ] || [ -z "$live" ] || {
	echo "FAIL: STRICT=1 and running nodes still have devices:$live"
	exit 1
}
