#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-report: the incident report names the three problems, and the server is healthy now.
f=/root/results/m8-incident.txt

# the monitor from lab start is running and writing
monitor() {
	pid=$(cat /run/mira-storage/m8/slo_pid) || return 1
	got=$(awk '{print $22, $3}' "/proc/$pid/stat" 2>/dev/null)
	[ "${got% *}" = "$(cat /run/mira-storage/m8/slo_starttime)" ] || { echo "the SLO monitor is not running" >&2; return 1; }
	case ${got#* } in Z | X | T | t) echo "the SLO monitor is stopped" >&2; return 1 ;; esac
	[ $(($(date +%s) - $(stat -c %Y /run/m8/slo.ring))) -le 5 ] ||
		{ echo "the SLO monitor is not running" >&2; return 1; }
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	for re in 'deleted|open' 'delay|latency|slow' 'wal|journal|archiv'; do
		grep -qiE "$re" "$f" || { echo "the report does not cover all three problems" >&2; return 1; }
	done
	monitor || return 1
	tail -n 30 /run/m8/slo.ring | awk '$1 == 1 {g++} END {exit !(NR == 30 && g >= 24)}' ||
		{ echo "the server is not healthy: see /run/m8/slo.why" >&2; return 1; }
}

if check; then printf 'report_ok=1'; else printf 'report_ok=0'; fi
