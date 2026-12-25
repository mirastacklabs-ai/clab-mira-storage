#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m2-broken.txt
a=/srv/app
t=/run/mira-storage/m2

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(stat -c '%Hd:%Ld' "$a")" = "$disk" ] ||
		{ echo "$a is not the lab disk" >&2; return 1; }
	got=$(tr -d '\r' <"$f" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/*$||; /^$/d' | LC_ALL=C sort -u)
	want=$(while read -r p to; do
		case $p in
		"$a/current" | "$a/logs") echo "$p" ;;
		*/conf/*) case $to in /*) ;; *) echo "$p" ;; esac ;;
		esac
	done <"$t/links" | LC_ALL=C sort)
	if [ -z "$want" ] || [ "$got" != "$want" ]; then
		echo "the saved list is not the set of broken links" >&2
		return 1
	fi
	for p in $want; do
		[ -L "$p" ] || { echo "$p is not a symlink any more" >&2; return 1; }
		[ "$(stat -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p is not on the lab disk" >&2; return 1; }
		to=$(sed -n "s|^$p ||p" "$t/links")
		[ "$(readlink "$p")" = "$to" ] || realpath -e "$p" >/dev/null 2>&1 ||
			{ echo "$p holds another target and does not resolve" >&2; return 1; }
	done
}

if check; then printf 'broken_ok=1'; else printf 'broken_ok=0'; fi
