#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-space: used blocks of the log volume minus what its names add up to, in MiB.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
d=/var/log/app

gap() {
	want=$(ms_majmin "/dev/mapper/$(ms_id)-logs") || return 1
	got=$(findmnt -rn -o MAJ:MIN --mountpoint "$d" | tail -n1 | tr -d ' ')
	[ "$got" = "$want" ] || { echo "the log volume is not mounted on $d" >&2; return 1; }
	used=$(df --output=used -B1M "$d" | tail -n1 | tr -d ' ')
	seen=$(du -s -B1M -x "$d" | cut -f1)
	[ -n "$used" ] && [ -n "$seen" ] || return 1
	g=$((used - seen))
	[ "$g" -ge 0 ] || g=0
}

if gap; then printf 'gap_mib=%s' "$g"; else printf 'gap_mib=NA'; fi
