#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-holder: the saved pid, fd and size.
t=/run/mira-storage/m4
f=/root/results/m4-space.txt

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	pid=$(cat "$t/pid") || return 1
	[ "$(get pid)" = "$pid" ] || { echo "pid= is not the process" >&2; return 1; }
	[ "$(get fd)" = "$(cat "$t/fd")" ] || { echo "fd= is not the file descriptor" >&2; return 1; }
	case $(readlink "/proc/$pid/exe") in
	/usr/local/bin/m4-svc*) ;;
	*) echo "the service is not running" >&2; return 1 ;;
	esac
	[ "$(awk '{print $22}' "/proc/$pid/stat")" = "$(cat "$t/starttime")" ] ||
		{ echo "the service was restarted" >&2; return 1; }
	size=$(get size_mib)
	case $size in
	'' | *[!0-9]*) echo "size_mib= is not a whole number" >&2; return 1 ;;
	esac
	{ [ "$size" -ge 150 ] && [ "$size" -le 2000 ]; } || { echo "size_mib= is not the size of that file" >&2; return 1; }
}

if check; then printf 'holder_ok=1'; else printf 'holder_ok=0'; fi
