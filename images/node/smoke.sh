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
# disk new: the same healthy disk again, never a faulted one or another size
e=$(mira-storage disk new twice 16)
[ "$(mira-storage disk new twice 16)" = "$e" ]
if mira-storage disk new twice 32; then exit 1; fi
ms_retable twice "0 $(blockdev --getsz "$e") error" >/dev/null
if mira-storage disk new twice 16; then exit 1; fi
mira-storage list | grep twice | grep -q ' - '
mira-storage disk rm twice
absent
# loop8 and up: losetup -f says "(lost)" while the node has no /dev node for the loop yet
losetup() {
	if [ "$*" = -f ]; then printf '%s (lost)\n' "$(command losetup -f)"; else command losetup "$@"; fi
}
ms_disk lost 8 >/dev/null
unset -f losetup
# teardown with a filesystem or an array in use says so, fails, and leaves both working
mkfs.ext4 -q "$md"
mkdir -p /mnt/md
mount "$md" /mnt/md
# another process: nothing is unmounted
sleep 60 >/mnt/md/busy &
user=$!
if out=$(ms_teardown); then exit 1; fi
printf '%s\n' "$out" | grep -q "^teardown could not unmount /mnt/md: in use by $user/sleep\\."
findmnt -rn /mnt/md >/dev/null
findmnt -rn /mnt/smoke >/dev/null
kill "$user"
wait "$user" || :
# this shell: the plain umount fails, and is not made lazy
exec 3>/mnt/md/busy
if out=$(ms_teardown); then exit 1; fi
printf '%s\n' "$out" | grep -q '^teardown could not unmount /mnt/md: in use by '
findmnt -rn /mnt/md >/dev/null
echo still-writable >&3
exec 3>&-
# the array itself, not mounted
umount /mnt/md
exec 3<"$md"
if out=$(ms_teardown); then exit 1; fi
printf '%s\n' "$out" | grep -q '^teardown could not stop /dev/md'
[ "$(ms_target r1a)" = linear ]
exec 3<&-
trap - EXIT
ms_teardown
echo "smoke OK"
