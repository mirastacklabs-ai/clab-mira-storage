# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Shared by the checks.
T=/run/mira-storage/m3

# True when both mount points still hold the lab's own filesystems (device number and filesystem UUID).
volumes_ok() {
	[ -r "$T/vols" ] || return 1
	while read -r mnt dev majmin uuid; do
		# the last line is the mount on top
		[ "$(findmnt -rn -o MAJ:MIN --mountpoint "$mnt" | tail -n1)" = "$majmin" ] ||
			{ echo "$mnt is not the lab's volume" >&2; return 1; }
		[ "$(blkid -p -s UUID -o value "$dev")" = "$uuid" ] ||
			{ echo "the filesystem on $mnt was replaced" >&2; return 1; }
	done <"$T/vols"
}
