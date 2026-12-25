#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-failed: the saved file names the array, the member and the array's state as first found.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m7-raid/files/array.sh
. /opt/lab/array.sh
f=/root/results/m7-raid.txt

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

is_failed_disk() {
	mm=$(ms_majmin "$1") || return 1
	[ "$(cat "/sys/dev/block/$mm/diskseq")" = "$(cat "$t/leg1_seq")" ]
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	array_ok || return 1
	a=$(get array)
	if [ -z "$a" ] || [ "$(ms_majmin "$a")" != "$(cat "/sys/block/$m/dev")" ]; then
		echo "array= is not this node's array" >&2
		return 1
	fi
	d=$(get failed)
	[ -n "$d" ] || { echo "no failed= line" >&2; return 1; }
	# a name of the disk (still valid after it is deleted), or any path that leads to it now
	printf '%s' "$d" | sha256sum | cut -d' ' -f1 | grep -qxFf - "$t/leg1_refs" || is_failed_disk "$d" ||
		{ echo "failed= is not the failed member" >&2; return 1; }
	[ "$(get state | tr '[:upper:]' '[:lower:]')" = degraded ] || { echo "state= is wrong" >&2; return 1; }
}

if check; then printf 'failed_ok=1'; else printf 'failed_ok=0'; fi
