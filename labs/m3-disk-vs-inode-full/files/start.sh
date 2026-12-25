#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m3
spool=/var/spool/app
cache=/var/lib/app/cache
mkdir -p /root/results /run/mira /run/m3 "$spool" "$cache" "$t"

# volume NAME DIR: a new 64 MiB disk with an ext4 filesystem, mounted, holding the app's jobs.
volume() {
	dev=$(ms_disk "$1" 64)
	mkfs.ext4 -q -F -N 1024 -L "$1" "$dev"
	mount "$dev" "$2"
	mkdir -p "$2/queue" "$2/incoming"
	n=1
	while [ "$n" -le 20 ]; do
		head -c 4096 /dev/urandom >"$2/queue/job-$n"
		n=$((n + 1))
	done
	printf '%s %s %s %s\n' "$2" "$dev" "$(ms_majmin "$dev")" "$(blkid -p -s UUID -o value "$dev")" >>"$t/vols"
}

fill_a() {
	mkdir -p "$1/sessions"
	n=1
	while touch "$1/sessions/sess-$n" 2>/dev/null; do
		n=$((n + 1))
	done
}

fill_b() {
	mkdir -p "$1/old"
	n=1
	while dd if=/dev/zero of="$1/old/export-$n.tar" bs=1M count=8 status=none 2>/dev/null; do
		n=$((n + 1))
	done
	sync -f "$1"
	# the last few blocks, one small file each
	n=$((n + 1))
	while dd if=/dev/zero of="$1/old/export-$n.tar" bs=1k count=1 status=none 2>/dev/null; do
		sync -f "$1"
		n=$((n + 1))
	done
	sync -f "$1"
}

if [ ! -f "$t/done" ]; then
	rm -f "$t/vols" "$t/cause" "$t/queue.sum"
	volume spool "$spool"
	volume cache "$cache"
	sync -f "$spool"
	sync -f "$cache"
	for f in "$spool"/queue/* "$cache"/queue/*; do
		printf '%s %s %s\n' "$f" "$(stat -c '%i %W' "$f")" "$(sha256sum <"$f" | cut -d' ' -f1)" >>"$t/queue.sum"
	done

	r=$(od -An -N1 -tu1 /dev/urandom | tr -d ' ')
	if [ $((r % 2)) = 0 ]; then
		a=$spool b=$cache
		printf '%s=inodes\n%s=blocks\n' "$spool" "$cache" >"$t/cause"
	else
		a=$cache b=$spool
		printf '%s=blocks\n%s=inodes\n' "$spool" "$cache" >"$t/cause"
	fi
	fill_a "$a"
	fill_b "$b"
	chmod 0400 "$t/vols" "$t/cause" "$t/queue.sum"
	touch "$t/done"
fi

install -m 0755 /opt/lab/m3-writer /usr/local/bin/m3-writer
pgrep -f '^/bin/sh /usr/local/bin/m3-writer$' >/dev/null ||
	setsid -f /usr/local/bin/m3-writer </dev/null >>/var/log/m3-writer.log 2>&1

touch /run/mira/ready
