#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-data: the same mount of the same array, the files unchanged on disk, new records still arriving.
# shellcheck source=labs/m7-raid/files/array.sh
. /opt/lab/array.sh

# the writer started with the lab, not stopped
writer_runs() {
	pid=$(cat "$t/pid")
	[ "$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)" = "/bin/sh /usr/local/bin/m7-writer " ] || return 1
	case $(awk '/^State:/ {print $2}' "/proc/$pid/status") in T | t | Z | X | '') return 1 ;; esac
}

check() {
	array_ok || return 1
	dev=$(cat "/sys/block/$m/dev")
	writer_runs || { echo "the writer service is not running" >&2; return 1; }
	# where the path really leads, and whether that is still the mount the writer opened its journal on
	gone="/srv/raid is not the mount that was there at the start"
	[ "$(stat -c '%Hd:%Ld' /srv/raid/journal)" = "$dev" ] || { echo "$gone" >&2; return 1; }
	exec 4</srv/raid/journal
	[ "$(awk '/^mnt_id:/ {print $2}' "/proc/$$/fdinfo/4")" = "$(awk '/^mnt_id:/ {print $2}' "/proc/$pid/fdinfo/3")" ] ||
		{ echo "$gone" >&2; return 1; }
	exec 4<&-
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
