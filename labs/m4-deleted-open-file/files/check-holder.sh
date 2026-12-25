#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-holder: the saved pid, fd and size.
# shellcheck source=labs/m4-deleted-open-file/files/m4-lib.sh
. /opt/lab/m4-lib.sh
f=/root/results/m4-space.txt

# value of key $1 (case-insensitive, surrounding spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); val = $2; gsub(/[ \t\r]/, "", val) }
		key == k { v = val } END { print v }' "$f"
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	pid=$(svc_pid) || { echo "the service from lab start is not running" >&2; return 1; }
	[ "$(get pid)" = "$pid" ] || { echo "pid= is not the process" >&2; return 1; }
	logfd=$(fd_on "$pid" "$(vol)") || { echo "the service has no file open on the log volume" >&2; return 1; }
	[ "$(get fd)" = "$logfd" ] || { echo "fd= is not the file descriptor" >&2; return 1; }
	size=$(get size_mib)
	case $size in
	'' | *[!0-9]*) echo "size_mib= is not a whole number" >&2; return 1 ;;
	esac
	{ [ "$size" -ge 190 ] && [ "$size" -le 256 ]; } || { echo "size_mib= is not the size of that file" >&2; return 1; }
}

if check; then printf 'holder_ok=1'; else printf 'holder_ok=0'; fi
