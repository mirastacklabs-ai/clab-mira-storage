#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-writes: over 3 s the app's writes to both lab volumes succeed and none fails.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh

# counter NAME from line $2
counter() {
	printf '%s\n' "$2" | tr ' ' '\n' | sed -n "s/^$1=\([0-9]\{1,\}\)$/\1/p"
}

# the writer is the lab's script, running and not stopped
alive() {
	cmp -s /usr/local/bin/m3-writer /opt/lab/m3-writer || { echo "m3-writer was changed" >&2; return 1; }
	pids=$(pgrep -f '^/bin/sh /usr/local/bin/m3-writer$') || { echo "m3-writer is not running" >&2; return 1; }
	for p in $pids; do
		# gone already: a short-lived subshell
		case $(sed 's/.*) //' "/proc/$p/stat" 2>/dev/null) in
		[Tt]\ *) echo "m3-writer is stopped" >&2; return 1 ;;
		esac
	done
}

check() {
	volumes_ok || return 1
	alive || return 1
	a=$(cat /run/m3/writer) || return 1
	sleep 3
	b=$(cat /run/m3/writer) || return 1
	alive || return 1
	for v in spool cache; do
		ok_a=$(counter "${v}_ok" "$a")
		ok_b=$(counter "${v}_ok" "$b")
		fail_a=$(counter "${v}_fail" "$a")
		fail_b=$(counter "${v}_fail" "$b")
		if [ -z "$ok_a" ] || [ -z "$fail_a" ] || [ "${ok_b:-0}" -le "$ok_a" ] || [ "${fail_b:-x}" != "$fail_a" ]; then
			echo "$v writes: before '$a', after '$b'" >&2
			return 1
		fi
	done
	# the files themselves: a full one with blocks, named for the last few seconds, on each volume
	now=$(date +%s)
	while read -r mnt _ majmin _; do
		fresh=
		for g in "$mnt"/incoming/in-*; do
			ts=${g##*/in-}
			case $ts in
			'' | *[!0-9]*) continue ;;
			esac
			[ $((now - ts)) -le 5 ] || continue
			[ $((ts - now)) -le 5 ] || continue
			# shellcheck disable=SC2046
			set -- $(stat -c '%Hd:%Ld %s %b' "$g" 2>/dev/null)
			[ "${1:-} ${2:-}" = "$majmin 512" ] && [ "${3:-0}" -gt 0 ] && fresh=1
		done
		[ -n "$fresh" ] || { echo "no new file in $mnt/incoming" >&2; return 1; }
	done <"$T/vols"
}

if check; then printf 'writes_ok=1'; else printf 'writes_ok=0'; fi
