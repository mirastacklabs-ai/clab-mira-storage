#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# check-await.sh MOUNT: average write wait of the device mounted on MOUNT.
# Three intervals of 10 synced 4 KiB direct writes; per interval the kernel's write and flush ticks over the write and
# flush requests (/sys/dev/block/<maj:min>/stat). Prints w_await_ms=<lowest>, or NA; each interval goes to stderr.
set -u

na() {
	echo "$*" >&2
	printf 'w_await_ms=NA'
	exit 0
}

mnt=${1:-}
[ -n "$mnt" ] || na "usage: check-await.sh MOUNT"
# the device the path is really on; a mount table lookup can name a mount that something else now covers
dev=$(stat -c '%Hd:%Ld' "$mnt") || na "no such directory: $mnt"
stat=/sys/dev/block/$dev/stat
[ -r "$stat" ] || na "$mnt is not on a block device"

probe=$mnt/.await-probe
rm -f "$probe"
trap 'rm -f "$probe"' EXIT
trap 'exit 1' HUP INT TERM

# requests and milliseconds, writes plus flushes
snap() { awk '{print $5 + $16, $8 + $17}' "$stat"; }

best=
for i in 1 2 3; do
	a=$(snap)
	dd if=/dev/zero of="$probe" bs=4k count=10 oflag=direct,dsync conv=notrunc 2>/dev/null || na "write to $probe failed"
	b=$(snap)
	v=$(echo "$a $b" | awk '{n = $3 - $1; if (n < 5) print "NA"; else printf "%.2f", ($4 - $2) / n}')
	echo "$a $b" | awk -v i="$i" -v v="$v" '{printf "interval %d: requests=%d ms=%d w_await_ms=%s\n", i, $3 - $1, $4 - $2, v}' >&2
	[ "$v" != NA ] || na "under 5 writes in interval $i"
	best=$(echo "$v ${best:-$v}" | awk '{printf "%.2f", ($1 < $2 ? $1 : $2)}')
done
printf 'w_await_ms=%s' "$best"
