#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
a=/srv/app
sec=$a/releases/v1.4.2/conf/secrets.conf

check() {
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(findmnt -rn -o MAJ:MIN --mountpoint "$a" | tail -n1)" = "$disk" ] ||
		{ echo "$a is not the lab disk" >&2; return 1; }
	left=$(find "$a" -xtype l) || return 1
	[ -z "$left" ] || { echo "links that do not resolve: $left" >&2; return 1; }
	for p in "$a/current" "$a/logs" "$sec"; do
		[ -L "$p" ] || { echo "$p is not a symlink" >&2; return 1; }
		realpath -e "$p" >/dev/null || { echo "$p does not resolve" >&2; return 1; }
	done
	[ "$(realpath -e "$a/current")" = "$a/releases/v1.4.2" ] ||
		{ echo "current does not lead to the newest release" >&2; return 1; }
	[ "$(realpath -e "$sec")" = "$a/shared/secrets.conf" ] ||
		{ echo "secrets.conf does not lead to the shared file" >&2; return 1; }
	for p in "$a/current" "$sec"; do
		[ "$(stat -L -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p leads off the lab disk" >&2; return 1; }
	done
	[ -d "$a/logs" ] || { echo "logs does not lead to a directory" >&2; return 1; }
}

if check; then printf 'links_ok=1'; else printf 'links_ok=0'; fi
