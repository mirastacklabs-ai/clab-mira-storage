#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t3-wal: the journal volume has room again, nothing not yet backed up is gone, and new segments are written.
t=/run/mira-storage/m8
d=/srv/wal

check() {
	want=$(cat "$t/wal_majmin") || return 1
	[ "$(stat -c '%Hd:%Ld' "$d")" = "$want" ] || { echo "$d is not the journal volume" >&2; return 1; }
	pct=$(df --output=pcent "$d" | tail -n1 | tr -d ' %')
	[ "$pct" -le 60 ] || { echo "$d is $pct% full" >&2; return 1; }
	while read -r sum name; do
		f=$d/$name
		{ [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c '%Hd:%Ld' "$f")" = "$want" ] &&
			[ "$(sha256sum <"$f")" = "$sum  -" ]; } ||
			{ echo "$name was not backed up and is gone or changed" >&2; return 1; }
	done <"$t/unarchived.sum"

	# the database holds a segment newer than any from before the lab started
	pid=$(cat "$t/db_pid") || return 1
	last=$(cat "$t/last_seq") || return 1
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		"$d"/wal-*.seg)
			seq=${l##*/wal-}
			[ "${seq%.seg}" -gt "$last" ] && [ "$(stat -L -c '%Hd:%Ld' "$f")" = "$want" ] && return 0
			;;
		esac
	done
	echo "the database has no new segment on $d" >&2
	return 1
}

if check; then printf 'wal_ok=1'; else printf 'wal_ok=0'; fi
