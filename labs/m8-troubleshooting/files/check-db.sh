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
	a=$(awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd")
	c=$(sed -n 's/^commits=\([0-9]*\) .*/\1/p' /run/m8/db.stat)
	sleep 2
	b=$(awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd")
	e=$(sed -n 's/^commits=\([0-9]*\) .*/\1/p' /run/m8/db.stat)
	{ [ $((b - a)) -ge 640 ] && [ $((e - c)) -ge 10 ]; } ||
		{ echo "under 10 commits in 2 s ($(((b - a) / 64)) log lines)" >&2; return 1; }
}

if check; then printf 'db_ok=1'; else printf 'db_ok=0'; fi
