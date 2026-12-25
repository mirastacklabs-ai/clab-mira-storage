#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m2-broken.txt
a=/srv/app
t=/run/mira-storage/m2

born() { stat -c %.9W "$1" 2>/dev/null || echo 0; }
# the link itself was made in the seconds after the filesystem
early() { awk -v f="$(born "$1")" -v m="$root" 'BEGIN {exit !(f + 0 >= m + 0 && f - m < 3)}'; }

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(stat -c '%Hd:%Ld' "$a")" = "$disk" ] ||
		{ echo "$a is not the lab disk" >&2; return 1; }
	root=$(born "$a")
	# the start records date from the first seconds of the filesystem
	for r in "$t/links" "$t/ver"; do
		awk -v f="$(stat -c %.9Z "$r")" -v m="$root" 'BEGIN {exit !(m + 0 > 0 && f + 0 >= m + 0 && f - m < 10)}' ||
			{ echo "$r is not as the lab start left it; run: mira lab reset" >&2; return 1; }
	done
	new=$a/releases/$(cat "$t/ver")
	got=$(tr -d '\r' <"$f" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/*$||; /^$/d' | LC_ALL=C sort -u)
	want=
	confs=0
	for p in "$a/current" "$a/logs" "$a/previous" "$new/conf/db.conf" "$new/conf/secrets.conf" "$new/conf/mail.conf"; do
		[ -L "$p" ] || { echo "$p is not a symlink any more" >&2; return 1; }
		[ "$(stat -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p is not on the lab disk" >&2; return 1; }
		to=$(sed -n "s|^$p ||p" "$t/links")
		if early "$p"; then
			[ "$(readlink "$p")" = "$to" ] || { echo "$p and its record differ" >&2; return 1; }
		else
			[ "$(readlink "$p")" = "$to" ] || [ -e "$p" ] ||
				{ echo "$p holds another target and does not resolve" >&2; return 1; }
		fi
		case $p in
		"$a/current" | "$a/logs") ;;
		*/conf/*) case $to in '' | /*) continue ;; esac ;;
		*) continue ;;
		esac
		case $p in */conf/*) confs=$((confs + 1)) ;; esac
		want="$want$p
"
	done
	want=$(printf '%s' "$want" | LC_ALL=C sort)
	if [ "$confs" != 1 ] || [ "$got" != "$want" ]; then
		echo "the saved list is not the set of broken links" >&2
		return 1
	fi
}

if check; then printf 'broken_ok=1'; else printf 'broken_ok=0'; fi
