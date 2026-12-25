#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-loss: the saved numbers are those of a real run of the first build that lost acknowledged entries.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m6-fsync-durability/files/crash-lib.sh
. /opt/lab/crash-lib.sh
f=/root/results/m6-loss.txt
log=/run/m6/crash.log

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	# reading a suspended disk would hang this check
	[ "$(dmsetup info -c --noheadings -o suspended "$(ms_id)-ledger" 2>/dev/null)" = Active ] ||
		{ echo "the ledger disk is suspended or gone" >&2; return 1; }
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	[ -r "$log" ] || { echo "m6-crash has not been run" >&2; return 1; }
	a=$(get acked)
	l=$(get lost)
	case "$a,$l" in
	,* | *, | *[!0-9,]*) echo "acked= and lost= must be numbers" >&2; return 1 ;;
	esac
	own_disk /srv/ledger/ledger.dat ledger || { echo "/srv/ledger is not the lab's ledger disk" >&2; return 1; }
	# every real power cut mounts the disk once more
	[ "$(dumpe2fs -h "/dev/mapper/$(ms_id)-ledger" 2>/dev/null | awk -F: '$1 == "Mount count" {print $2 + 0}')" -ge 2 ] ||
		{ echo "the disk has not been through a power cut; run m6-crash" >&2; return 1; }
	bin0=$(cat /run/mira-storage/m6/bin0.sha) || return 1
	runs=$(awk -v a="acked=$a" -v l="lost=$l" -v b="bin=$bin0" \
		'$2 == a && $4 == l && $5 == b && substr($4, 6) + 0 > 0 && $1 ~ /^run=[0-9]+$/ { print substr($1, 5) }' "$log")
	[ -n "$runs" ] || { echo "no run that lost entries has these numbers" >&2; return 1; }
	# the run left its acks behind, and the ledger still holds only what survived
	for r in $runs; do
		[ -r "/run/m6/acks.$r" ] || continue
		now=$(crash_count /srv/ledger/ledger.dat "$r" "/run/m6/acks.$r" 200)
		[ "$now" = "run=$r acked=$a survived=$((a - l)) lost=$l" ] && return 0
	done
	echo "the ledger on /srv/ledger does not match that run; run m6-crash again" >&2
	return 1
}

if check; then printf 'loss_ok=1'; else printf 'loss_ok=0'; fi
