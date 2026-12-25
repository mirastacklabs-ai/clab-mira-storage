#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by the checks: the values recorded at start and the array they belong to.
t=/run/mira-storage/m7

# UUID of array $m, from sysfs where the kernel has it.
array_uuid() {
	cat "/sys/block/$m/md/uuid" 2>/dev/null ||
		mdadm --detail --export "/dev/$m" | sed -n 's/^MD_UUID=//p'
}

# Sets m to the kernel name of the array assembled at start: same block device (sequence number) and same UUID.
# Other nodes' arrays are told apart through sysfs, without opening them.
array_ok() {
	for p in /sys/block/md*; do
		[ "$(cat "$p/diskseq" 2>/dev/null)" = "$(cat "$t/seq_m")" ] || continue
		m=${p##*/}
		[ -b "/dev/$m" ] && [ -d "$p/md" ] && [ "$(array_uuid 2>/dev/null)" = "$(cat "$t/id")" ] && return 0
	done
	echo "the array of this node is gone" >&2
	return 1
}
