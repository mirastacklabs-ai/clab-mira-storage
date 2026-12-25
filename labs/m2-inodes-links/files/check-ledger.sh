#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
a=/srv/app
s=$a/shared/ledger
r=$a/releases/v1.4.2/data/ledger
bin=/usr/local/bin/m2-app

last_seq() { sed -n 's/^seq=\([0-9]*\)$/\1/p' "$s" | tail -n 1; }

check() {
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	for p in "$s" "$r"; do
		if [ -L "$p" ] || [ ! -f "$p" ]; then echo "$p is not a regular file" >&2; return 1; fi
		[ "$(stat -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p is not on the lab disk" >&2; return 1; }
	done
	ino=$(stat -c %i "$s")
	[ "$(stat -c %i "$r")" = "$ino" ] || { echo "the two names are different inodes" >&2; return 1; }
	[ "$(stat -c %h "$s")" -ge 2 ] || { echo "link count is under 2" >&2; return 1; }
	# the surviving file is the one that was there first, not a copy
	born=$(stat -c %.9W "$s")
	ref=$(stat -c %.9W "$a/shared/secrets.conf")
	if [ "$ino" != "$(cat /run/mira-storage/m2/ledger_ino)" ] ||
		! awk -v f="$born" -v m="$ref" 'BEGIN {exit !(f + 0 > 0 && f + 0 < m + 0)}'; then
		echo "this is not the file that held the newer lines" >&2
		return 1
	fi
	[ "$(grep -c '^seq=' "$s")" -ge 60 ] || { echo "lines are missing" >&2; return 1; }
	[ "$(stat -L -c %i "$a/current/data/ledger" 2>/dev/null)" = "$ino" ] ||
		{ echo "the app's ledger is another file" >&2; return 1; }
	pgrep -f "$bin" >/dev/null || { echo "m2-app is not running" >&2; return 1; }
	q1=$(last_seq)
	sleep 2.2
	q2=$(last_seq)
	[ "${q2:-0}" -gt "${q1:-0}" ] || { echo "no new lines appear under $s" >&2; return 1; }
}

if check; then printf 'ledger_ok=1'; else printf 'ledger_ok=0'; fi
