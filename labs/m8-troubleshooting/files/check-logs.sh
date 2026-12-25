#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-logs: the log volume is in its place, its space has names again, and the same shipper writes its log.
t=/run/mira-storage/m8
d=/var/log/db
log=$d/app.log

pos() {
	awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd"
}

check() {
	want=$(cat "$t/logs_majmin") || return 1
	[ "$(stat -c '%Hd:%Ld' "$d")" = "$want" ] || { echo "$d is not on the log volume" >&2; return 1; }
	used=$(df --output=used -B1M "$d" | tail -n1 | tr -d ' ')
	seen=$(du -s -B1M -x "$d" | cut -f1)
	{ [ -n "$used" ] && [ -n "$seen" ] && [ $((used - seen)) -le 16 ]; } ||
		{ echo "df and du differ: ${used:-?} and ${seen:-?} MiB" >&2; return 1; }
	pct=$(df --output=pcent "$d" | tail -n1 | tr -d ' %')
	[ "$pct" -le 60 ] || { echo "$d is $pct% full" >&2; return 1; }

	pid=$(cat "$t/svc_pid") || return 1
	case $(readlink "/proc/$pid/exe") in
	/usr/local/bin/m4-svc) ;;
	*) echo "the shipper is not running" >&2; return 1 ;;
	esac
	[ "$(awk '{print $22}' "/proc/$pid/stat")" = "$(cat "$t/svc_starttime")" ] ||
		{ echo "the shipper was restarted" >&2; return 1; }
	case $(awk '{print $3}' "/proc/$pid/stat") in
	Z | X | T | t) echo "the shipper is stopped" >&2; return 1 ;;
	esac
	logfd=
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		*' (deleted)') echo "the shipper holds a deleted file: $l" >&2; return 1 ;;
		"$log") logfd=${f##*/} ;;
		esac
	done
	[ -n "$logfd" ] || { echo "the shipper has not opened $log" >&2; return 1; }
	held=$(stat -L -c '%Hd:%Ld %i' "/proc/$pid/fd/$logfd")
	{ [ "$held" = "$(stat -c '%Hd:%Ld %i' "$log")" ] && [ "${held% *}" = "$want" ]; } ||
		{ echo "$log is not the file the shipper writes on the log volume" >&2; return 1; }
	a=$(pos)
	sleep 2
	b=$(pos)
	{ [ -n "$a" ] && [ -n "$b" ] && [ "$b" -gt "$a" ]; } || { echo "the shipper is not writing to $log" >&2; return 1; }
}

if check; then printf 'logs_ok=1'; else printf 'logs_ok=0'; fi
