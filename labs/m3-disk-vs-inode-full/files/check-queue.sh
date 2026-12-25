#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-queue: the 40 job files are the ones that were there at the start, unchanged.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh

check() {
	volumes_ok || return 1
	n=0
	while read -r f inode born sum; do
		mnt=${f%/queue/*}
		majmin=$(awk -v m="$mnt" '$1 == m {print $3}' "$T/vols")
		{ [ -f "$f" ] && [ ! -L "$f" ]; } || { echo "$f is gone" >&2; return 1; }
		[ "$(stat -c '%Hd:%Ld %i %W' "$f")" = "$majmin $inode $born" ] || { echo "$f is not the original file" >&2; return 1; }
		[ "$(sha256sum <"$f" | cut -d' ' -f1)" = "$sum" ] || { echo "$f changed" >&2; return 1; }
		n=$((n + 1))
	done <"$T/queue.sum"
	[ "$n" = 40 ]
}

if check; then printf 'queue_ok=1'; else printf 'queue_ok=0'; fi
