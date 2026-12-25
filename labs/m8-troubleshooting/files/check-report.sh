#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-report: the incident report names the three problems, one per cause_N line, and the server is healthy now.
# shellcheck source=labs/m8-troubleshooting/files/spot.sh
. /opt/lab/spot.sh
f=/root/results/m8-incident.txt

causes() {
	awk '
		function a(s) {return s ~ /delet|unlink/ && s ~ /open|held|hold/}
		function b(s) {return s ~ /delay|latency/ && s ~ /dm|device|table|target|volume|disk/}
		function c(s) {return s ~ /wal|journal/ && s ~ /archiv|segment|backed.?up|backup/}
		function all(x, y, z) {return a(v[x]) && b(v[y]) && c(v[z])}
		{
			i = index($0, "=")
			k = tolower(substr($0, 1, i ? i - 1 : 0))
			gsub(/[ \t\r]/, "", k)
			if (k ~ /^cause_[123]$/) v[substr(k, 7)] = tolower(substr($0, i + 1))
		}
		END {exit !(all(1, 2, 3) || all(1, 3, 2) || all(2, 1, 3) || all(2, 3, 1) || all(3, 1, 2) || all(3, 2, 1))}
	' "$f"
}

healthy() {
	[ "$(age /run/m8/slo.ring)" -le 5 ] || { echo "the SLO monitor is not writing" >&2; return 1; }
	tail -n 30 /run/m8/slo.ring | awk '$1 == 1 {g++} END {exit !(NR == 30 && g >= 24)}' || return 1
	for _ in 1 2 3; do
		live_round || return 1
		[ "$live" -lt 2 ] || return 0
	done
	return 1
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	causes || { echo "cause_1 to cause_3 do not each name one of the three problems" >&2; return 1; }
	untouched && monitor || return 1
	healthy || { echo "the server is not healthy: see /run/m8/slo.why" >&2; return 1; }
}

if check; then printf 'report_ok=1'; else printf 'report_ok=0'; fi
