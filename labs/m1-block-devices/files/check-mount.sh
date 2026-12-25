#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-mounted: the lab disk, ext4, labelled appdata, is what is mounted on /srv/data.
want=$(cat /run/mira-storage/m1/majmin)

check() {
	# the last line is the mount on top
	got=$(findmnt -rn -o MAJ:MIN,FSTYPE --mountpoint /srv/data | tail -n1)
	[ -n "$got" ] || { echo "nothing is mounted on /srv/data" >&2; return 1; }
	[ "$got" = "$want ext4" ] || { echo "/srv/data holds '$got', not the new disk with ext4" >&2; return 1; }
	name=$(cat "/sys/dev/block/$want/dm/name") || return 1
	[ "$(blkid -p -s LABEL -o value "/dev/mapper/$name")" = appdata ] || { echo "wrong label" >&2; return 1; }
}

if check; then printf 'mount_ok=1'; else printf 'mount_ok=0'; fi
