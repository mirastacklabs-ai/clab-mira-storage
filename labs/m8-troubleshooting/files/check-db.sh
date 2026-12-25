#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-db: the database process from lab start runs and commits, with no write failing.
# shellcheck source=labs/m8-troubleshooting/files/live.sh
. /opt/lab/live.sh

failed() { sed -n 's/.* enospc=\([0-9]*\) .*/\1/p' /run/m8/db.stat 2>/dev/null; }

check() {
	pid=$(the_one m8-db) || return 1
	db_files "$pid" || return 1
	# one commit is one 64-byte log line and 8 KiB written: the kernel's own counts
	best=0
	for _ in 1 2 3; do
		progress "$pid" "$logfd"
		p0=${p:-0} w0=${w:-0} b0=${b:-0} e0=$(failed)
		sleep 2
		progress "$pid" "$logfd"
		n=$(commits "$p0" "${p:-0}" "$w0" "${w:-0}")
		{ [ "${b:-0}" -gt "$b0" ] && [ -n "$e0" ] && [ "$(failed)" = "$e0" ]; } || n=0
		[ "$n" -lt 10 ] || return 0
		[ "$n" -le "$best" ] || best=$n
	done
	echo "under 10 commits in 2 s (best of 3: $best)" >&2
	return 1
}

if check; then printf 'db_ok=1'; else printf 'db_ok=0'; fi
