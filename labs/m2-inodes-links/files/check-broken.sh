#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m2-broken.txt
a=/srv/app

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(findmnt -rn -o MAJ:MIN --mountpoint "$a" | tail -n1)" = "$disk" ] ||
		{ echo "$a is not the lab disk" >&2; return 1; }
	got=$(tr -d '\r' <"$f" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/*$||; /^$/d' | LC_ALL=C sort -u)
	want=$(printf '%s\n' "$a/current" "$a/logs" "$a/releases/v1.4.2/conf/secrets.conf" | LC_ALL=C sort)
	[ "$got" = "$want" ] || { echo "the saved list is not the set of broken links" >&2; return 1; }
	for p in $want; do
		[ -L "$p" ] || { echo "$p is not a symlink any more" >&2; return 1; }
	done
}

if check; then printf 'broken_ok=1'; else printf 'broken_ok=0'; fi
