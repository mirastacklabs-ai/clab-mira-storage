#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m5
mkdir -p /root/results /run/mira /run/m5 /srv/db /srv/cache "$t"

mkdir -p /root/m5-slow-io-src
cp -r /opt/lab/src/. /root/m5-slow-io-src/
make -s -f /usr/local/share/mira-storage/app.mk -C /root/m5-slow-io-src install

db=$(ms_disk db 256)
cache=$(ms_disk cache 256)

# DEV DIR: a filesystem on DEV, mounted on DIR, unless something is mounted there already
volume() {
	findmnt -rn --mountpoint "$2" >/dev/null && return 0
	# no lazy initialisation: nothing but the lab's programs writes to these volumes later
	blkid -p "$1" >/dev/null 2>&1 || mkfs.ext4 -q -E lazy_itable_init=0,lazy_journal_init=0 "$1"
	mount "$1" "$2"
}
volume "$db" /srv/db
volume "$cache" /srv/cache

if [ ! -f "$t/table.sum" ]; then
	# 16 MiB of rows, then 16 MiB of already allocated space for new ones
	dd if=/dev/urandom of=/srv/db/table.dat bs=1M count=16 status=none
	dd if=/dev/zero of=/srv/db/table.dat bs=1M seek=16 count=16 conv=notrunc status=none
	sync -f /srv/db

	case $(($(od -An -N1 -tu1 /dev/urandom) % 3)) in
	0) ms=70 ;;
	1) ms=110 ;;
	*) ms=160 ;;
	esac
	loop=$(ms_backing db)
	size=$(blockdev --getsz "$db")
	ms_retable db "0 $size delay $loop 0 $ms $loop 0 $ms $loop 0 $ms" >/dev/null

	ms_majmin "$db" >"$t/db_majmin"
	printf '%s\n' "$loop" >"$t/db_loop_majmin"
	ms_majmin "$cache" >"$t/cache_majmin"
	printf '%s\n' "$((ms * 1000))" >"$t/p1"
	blkid -p -s UUID -o value "$db" >"$t/db_uuid"
	sum=$(head -c 16777216 /srv/db/table.dat | sha256sum)
	printf '%s\n' "${sum%% *}" >"$t/table.sum"
	chmod 0400 "$t/db_majmin" "$t/db_loop_majmin" "$t/cache_majmin" "$t/p1" "$t/db_uuid" "$t/table.sum"
fi

pgrep -x m5-db >/dev/null ||
	setsid -f m5-db --dir /srv/db --stat /run/m5/db.stat </dev/null >>/var/log/m5-db.log 2>&1
pgrep -x fio >/dev/null ||
	setsid -f fio --name=cache --filename=/srv/cache/stream --size=64M --rw=write --bs=1M --rate=2M \
		--time_based --runtime=86400 --direct=1 </dev/null >/dev/null 2>&1

touch /run/mira/ready
