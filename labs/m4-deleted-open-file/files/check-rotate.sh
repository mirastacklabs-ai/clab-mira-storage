#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t3-rotate: one rotation of a throwaway log, with a throwaway instance of the service.
# It all runs in its own mount and PID namespace: the script cannot reach the real service or the real log.

pos() {
	awk '$1 == "pos:" {print $2}' "/proc/$pid/fdinfo/$logfd"
}

# inside the namespace; everything started here ends with it
check() {
	d=$1
	log=$d/app.log
	mount -t tmpfs m4chk /var/log/app || return 1
	# a fresh build from the lab's source, not whatever is installed
	cp -r /opt/lab/src "$d/src" || return 1
	make -s -f /usr/local/share/mira-storage/app.mk -C "$d/src" >&2 || return 1
	"$d/src/m4-svc" --log "$log" --pidfile "$d/m4-svc.pid" --prefill 1 --rate 64 </dev/null >/dev/null 2>&1 &
	pid=$!
	i=0
	while [ ! -s "$d/m4-svc.pid" ]; do
		i=$((i + 1))
		[ "$i" -le 50 ] || { echo "the test instance did not start" >&2; return 1; }
		sleep 0.1
	done
	timeout -k 1 8 sh /usr/local/bin/m4-rotate "$d" </dev/null >&2 || echo "m4-rotate failed or did not end" >&2
	sleep 1

	case $(awk '{print $3}' "/proc/$pid/stat" 2>/dev/null) in
	'' | Z | X | T) echo "the service did not survive the rotation" >&2; return 1 ;;
	esac
	[ -f "$log" ] || { echo "there is no app.log after the rotation" >&2; return 1; }
	new=$(stat -c '%Hd:%Ld %i' "$log")
	logfd=
	for f in /proc/"$pid"/fd/*; do
		l=$(readlink "$f")
		case $l in
		*' (deleted)') echo "after the rotation the service holds a deleted file: $l" >&2; return 1 ;;
		esac
		[ "$(stat -L -c '%Hd:%Ld %i' "$f")" != "$new" ] || logfd=${f##*/}
	done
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

if [ "${1:-}" = inside ]; then
	check "$2"
	exit
fi

d=$(mktemp -d /tmp/m4chk.XXXXXX) || exit 1
trap 'rm -rf "$d"' EXIT
trap 'exit 1' HUP INT TERM
if timeout -k 1 17 unshare -m -p -f --mount-proc --kill-child sh "$0" inside "$d" >&2; then
	printf 'rotate_ok=1'
else
	printf 'rotate_ok=0'
fi
