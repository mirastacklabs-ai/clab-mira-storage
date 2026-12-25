#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-device: the device, kernel name, mount point and write wait in the saved file.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m5-slow.txt
t=/run/mira-storage/m5

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	vol=/dev/mapper/$(ms_id)-db
	want=$(ms_majmin "$vol") || return 1
	[ "$want" = "$(cat "$t/db_majmin")" ] || { echo "the lab's volume is not the one set up at start" >&2; return 1; }
	dev=$(get device)
	[ -n "$dev" ] || { echo "no device= line" >&2; return 1; }
	[ "$(ms_majmin "$dev")" = "$want" ] || { echo "device= is not the slow device" >&2; return 1; }
	[ "$(get kname)" = "$(ms_sysname "$vol")" ] || { echo "kname= is not the kernel name of that device" >&2; return 1; }
	[ "$(get mount)" = /srv/db ] || { echo "mount= is not where that device is mounted" >&2; return 1; }
	[ "$(stat -c '%Hd:%Ld' /srv/db)" = "$want" ] ||
		{ echo "that device is not mounted there now" >&2; return 1; }
	# the live table's value while it has one, else the one kept at start
	d=$(dmsetup table "$(ms_id)-db" | awk '$3 == "delay" {print $9}')
	[ "${d:-0}" -gt 0 ] || d=$(($(cat "$t/p1") / 1000))
	get await_ms | awk -v d="$d" '!/^[0-9]+(\.[0-9]+)?$/ {exit 1} {exit !($1 >= d * 0.85 && $1 <= d * 1.25)}' ||
		{ echo "await_ms= is not the wait of the slow device, in milliseconds" >&2; return 1; }
}

if check; then printf 'device_ok=1'; else printf 'device_ok=0'; fi
