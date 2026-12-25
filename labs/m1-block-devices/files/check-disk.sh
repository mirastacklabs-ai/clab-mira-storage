#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-disk: the saved device and major:minor are the lab's 256 MiB device-mapper disk.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m1-disk.txt
want=$(cat /run/mira-storage/m1/majmin)

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	dev=$(get device)
	[ -n "$dev" ] || { echo "no device= line" >&2; return 1; }
	[ "$(ms_majmin "$dev")" = "$want" ] || { echo "device= is not the new disk" >&2; return 1; }
	[ "$(get majmin)" = "$want" ] || { echo "majmin= does not match that disk" >&2; return 1; }
	# it is still one of this node's dm devices, at full size
	name=$(cat "/sys/dev/block/$want/dm/name") || return 1
	ms_list | grep -q "^dm $name " || return 1
	[ "$(cat "/sys/dev/block/$want/size")" = $((256 * 2048)) ] || { echo "the disk changed size" >&2; return 1; }
	# "none" is what the disk held when it arrived; anything else has to be what is on it now
	fstype=$(get fstype)
	now=$(blkid -p -s TYPE -o value "/dev/mapper/$name")
	[ "$fstype" = none ] || { [ -n "$now" ] && [ "$fstype" = "$now" ]; } || { echo "fstype= is wrong" >&2; return 1; }
}

if check; then printf 'disk_ok=1'; else printf 'disk_ok=0'; fi
