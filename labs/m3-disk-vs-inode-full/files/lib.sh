# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Shared by the checks.
T=/run/mira-storage/m3

# True when both mount points, as paths resolve now, are the lab's own filesystems (device number and UUID). A mount
# over a parent directory hides the lab's mount from a path without removing it from the mount table.
volumes_ok() {
	[ -r "$T/vols" ] || return 1
	while read -r mnt dev majmin uuid; do
		for p in "$mnt" "$mnt/queue" "$mnt/incoming"; do
			[ "$p" = "$mnt" ] || [ -e "$p" ] || continue
			[ "$(stat -c '%Hd:%Ld' "$p/.")" = "$majmin" ] || { echo "$p is not on the lab's volume" >&2; return 1; }
		done
		[ "$(blkid -p -s UUID -o value "$dev")" = "$uuid" ] ||
			{ echo "the filesystem on $mnt was replaced" >&2; return 1; }
	done <"$T/vols"
}
