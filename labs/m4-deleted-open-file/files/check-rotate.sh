#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t3-rotate: one rotation of a throwaway log, with a throwaway instance of the service.
d=/tmp/m4chk.$$
log=$d/app.log
pid=

cleanup() {
	[ -z "$pid" ] || kill -9 "$pid" 2>/dev/null
	rm -rf "$d"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

pos() {
	awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd"
}

check() {
	mkdir "$d" || return 1
	/usr/local/bin/m4-svc --log "$log" --pidfile "$d/m4-svc.pid" --prefill 1 --rate 64 </dev/null >/dev/null 2>&1 &
	pid=$!
	i=0
	while [ ! -s "$d/m4-svc.pid" ]; do
		i=$((i + 1))
		[ "$i" -le 50 ] || { echo "the test instance did not start" >&2; return 1; }
		sleep 0.1
	done
	# the script sees an empty directory on /var/log/app, so a check never rotates the real log
	# shellcheck disable=SC2016
	timeout -k 1 8 unshare -m sh -c 'mount -t tmpfs m4chk /var/log/app && exec sh /usr/local/bin/m4-rotate "$1"' \
		m4chk "$d" </dev/null >&2 || echo "m4-rotate failed or did not end" >&2
	sleep 1

	case $(awk '{print $3}' "/proc/$pid/stat" 2>/dev/null) in
	'' | Z | X | T) echo "the service did not survive the rotation" >&2; return 1 ;;
	esac
	logfd=
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		*' (deleted)') echo "after the rotation the service holds a deleted file: $l" >&2; return 1 ;;
		"$log") logfd=${f##*/} ;;
		esac
	done
	[ -f "$log" ] || { echo "there is no app.log after the rotation" >&2; return 1; }
	[ -n "$logfd" ] || { echo "the service does not write to the new app.log" >&2; return 1; }
	a=$(pos)
	sleep 1
	b=$(pos)
	{ [ -n "$a" ] && [ -n "$b" ] && [ "$b" -gt "$a" ]; } || { echo "app.log is not being written" >&2; return 1; }
	[ "$(stat -c %s "$log")" -lt 524288 ] || { echo "app.log still holds the old lines" >&2; return 1; }
	for c in "$log".1*; do
		if [ -f "$c" ] && zcat -f "$c" 2>/dev/null | grep -q '^filler '; then return 0; fi
	done
	echo "no rotated copy (app.log.1*) with the old lines" >&2
	return 1
}

if check; then printf 'rotate_ok=1'; else printf 'rotate_ok=0'; fi
