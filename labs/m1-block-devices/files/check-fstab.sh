#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t3-fstab: an fstab line by UUID or LABEL mounts the lab disk on /srv/data by itself.
want=$(cat /run/mira-storage/m1/majmin)

check() {
	line=$(findmnt --fstab -rn -o SOURCE,FSTYPE --mountpoint /srv/data | tail -n1)
	[ -n "$line" ] || { echo "no fstab line for /srv/data" >&2; return 1; }
	spec=${line% *}
	[ "${line##* }" = ext4 ] || { echo "the fstab type is not ext4" >&2; return 1; }
	name=$(cat "/sys/dev/block/$want/dm/name") || return 1
	case $spec in
	UUID=*) tag=UUID ;;
	LABEL=*) tag=LABEL ;;
	*) echo "the fstab line names a device path, not UUID= or LABEL=" >&2; return 1 ;;
	esac
	[ "${spec#*=}" = "$(blkid -p -s "$tag" -o value "/dev/mapper/$name")" ] ||
		{ echo "$spec does not name the new disk" >&2; return 1; }
	# a remount from fstab alone, in a private mount namespace: the learner's mounts are not touched
	# shellcheck disable=SC2016
	unshare -m sh -c '
		! mountpoint -q /srv/data || umount /srv/data || exit 1
		mount /srv/data || exit 1
		test "$(findmnt -rn -o MAJ:MIN --mountpoint /srv/data | tail -n1)" = "$1" || exit 1
		test -f /srv/data/ready
	' remount "$want" >&2 || { echo "umount, mount /srv/data, ready file: failed" >&2; return 1; }
}

if check; then printf 'remount_ok=1'; else printf 'remount_ok=0'; fi
