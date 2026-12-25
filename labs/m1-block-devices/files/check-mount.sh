#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-mounted: the lab disk, ext4, labelled appdata, is what is mounted on /srv/data.
want=$(cat /run/mira-storage/m1/majmin)

check() {
	# the last line is the mount on top
	got=$(findmnt -rn -o FSTYPE --mountpoint /srv/data | tail -n1)
	[ -n "$got" ] || { echo "nothing is mounted on /srv/data" >&2; return 1; }
	# the device the path itself reaches: a mount over a parent directory hides the disk
	[ "$(stat -c '%Hd:%Ld' /srv/data)" = "$want" ] || { echo "/srv/data does not reach the new disk" >&2; return 1; }
	[ "$got" = ext4 ] || { echo "/srv/data holds $got, not ext4" >&2; return 1; }
	name=$(cat "/sys/dev/block/$want/dm/name") || return 1
	[ "$(blkid -p -s LABEL -o value "/dev/mapper/$name")" = appdata ] || { echo "wrong label" >&2; return 1; }
}

if check; then printf 'mount_ok=1'; else printf 'mount_ok=0'; fi
