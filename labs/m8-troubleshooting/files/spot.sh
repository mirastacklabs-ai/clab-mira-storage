#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by check-slo.sh and check-report.sh: the monitor from lab start, untouched state files, and a live sample.
t=/run/mira-storage/m8

untouched() {
	! awk '$5 == "/run" || $5 ~ "^/run/(m8|mira-storage)(/|$)" {f = 1} END {exit !f}' /proc/self/mountinfo ||
		{ echo "something is mounted over the lab's state files" >&2; return 1; }
}

monitor() {
	mon=$(cat "$t/slo_pid") || return 1
	# start time and state: fields 22 and 3 of stat
	got=$(awk '{print $22, $3}' "/proc/$mon/stat" 2>/dev/null)
	{ [ "${got% *}" = "$(cat "$t/slo_starttime")" ] &&
		[ "$(tr '\0' ' ' 2>/dev/null <"/proc/$mon/cmdline")" = 'sh /opt/lab/m8-slo.sh ' ]; } ||
		{ echo "the monitor from lab start is not running" >&2; return 1; }
	case ${got#* } in Z | X | T | t) echo "the monitor is stopped" >&2; return 1 ;; esac
}

# age in seconds of a file the monitor writes; large when it is not there
age() {
	m=$(stat -c %Y "$1" 2>/dev/null) || m=0
	echo $(($(date +%s) - m))
}

counters() {
	p=$(awk '$1 == "pos:" {print $2}' "/proc/$db/fdinfo/$logfd" 2>/dev/null)
	s=$(awk '{print $5 + $16, $8 + $17}' "/sys/dev/block/$dev/stat" 2>/dev/null)
}

# live: how many of three 1 s samples, taken now from kernel counters, are good (commits and wait, as the monitor)
live_round() {
	live=0
	db=$(cat "$t/db_pid") || return 1
	dev=$(cat "$t/db_majmin") || return 1
	[ "$(awk '{print $22}' "/proc/$db/stat" 2>/dev/null)" = "$(cat "$t/db_starttime")" ] || return 1
	logfd=
	for f in /proc/"$db"/fd/*; do
		case $(readlink "$f") in */db.log | */db.log' (deleted)') logfd=${f##*/} ;; esac
	done
	[ -n "$logfd" ] || return 1
	counters
	for _ in 1 2 3; do
		p0=${p:-0} s0=${s:-0 0}
		sleep 1
		counters
		if echo "$p0 ${p:-0} $s0 ${s:-0 0}" |
			awk '{n = $5 - $3; exit !($2 - $1 >= 320 && (n < 1 || $6 - $4 <= 30 * n))}'; then
			live=$((live + 1))
		fi
	done
}
