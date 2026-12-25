#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-slo: share of good samples over the last 120 seconds, from the monitor that has run since lab start. A value of
# 90 or more also has to agree with what the kernel counters show right now.
# shellcheck source=labs/m8-troubleshooting/files/spot.sh
. /opt/lab/spot.sh

summary() {
	[ "$(age /run/m8/slo)" -le 5 ] || { echo "/run/m8/slo is not being written" >&2; return 1; }
	read -r w g _ 2>/dev/null </run/m8/slo || return 1
	[ "$w" = window_s=120 ] || { echo "the window is not full yet: $w" >&2; return 1; }
	pct=${g#good_pct=}
}

check() {
	untouched && monitor || return 1
	for _ in 1 2 3; do
		summary || return 1
		awk -v v="$pct" 'BEGIN {exit !(v >= 90)}' || return 0
		live_round || break
		ring=$(tail -n 3 /run/m8/slo.ring 2>/dev/null | grep -c '^1$')
		if [ "$live" -ge 2 ] && [ $((ring - live)) -le 1 ] && [ $((live - ring)) -le 1 ]; then
			summary
			return
		fi
	done
	echo "the summary does not match the server as it is now" >&2
	return 1
}

if check; then printf 'slo_good_pct=%s' "$pct"; else printf 'slo_good_pct=NA'; fi
