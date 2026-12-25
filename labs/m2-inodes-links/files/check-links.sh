#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
a=/srv/app

on_disk() { [ "$(stat -L -c '%Hd:%Ld' "$1" 2>/dev/null)" = "$disk" ]; }

check() {
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(stat -c '%Hd:%Ld' "$a")" = "$disk" ] || { echo "$a is not the lab disk" >&2; return 1; }
	new=$a/releases/$(cat /run/mira-storage/m2/ver)
	left=$(find "$a" -xtype l) || return 1
	[ -z "$left" ] || { echo "links that do not resolve: $left" >&2; return 1; }
	for p in "$a/current" "$a/logs"; do
		[ -L "$p" ] || { echo "$p is not a symlink" >&2; return 1; }
		[ "$(stat -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p is not on the lab disk" >&2; return 1; }
	done
	if [ "$(realpath -e "$a/current")" != "$new" ] || ! on_disk "$a/current"; then
		echo "current does not lead to the newest release" >&2
		return 1
	fi
	for c in db secrets mail; do
		p=$new/conf/$c.conf
		[ -L "$p" ] || { echo "$p is not a symlink" >&2; return 1; }
		if [ "$(realpath -e "$p")" != "$a/shared/$c.conf" ] || ! on_disk "$p"; then
			echo "$c.conf does not lead to the shared file" >&2
			return 1
		fi
	done
	[ -d "$a/logs" ] || { echo "logs does not lead to a directory" >&2; return 1; }
}

if check; then printf 'links_ok=1'; else printf 'links_ok=0'; fi
