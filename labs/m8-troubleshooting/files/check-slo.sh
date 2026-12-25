#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t4-slo: share of good samples over the last 120 seconds, from the monitor that has run since lab start.
t=/run/mira-storage/m8

check() {
	pid=$(cat "$t/slo_pid") || return 1
	# start time and state: fields 22 and 3 of stat
	got=$(awk '{print $22, $3}' "/proc/$pid/stat" 2>/dev/null)
	[ "${got% *}" = "$(cat "$t/slo_starttime")" ] || { echo "the monitor from lab start is not running" >&2; return 1; }
	case ${got#* } in
	Z | X | T | t) echo "the monitor is stopped" >&2; return 1 ;;
	esac
	age=$(($(date +%s) - $(stat -c %Y /run/m8/slo)))
	[ "$age" -le 5 ] || { echo "/run/m8/slo is $age s old" >&2; return 1; }
	read -r w g _ </run/m8/slo || return 1
	[ "$w" = window_s=120 ] || { echo "the window is not full yet: $w" >&2; return 1; }
	pct=${g#good_pct=}
}

if check; then printf 'slo_good_pct=%s' "$pct"; else printf 'slo_good_pct=NA'; fi
