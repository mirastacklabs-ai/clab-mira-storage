#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# One SLO sample a second from per-interval counters. A sample is good when in that second:
#   commits  at least 5 transactions committed
#   enospc   no write failed for lack of space
#   wait     writes and flushes of the database device took at most K ms on average (only with 3 or more of them)
# The last 120 samples are in /run/m8/slo.ring (1 good, 0 bad), the summary in /run/m8/slo, and every failed
# condition in /run/m8/slo.why.
K=30
d=/run/m8
dev=$(cat /run/mira-storage/m8/db_majmin) || exit 1
stat=/sys/dev/block/$dev/stat
ring=
good=0
n=0
seen=0
: >"$d/slo.why"

snap() {
	c='' e=''
	if read -r c e _ <"$d/db.stat"; then
		c=${c#commits=}
		e=${e#enospc=}
	fi 2>/dev/null
	read -r _ _ _ _ w _ _ wt _ _ _ _ _ _ _ f ft _ <"$stat"
	ios=$((w + f))
	ticks=$((wt + ft))
}

snap
while sleep 1; do
	pc=$c pe=$e pi=$ios pt=$ticks
	snap
	now=$(date +%s)
	ok=1
	if [ -z "$c" ] || [ -z "$pc" ] || [ $((c - pc)) -lt 5 ]; then
		ok=0
		echo "$now commits" >>"$d/slo.why"
	fi
	if [ -n "$e" ] && [ -n "$pe" ] && [ $((e - pe)) -ne 0 ]; then
		ok=0
		echo "$now enospc" >>"$d/slo.why"
	fi
	if [ $((ios - pi)) -ge 3 ] && [ $((ticks - pt)) -gt $((K * (ios - pi))) ]; then
		ok=0
		echo "$now wait" >>"$d/slo.why"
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
