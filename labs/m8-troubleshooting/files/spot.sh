#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by check-slo.sh and check-report.sh: the monitor from lab start, untouched state files, and a live sample.
# shellcheck source=labs/m8-troubleshooting/files/live.sh
. /opt/lab/live.sh

untouched() {
	! awk '$5 == "/run" || $5 ~ "^/run/(m8|mira-storage)(/|$)" {f = 1} END {exit !f}' /proc/self/mountinfo ||
		{ echo "something is mounted over the lab's state files" >&2; return 1; }
}

monitor() {
	the_monitor >/dev/null
}

# age in seconds of a file the monitor writes; large when it is not there
age() {
	m=$(stat -c %Y "$1" 2>/dev/null) || m=0
	echo $(($(date +%s) - m))
}

counters() {
	progress "$db" "$logfd"
	s=$(awk '{print $5 + $16, $8 + $17}' "/sys/dev/block/$dev/stat" 2>/dev/null)
}

# live: how many of three 1 s samples, taken now from kernel counters, are good (commits, beat and wait)
live_round() {
	live=0
	db=$(the_one m8-db) || return 1
	db_files "$db" || return 1
	dev=$(dm_dev db)
	counters
	for _ in 1 2 3; do
		p0=${p:-0} w0=${w:-0} b0=${b:-0} s0=${s:-0 0}
		sleep 1
		counters
		if [ "$(commits "$p0" "${p:-0}" "$w0" "${w:-0}")" -ge 5 ] && [ "${b:-0}" -gt "$b0" ] &&
			echo "$s0 ${s:-0 0}" | awk -v k="$K" '{n = $3 - $1; exit !(n < 1 || $4 - $2 <= k * n)}'; then
			live=$((live + 1))
		fi
	done
}
