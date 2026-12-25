#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# One SLO sample a second from per-interval counters. A sample is good when in that second:
#   commits  at least 5 transactions committed: the database's position in db.log moved by 5 lines of 64 bytes
#   enospc   no write failed for lack of space
#   wait     writes and flushes of the database device took at most K ms on average (when there was any)
# The last 120 samples are in /run/m8/slo.ring (1 good, 0 bad), the summary in /run/m8/slo, and every failed
# condition, with the number measured, in /run/m8/slo.why.
K=30
d=/run/m8
dev=$(cat /run/mira-storage/m8/db_majmin) || exit 1
stat=/sys/dev/block/$dev/stat
t=/run/mira-storage/m8
pid=$(cat "$t/db_pid") || exit 1
born=$(cat "$t/db_starttime") || exit 1
logfd=
ring=
good=0
n=0
seen=0
: >"$d/slo.why"

# the database's position in db.log; empty when that process is not there
position() {
	pos=
	read -r line 2>/dev/null <"/proc/$pid/stat" || return 0
	# shellcheck disable=SC2086
	set -- ${line##*) }
	[ "${20}" = "$born" ] || return 0
	if [ -z "$logfd" ]; then
		for f in /proc/"$pid"/fd/*; do
			case $(readlink "$f") in */db.log | */db.log' (deleted)') logfd=${f##*/} ;; esac
		done
	fi
	while read -r key val; do
		[ "$key" != pos: ] || pos=$val
	done 2>/dev/null <"/proc/$pid/fdinfo/$logfd"
}

snap() {
	position
	e=
	if read -r _ e _ <"$d/db.stat"; then e=${e#enospc=}; fi 2>/dev/null
	case $e in *[!0-9]*) e= ;; esac
	read -r _ _ _ _ w _ _ wt _ _ _ _ _ _ _ f ft _ <"$stat"
	ios=$((w + f))
	ticks=$((wt + ft))
}

snap
while sleep 1; do
	pp=$pos pe=$e pi=$ios pt=$ticks
	snap
	now=$(date +%s)
	ok=1
	commits=0
	[ -z "$pos" ] || [ -z "$pp" ] || commits=$(((pos - pp) / 64))
	if [ "$commits" -lt 5 ]; then
		ok=0
		echo "$now commits $commits" >>"$d/slo.why"
	fi
	if [ -z "$e" ] || [ -z "$pe" ] || [ "$e" != "$pe" ]; then
		ok=0
		echo "$now enospc ${e:-unread}" >>"$d/slo.why"
	fi
	if [ $((ios - pi)) -ge 1 ] && [ $((ticks - pt)) -gt $((K * (ios - pi))) ]; then
		ok=0
		echo "$now wait $(((ticks - pt) / (ios - pi)))" >>"$d/slo.why"
	fi
	ring=$ring$ok
	good=$((good + ok))
	n=$((n + 1))
	if [ "$n" -gt 120 ]; then
		case $ring in 1*) good=$((good - 1)) ;; esac
		ring=${ring#?}
		n=120
	fi
	seen=$((good * 1000 / n))
	printf '%s\n' "$ring" | fold -w1 >"$d/slo.ring.tmp" && mv "$d/slo.ring.tmp" "$d/slo.ring"
	printf 'window_s=%d good_pct=%d.%d\n' "$n" $((seen / 10)) $((seen % 10)) >"$d/slo.tmp" && mv "$d/slo.tmp" "$d/slo"
done
