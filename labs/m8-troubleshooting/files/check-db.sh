#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-db: the database process from lab start runs and commits.
t=/run/mira-storage/m8

check() {
	pid=$(cat "$t/db_pid") || return 1
	[ "$(readlink "/proc/$pid/exe")" = /usr/local/bin/m8-db ] || { echo "the database is not running" >&2; return 1; }
	[ "$(awk '{print $22}' "/proc/$pid/stat")" = "$(cat "$t/db_starttime")" ] ||
		{ echo "the database was restarted" >&2; return 1; }
	case $(awk '{print $3}' "/proc/$pid/stat") in
	Z | X | T | t) echo "the database is stopped" >&2; return 1 ;;
	esac
	logfd=
	for f in /proc/"$pid"/fd/*; do
		case $(readlink "$f") in */db.log | */db.log*' (deleted)') logfd=${f##*/} ;; esac
	done
	[ -n "$logfd" ] || return 1
	# one commit is one 64-byte log line: the file position is the kernel's own count
	best=0
	for _ in 1 2 3; do
		a=$(awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd" 2>/dev/null)
		sleep 2
		b=$(awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd" 2>/dev/null)
		n=$(((${b:-0} - ${a:-0}) / 64))
		[ "$n" -lt 10 ] || return 0
		[ "$n" -le "$best" ] || best=$n
	done
	echo "under 10 commits in 2 s (best of 3: $best)" >&2
	return 1
}

if check; then printf 'db_ok=1'; else printf 'db_ok=0'; fi
