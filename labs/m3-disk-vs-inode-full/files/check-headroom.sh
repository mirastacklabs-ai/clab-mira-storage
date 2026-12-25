#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-headroom: the smallest share of free inodes or free blocks over both volumes, in percent.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh

check() {
	volumes_ok || return 1
	min=100
	while read -r mnt _; do
		for used in $(df --output=ipcent,pcent "$mnt" | tail -n1 | tr -d '%'); do
			free=$((100 - used))
			[ "$free" -ge "$min" ] || min=$free
		done
	done <"$T/vols"
	printf 'headroom_pct=%s' "$min"
}

check || printf 'headroom_pct=NA'
