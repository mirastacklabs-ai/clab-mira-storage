#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-device: the device, mount point and write wait in the saved file.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m5-slow.txt
want=$(cat /run/mira-storage/m5/db_majmin)

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	dev=$(get device)
	[ -n "$dev" ] || { echo "no device= line" >&2; return 1; }
	[ "$(ms_majmin "$dev")" = "$want" ] || { echo "device= is not the slow device" >&2; return 1; }
	[ "$(get mount)" = /srv/db ] || { echo "mount= is not where that device is mounted" >&2; return 1; }
	[ "$(findmnt -rn -o MAJ:MIN --mountpoint /srv/db | tail -n1)" = "$want" ] ||
		{ echo "that device is not mounted there now" >&2; return 1; }
	get await_ms | awk '!/^[0-9]+(\.[0-9]+)?$/ {exit 1} {exit !($1 >= 10 && $1 <= 2000)}' ||
		{ echo "await_ms= is not a plausible wait of the slow device, in milliseconds" >&2; return 1; }
}

if check; then printf 'device_ok=1'; else printf 'device_ok=0'; fi
