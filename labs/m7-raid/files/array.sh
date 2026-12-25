#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by the checks: the values recorded at start and the array they belong to.
t=/run/mira-storage/m7

# Sets m to the kernel name of the running array that carries the UUID recorded at start.
array_ok() {
	for p in /sys/block/md*/md; do
		m=${p%/md}
		m=${m##*/}
		[ -b "/dev/$m" ] || continue
		[ "$(mdadm --detail --export "/dev/$m" 2>/dev/null | sed -n 's/^MD_UUID=//p')" != "$(cat "$t/md_uuid")" ] || return 0
	done
	echo "the array of this node is gone" >&2
	return 1
}
