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

# volume NAME DEV DIR INODES: an ext4 filesystem on DEV, mounted on DIR, holding the app's jobs.
volume() {
	if ! mountpoint -q "$3" || [ "$(stat -c '%Hd:%Ld' "$3")" != "$(ms_majmin "$2")" ]; then
		mkfs.ext4 -q -F -N "$4" -L "$1" "$2"
		mount "$2" "$3"
	fi
	# the number of block groups it was made with
	[ -f "$t/groups-$1" ] || dumpe2fs -h "$2" 2>/dev/null |
		awk -F: '/^Inode count/ {n = $2} /^Inodes per group/ {per = $2} END {print n / per}' >"$t/groups-$1"
	mkdir -p "$3/queue" "$3/incoming"
	n=1
	while [ "$n" -le 20 ]; do
		[ -s "$3/queue/job-$n" ] || head -c 4096 /dev/urandom >"$3/queue/job-$n"
		n=$((n + 1))
	done
	printf '%s %s %s %s\n' "$3" "$2" "$(ms_majmin "$2")" "$(blkid -p -s UUID -o value "$2")" >>"$t/vols"
}

# a random number from 0 to 255
roll() { od -An -N1 -tu1 /dev/urandom | tr -d ' '; }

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
	# never rewrite a file that is there: that would free its blocks first
	while [ -e "$1/old/export-$n.tar" ]; do
		n=$((n + 1))
	done
	while dd if=/dev/zero of="$1/old/export-$n.tar" bs=1M count=8 status=none 2>/dev/null; do
		n=$((n + 1))
	done
	sync -f "$1"
	# the last few blocks, one small file each
	n=$((n + 1))
	last=$((n + 64))
	while [ "$n" -lt "$last" ] && dd if=/dev/zero of="$1/old/export-$n.tar" bs=1k count=1 status=none 2>/dev/null; do
		sync -f "$1"
		n=$((n + 1))
	done
	sync -f "$1"
}

if [ ! -f "$t/done" ]; then
	rm -f "$t/vols"
	spool_dev=$(ms_disk spool 64)
	cache_dev=$(ms_disk cache 64)
	if [ ! -f "$t/pick" ]; then
		if [ $(($(roll) % 2)) = 0 ]; then ms_majmin "$spool_dev"; else ms_majmin "$cache_dev"; fi >"$t/pick"
	fi
	pick=$(cat "$t/pick")

	# inodes DEV: the inode count to make its filesystem with
	inodes() {
		if [ "$(ms_majmin "$1")" != "$pick" ]; then
			echo 1024
		else
			case $(($(roll) % 3)) in
			0) echo 1024 ;;
			1) echo 1536 ;;
			*) echo 2048 ;;
			esac
		fi
	}

	volume spool "$spool_dev" "$spool" "$(inodes "$spool_dev")"
	volume cache "$cache_dev" "$cache" "$(inodes "$cache_dev")"
	sync -f "$spool"
	sync -f "$cache"
	# recorded once: a later run must not take whatever is there by then
	if [ ! -f "$t/queue.sum" ]; then
		for f in "$spool"/queue/* "$cache"/queue/*; do
			printf '%s %s %s\n' "$f" "$(stat -c '%i %W' "$f")" "$(sha256sum <"$f" | cut -d' ' -f1)"
		done >"$t/queue.sum.tmp"
		mv "$t/queue.sum.tmp" "$t/queue.sum"
	fi

	if [ "$(ms_majmin "$spool_dev")" = "$pick" ]; then
		a=$spool b=$cache
	else
		a=$cache b=$spool
	fi
	fill_a "$a"
	fill_b "$b"
	chmod 0400 "$t/vols" "$t/pick" "$t/queue.sum" "$t"/groups-*
	touch "$t/done"
fi

install -m 0755 /opt/lab/m3-writer /usr/local/bin/m3-writer
pgrep -f '^/bin/sh /usr/local/bin/m3-writer$' >/dev/null ||
	setsid -f /usr/local/bin/m3-writer </dev/null >>/var/log/m3-writer.log 2>&1

touch /run/mira/ready
