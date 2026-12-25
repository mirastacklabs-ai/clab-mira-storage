#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Image smoke test (privileged container): the helper, loop, dm, ext4, mount, fio, a table swap, md, teardown.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
trap 'ms_teardown >&2' EXIT

[ "$(cat /proc/1/comm)" = tini ] || [ "$$" = 1 ]
d=$(ms_disk smoke 64)
[ "$(ms_target smoke)" = linear ]
mkfs.ext4 -q -L smoke "$d"
mkdir -p /mnt/smoke
mount "$d" /mnt/smoke
fio --name=smoke --directory=/mnt/smoke --size=4M --rw=write --bs=64k --fsync=1 --output-format=terse >/dev/null
ms_stat "$d"
umount /mnt/smoke
mount "$d" /mnt/smoke
[ "$(ms_retable smoke "0 $(blockdev --getsz "$d") delay $(ms_backing smoke) 0 5")" = delay ]
a=$(ms_disk r1a 32)
b=$(ms_disk r1b 32)
md=$(ms_md r1 1 "$a" "$b")
grep -q '^md.*raid1' /proc/mdstat
ms_list
ms_list | grep -q '^md '
ms_holders
[ -b "$md" ]
absent() { case $(ms_list) in *-gone*) return 1 ;; esac; }
# ms_rm: a mounted disk goes, a missing one is a no-op, the same name starts blank again
e=$(ms_disk gone 16)
mkfs.ext4 -q "$e"
mkdir -p /mnt/gone
mount "$e" /mnt/gone
[ "$(ms_rm gone)" = "rm gone left=0" ]
[ -z "$(findmnt -rn /mnt/gone)" ]
absent
[ "$(ms_rm gone)" = "rm gone left=0" ]
e=$(ms_disk gone 16)
[ -z "$(blkid -p -s TYPE -o value "$e")" ]
mira-storage disk rm gone
absent
# loop8 and up: losetup -f says "(lost)" while the node has no /dev node for the loop yet
losetup() {
	if [ "$*" = -f ]; then printf '%s (lost)\n' "$(command losetup -f)"; else command losetup "$@"; fi
}
ms_disk lost 8 >/dev/null
unset -f losetup
trap - EXIT
ms_teardown
echo "smoke OK"
