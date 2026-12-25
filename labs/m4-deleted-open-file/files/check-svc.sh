#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-svc: the service from lab start is running and writes to the live log.
# shellcheck source=labs/m4-deleted-open-file/files/m4-lib.sh
. /opt/lab/m4-lib.sh
log=/var/log/app/app.log

pos() {
	awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd"
}

check() {
	pid=$(svc_pid) || { echo "the service from lab start is not running" >&2; return 1; }
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		*' (deleted)') echo "the service holds a deleted file: $l" >&2; return 1 ;;
		esac
	done
	want=$(vol) || return 1
	logfd=$(fd_on "$pid" "$want") || { echo "the service has no file open on the log volume" >&2; return 1; }
	[ "$(stat -c '%Hd:%Ld' "$log")" = "$want" ] || { echo "$log is not on the log volume" >&2; return 1; }
	[ "$(stat -L -c '%Hd:%Ld %i' "/proc/$pid/fd/$logfd")" = "$(stat -c '%Hd:%Ld %i' "$log")" ] ||
		{ echo "$log is another file than the open one" >&2; return 1; }
	# the file position moves only with the service's own writes
	a=$(pos)
	sleep 2
	b=$(pos)
	{ [ -n "$a" ] && [ -n "$b" ] && [ "$b" -gt "$a" ]; } || { echo "the service is not writing to $log" >&2; return 1; }
}

if check; then printf 'svc_ok=1'; else printf 'svc_ok=0'; fi
