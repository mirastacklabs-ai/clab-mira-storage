#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-svc: the service from lab start is running and writes to the live log.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
t=/run/mira-storage/m4
log=/var/log/app/app.log

pos() {
	awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd"
}

check() {
	pid=$(cat "$t/pid") || return 1
	case $(readlink "/proc/$pid/exe") in
	/usr/local/bin/m4-svc*) ;;
	*) echo "the service is not running" >&2; return 1 ;;
	esac
	start=$(awk '{print $22}' "/proc/$pid/stat")
	[ "$start" = "$(cat "$t/starttime")" ] || { echo "the service was restarted" >&2; return 1; }
	# it started together with the lab's disk holders, not later
	first=$(awk '{print $22}' "/proc/$(pgrep -o -x ms-hold)/stat") || return 1
	[ $((start - first)) -le $((60 * $(getconf CLK_TCK))) ] || { echo "the service was restarted" >&2; return 1; }

	logfd=
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		*' (deleted)') echo "the service holds a deleted file: $l" >&2; return 1 ;;
		"$log") logfd=${f##*/} ;;
		esac
	done
	[ -n "$logfd" ] || { echo "the service has not opened $log" >&2; return 1; }
	held=$(stat -L -c '%Hd:%Ld %i' "/proc/$pid/fd/$logfd")
	[ "$held" = "$(stat -c '%Hd:%Ld %i' "$log")" ] || { echo "$log is another file than the open one" >&2; return 1; }
	[ "${held% *}" = "$(ms_majmin "/dev/mapper/$(ms_id)-logs")" ] ||
		{ echo "$log is not on the log volume" >&2; return 1; }
	# the file position moves only with the service's own writes
	a=$(pos)
	sleep 2
	b=$(pos)
	{ [ -n "$a" ] && [ -n "$b" ] && [ "$b" -gt "$a" ]; } || { echo "the service is not writing to $log" >&2; return 1; }
}

if check; then printf 'svc_ok=1'; else printf 'svc_ok=0'; fi
