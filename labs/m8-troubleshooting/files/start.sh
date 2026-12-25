#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m8
l=/var/log/db
mkdir -p /root/results /run/mira /run/m8 /srv/db /srv/wal "$l" "$t"

started() { awk '{print $22}' "/proc/$1/stat"; }

# DEV DIR [mkfs options]: a filesystem on DEV, mounted on DIR
volume() {
	dev=$1
	dir=$2
	shift 2
	findmnt -rn --mountpoint "$dir" >/dev/null && return 0
	# no lazy initialisation: nothing but the lab's programs writes to these volumes later
	blkid -p "$dev" >/dev/null 2>&1 || mkfs.ext4 -q "$@" -E lazy_itable_init=0,lazy_journal_init=0 "$dev"
	mount "$dev" "$dir"
}

if [ ! -f "$t/ready" ]; then
	rm -rf /root/m8-troubleshooting-src
	cp -r /opt/lab/src /root/m8-troubleshooting-src
	make -s -f /usr/local/share/mira-storage/app.mk -C /root/m8-troubleshooting-src install
	install -m 755 /opt/lab/m4-rotate /usr/local/bin/m4-rotate

	db=$(ms_disk db 256)
	wal=$(ms_disk wal 64)
	logs=$(ms_disk logs 128)
	volume "$db" /srv/db
	volume "$wal" /srv/wal
	volume "$logs" "$l" -m 0
	ms_majmin "$db" >"$t/db_majmin"
	ms_backing db >"$t/db_loop_majmin"
	ms_majmin "$wal" >"$t/wal_majmin"
	ms_majmin "$logs" >"$t/logs_majmin"

	# 16 MiB of rows, then 16 MiB of already allocated space for new ones
	dd if=/dev/urandom of=/srv/db/table.dat bs=1M count=16 status=none
	dd if=/dev/zero of=/srv/db/table.dat bs=1M seek=16 count=16 conv=notrunc status=none
	sync -f /srv/db
	sum=$(head -c 16777216 /srv/db/table.dat | sha256sum)
	printf '%s\n' "${sum%% *}" >"$t/table.sum"

	# journal segments until one more does not fit; the first two thirds are in the backup
	n=0
	while :; do
		f=$(printf '/srv/wal/wal-%08d.seg' $((n + 1)))
		dd if=/dev/urandom of="$f" bs=1M count=1 status=none 2>/dev/null || {
			rm -f "$f"
			break
		}
		n=$((n + 1))
		[ "$n" -lt 100 ] || { echo "the journal volume did not fill" >&2; exit 1; }
	done
	arch=$((n * 2 / 3))
	printf '%s\n' "$arch" >/srv/wal/ARCHIVED 2>/dev/null || {
		# no block left for the list: drop the newest segment
		rm -f "$f" "$(printf '/srv/wal/wal-%08d.seg' "$n")"
		n=$((n - 1))
		arch=$((n * 2 / 3))
		printf '%s\n' "$arch" >/srv/wal/ARCHIVED
	}
	sync -f /srv/wal
	printf '%s\n' "$arch" >"$t/archived"
	printf '%s\n' "$n" >"$t/last_seq"
	i=$arch
	: >"$t/unarchived.sum"
	while [ "$i" -lt "$n" ]; do
		i=$((i + 1))
		(cd /srv/wal && sha256sum "$(printf 'wal-%08d.seg' "$i")") >>"$t/unarchived.sum"
	done

	# the shipper starts with most of the volume used; its log is rotated while there is still room to compress it,
	# and its own writing then fills the rest
	free=$(df --output=avail -k "$l" | tail -n1 | tr -d ' ')
	fill=$(((free - 1024) / 1024))
	setsid -f m4-svc --log "$l/app.log" --pidfile "$l/m4-svc.pid" --prefill "$fill" --rate 16 \
		</dev/null >>/var/log/m4-svc.log 2>&1
	i=0
	until [ -s "$l/m4-svc.pid" ] && [ "$(stat -c %s "$l/app.log")" -ge $((fill * 1048576)) ]; do
		i=$((i + 1))
		[ "$i" -le 150 ] || { echo "m4-svc did not start" >&2; cat /var/log/m4-svc.log >&2; exit 1; }
		sleep 0.2
	done
	pid=$(cat "$l/m4-svc.pid")
	printf '%s\n' "$pid" >"$t/svc_pid"
	started "$pid" >"$t/svc_starttime"
	sh /usr/local/bin/m4-rotate "$l"
	echo "free after rotation: $(df --output=avail -k "$l" | tail -n1 | tr -d ' ') KiB" >>/var/log/m4-svc.log
	i=0
	until grep -q 'No space left' /var/log/m4-svc.log; do
		i=$((i + 1))
		[ "$i" -le 600 ] || { echo "the log volume did not fill" >&2; df -k "$l" >&2; exit 1; }
		sleep 0.5
	done
	sync -f "$l"

	loop=$(cat "$t/db_loop_majmin")
	size=$(blockdev --getsz "$db")
	ms=100
	ms_retable db "0 $size delay $loop 0 $ms $loop 0 $ms $loop 0 $ms" >/dev/null

	setsid -f m8-db --data /srv/db --wal /srv/wal --log "$l/db.log" --stat /run/m8/db.stat \
		</dev/null >>/var/log/m8-db.log 2>&1
	setsid -f sh /opt/lab/m8-slo.sh </dev/null >>/var/log/m8-slo.log 2>&1
	i=0
	until pid=$(pgrep -o -x m8-db) && mon=$(pgrep -o -f '^sh /opt/lab/m8-slo\.sh') && [ -s /run/m8/slo ]; do
		i=$((i + 1))
		[ "$i" -le 100 ] || { echo "the database or the monitor did not start" >&2; cat /var/log/m8-*.log >&2; exit 1; }
		sleep 0.2
	done
	printf '%s\n' "$pid" >"$t/db_pid"
	started "$pid" >"$t/db_starttime"
	printf '%s\n' "$mon" >"$t/slo_pid"
	started "$mon" >"$t/slo_starttime"
	chmod 0400 "$t"/*
	: >"$t/ready"
fi

touch /run/mira/ready
