#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# One SLO sample a second from per-interval counters. A sample is good when in that second:
#   commits  at least 5 transactions committed: the database's position in db.log moved by 5 lines of 64 bytes
#   enospc   no write failed for lack of space
#   wait     writes and flushes of the database device took at most K ms on average (when there was any)
# The last 120 samples are in /run/m8/slo.ring (1 good, 0 bad), the summary in /run/m8/slo, and every failed
# condition, with the number measured, in /run/m8/slo.why. Commits count only with 8 KiB written for each, and the
# database's heartbeat must advance.
# shellcheck source=labs/m8-troubleshooting/files/live.sh
. /opt/lab/live.sh
K=50
d=/run/m8
dev=$(dm_dev db)
stat=/sys/dev/block/$dev/stat
pid=$(the_one m8-db) || exit 1
born=$(awk '{print $22}' "/proc/$pid/stat")
logfd=$(fd_on "$pid" '*/db.log' "$(dm_dev logs)") || exit 1
ring=
good=0
n=0
seen=0
: >"$d/slo.why"

# the database's counters; the position is empty when that process is not there or is stopped
snap() {
	pos=
	wch=0
	if read -r line 2>/dev/null <"/proc/$pid/stat"; then
		# shellcheck disable=SC2086
		set -- ${line##*) }
		case $1 in
		T | t | Z | X) ;;
		*)
			if [ "${20}" = "$born" ]; then
				while read -r key val; do
					[ "$key" != pos: ] || pos=$val
				done 2>/dev/null <"/proc/$pid/fdinfo/$logfd"
				while read -r key val; do
					[ "$key" != wchar: ] || wch=$val
				done 2>/dev/null <"/proc/$pid/io"
			fi
			;;
		esac
	fi
	e=
	beat=
	if read -r _ e beat <"$d/db.stat"; then
		e=${e#enospc=}
		beat=${beat#beat=}
	fi 2>/dev/null
	case $e in *[!0-9]*) e= ;; esac
	case $beat in *[!0-9]*) beat= ;; esac
	read -r _ _ _ _ w _ _ wt _ _ _ _ _ _ _ f ft _ <"$stat"
	ios=$((w + f))
	ticks=$((wt + ft))
}

snap
while sleep 1; do
	pp=$pos pw=$wch pb=$beat pe=$e pi=$ios pt=$ticks
	snap
	now=$(date +%s)
	ok=1
	done5=0
	[ -z "$pos" ] || [ -z "$pp" ] || done5=$(commits "$pp" "$pos" "$pw" "$wch")
	if [ "$done5" -lt 5 ]; then
		ok=0
		echo "$now commits $done5" >>"$d/slo.why"
	fi
	if [ -z "$beat" ] || [ -z "$pb" ] || [ "$beat" -le "$pb" ]; then
		ok=0
		echo "$now beat ${beat:-unread}" >>"$d/slo.why"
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
