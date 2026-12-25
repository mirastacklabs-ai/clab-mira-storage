#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
f=/root/results/m2-broken.txt
a=/srv/app
t=/run/mira-storage/m2

born() { stat -c %.9W "$1" 2>/dev/null || echo 0; }
# born in the seconds after the filesystem was made
early() { awk -v f="$(born "$1")" -v m="$root" 'BEGIN {exit !(f + 0 >= m + 0 && f - m < 3)}'; }
late() { awk -v f="$(born "$1")" -v m="$root" 'BEGIN {exit !(f - m >= 3)}'; }

# link $1, unchanged since the start, did not resolve then
dangled() {
	[ -e "$1" ] || return 0
	to=$(readlink "$1")
	case $to in
	/*) d=${to%/*} ;;
	*) d=${1%/*}/${to%/*} ;;
	esac
	late "$(realpath -e "$1")" || late "$d"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(stat -c '%Hd:%Ld' "$a")" = "$disk" ] ||
		{ echo "$a is not the lab disk" >&2; return 1; }
	root=$(born "$a")
	new=$a/releases/$(cat "$t/ver")
	got=$(tr -d '\r' <"$f" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/*$||; /^$/d' | LC_ALL=C sort -u)
	want=
	confs=0
	for p in "$a/current" "$a/logs" "$a/previous" "$new/conf/db.conf" "$new/conf/secrets.conf" "$new/conf/mail.conf"; do
		[ -L "$p" ] || { echo "$p is not a symlink any more" >&2; return 1; }
		[ "$(stat -c '%Hd:%Ld' "$p")" = "$disk" ] || { echo "$p is not on the lab disk" >&2; return 1; }
		if early "$p"; then
			dangled "$p" || continue
		else
			# replaced since the start: what it held then decides
			to=$(sed -n "s|^$p ||p" "$t/links")
			case $p in
			"$a/current" | "$a/logs") ;;
			*/conf/*) case $to in '' | /*) continue ;; esac ;;
			*) continue ;;
			esac
			[ "$(readlink "$p")" = "$to" ] || [ -e "$p" ] ||
				{ echo "$p holds another target and does not resolve" >&2; return 1; }
		fi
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
