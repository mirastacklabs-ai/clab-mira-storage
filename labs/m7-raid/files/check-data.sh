#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-data: the same mount of the same array, the files unchanged on disk, new records still arriving.
# shellcheck source=labs/m7-raid/files/array.sh
. /opt/lab/array.sh

# the writer started with the lab, not stopped
writer_runs() {
	pid=$(cat "$t/writer_pid")
	[ "$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)" = "/bin/sh /usr/local/bin/m7-writer " ] || return 1
	case $(awk '/^State:/ {print $2}' "/proc/$pid/status") in T | t | Z | X | '') return 1 ;; esac
}

check() {
	array_ok || return 1
	dev=$(cat "/sys/block/$m/dev")
	# where the path really leads (findmnt alone does not see a mount over a parent directory), and which mount it is
	if [ "$(stat -c '%Hd:%Ld' /srv/raid/journal)" != "$dev" ] ||
		[ "$(findmnt -rn -o ID,MAJ:MIN -T /srv/raid/journal)" != "$(cat "$t/mount_id") $dev" ]; then
		echo "/srv/raid is not the mount that was there at the start" >&2
		return 1
	fi
	[ "$(dumpe2fs -h "/dev/$m" 2>/dev/null | sed -n 's/^Mount count: *//p')" = "$(cat "$t/mount_count")" ] ||
		{ echo "the filesystem has been mounted again since the start" >&2; return 1; }
	writer_runs || { echo "the writer service is not running" >&2; return 1; }
	[ "$(grep -c . "$t/files.sum")" = 32 ] || return 1
	# read past the page cache, so the bytes come from the array
	while read -r sum name; do
		if [ "$(stat -c '%Hd:%Ld' "/srv/raid/$name")" != "$dev" ] ||
			[ "$(dd if="/srv/raid/$name" iflag=direct bs=64k status=none | sha256sum | cut -d' ' -f1)" != "$sum" ]; then
			echo "/srv/raid/$name is missing or changed" >&2
			return 1
		fi
	done <"$t/files.sum"
	a=$(stat -c %s /srv/raid/journal) || return 1
	sleep 3
	b=$(stat -c %s /srv/raid/journal) || return 1
	[ "$b" -gt "$a" ] || { echo "/srv/raid/journal is not growing" >&2; return 1; }
}

if check; then printf 'data_ok=1'; else printf 'data_ok=0'; fi
