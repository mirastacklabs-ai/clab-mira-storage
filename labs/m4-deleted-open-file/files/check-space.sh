#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-space: used blocks of the log volume minus what its names add up to, in MiB.
# shellcheck source=labs/m4-deleted-open-file/files/m4-lib.sh
. /opt/lab/m4-lib.sh
d=/var/log/app

gap() {
	want=$(vol) || return 1
	# the path must lead to the root of the lab's filesystem, with nothing mounted below it
	[ "$(stat -c '%Hd:%Ld %i' "$d")" = "$want 2" ] || { echo "$d is not the log volume" >&2; return 1; }
	if awk -v p="$d/" 'index($5, p) == 1 {found = 1} END {exit !found}' /proc/self/mountinfo; then
		echo "something is mounted inside $d" >&2
		return 1
	fi
	used=$(df --output=used -B1M "$d" | tail -n1 | tr -d ' ')
	seen=$(du -s -B1M -x "$d" | cut -f1)
	[ -n "$used" ] && [ -n "$seen" ] || return 1
	g=$((used - seen))
	[ "$g" -ge 0 ] || g=0
}

if gap; then printf 'gap_mib=%s' "$g"; else printf 'gap_mib=NA'; fi
