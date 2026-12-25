#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m7
mkdir -p /root/results /run/mira /srv/raid "$t"

die() {
	echo "start: $*"
	cat /proc/mdstat
	ms_list
	exit 1
}

# wait N CMD...: run CMD every 0.5 s until it succeeds, at most N seconds
wait_for() {
	n=$(($1 * 2))
	shift
	while ! "$@"; do
		n=$((n - 1))
		[ "$n" -gt 0 ] || return 1
		sleep 0.5
	done
}

# idle MD; dropped MD MEMBER
idle() { [ "$(cat "/sys/block/$1/md/sync_action")" = idle ]; }
dropped() { [ "$(cat "/sys/block/$1/md/degraded")" = 1 ] && grep -q faulty "/sys/block/$1/md/dev-$2/state"; }

if [ ! -f "$t/writer_pid" ]; then
	leg0=$(ms_disk leg0 128)
	leg1=$(ms_disk leg1 128)
	md=$(ms_md r1 1 "$leg0" "$leg1")
	m=$(ms_sysname "$md")
	k=$(ms_sysname "$leg1")
	wait_for 60 idle "$m" || die "the array did not become idle"

	mkfs.ext4 -q -L raid -E lazy_itable_init=0,lazy_journal_init=0 "/dev/$m"
	mount "/dev/$m" /srv/raid
	i=1
	while [ "$i" -le 32 ]; do
		dd if=/dev/urandom of="/srv/raid/file$i" bs=64k count=8 status=none
		i=$((i + 1))
	done
	(cd /srv/raid && sha256sum file*) >"$t/files.sum"
	sync -f /srv/raid

	ms_retable leg1 "0 $(blockdev --getsz "$leg1") error" >/dev/null
	dd if=/dev/urandom of=/srv/raid/trigger bs=64k count=16 status=none
	sync -f /srv/raid
	wait_for 20 dropped "$m" "$k" || die "the array did not reach the expected state"

	install -m 755 /opt/lab/m7-writer /usr/local/bin/m7-writer
	: >/srv/raid/journal
	setsid -f /usr/local/bin/m7-writer </dev/null >>/var/log/m7-writer.log 2>&1
	wait_for 10 test -s /srv/raid/journal || die "nothing was written to the journal"

	mdadm --detail --export "/dev/$m" | sed -n 's/^MD_UUID=//p' >"$t/md_uuid"
	# identities of the two disks as they are now: a later device never gets the same sequence number
	cat "/sys/block/$(ms_sysname "$leg0")/diskseq" >"$t/leg0_seq"
	cat "/sys/block/$k/diskseq" >"$t/leg1_seq"
	cat "/sys/block/$(ms_sysname "$(_ms_loopof "$(ms_dir)/leg1-l.img")")/diskseq" >"$t/leg1_loop_seq"
	for n in "$leg1" "${leg1##*/}" "/dev/$k" "$k"; do printf '%s' "$n" | sha256sum | cut -d' ' -f1; done >"$t/leg1_refs"
	findmnt -rn -o ID -T /srv/raid/journal >"$t/mount_id"
	dumpe2fs -h "/dev/$m" 2>/dev/null | sed -n 's/^Mount count: *//p' >"$t/mount_count"
	pgrep -f '^/bin/sh /usr/local/bin/m7-writer$' | head -n1 >"$t/writer_pid"
	chmod 0400 "$t"/*
fi

touch /run/mira/ready
