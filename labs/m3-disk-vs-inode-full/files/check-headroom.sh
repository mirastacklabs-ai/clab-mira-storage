#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-headroom: the smallest share of free inodes or free blocks over both volumes, in percent.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh

check() {
	volumes_ok || return 1
	min=100
	while read -r mnt _; do
		# shellcheck disable=SC2046
		set -- $(df --output=ipcent,pcent "$mnt" | tail -n1 | tr -d '%')
		[ "$#" = 2 ] || return 1
		for used in "$@"; do
			case $used in
			'' | *[!0-9]*) echo "no usage figures for $mnt" >&2; return 1 ;;
			esac
			free=$((100 - used))
			[ "$free" -ge "$min" ] || min=$free
		done
	done <"$T/vols"
	printf 'headroom_pct=%s' "$min"
}

check || printf 'headroom_pct=NA'
