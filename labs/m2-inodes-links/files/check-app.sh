#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
a=/srv/app
s=/run/m2/status
bin=/usr/local/bin/m2-app

running() {
	for p in $(pgrep -f "$bin"); do
		[ "$(tr '\0' '\n' <"/proc/$p/cmdline" 2>/dev/null | sed -n 2p)" != "$bin" ] || return 0
	done
	return 1
}
field() { sed -n "s/.*\\b$1=\\([0-9]*\\).*/\\1/p" "$s" 2>/dev/null; }
last_seq() { tail -n 1 "$a/current/data/ledger" 2>/dev/null | sed -n 's/^seq=\([0-9]*\)$/\1/p'; }
log_lines() { wc -l 2>/dev/null <"$a/logs/app.log" || echo 0; }

check() {
	cmp -s "$bin" /opt/lab/m2-app || { echo "$bin was changed" >&2; return 1; }
	running || { echo "m2-app is not running" >&2; return 1; }
	ok1=$(field ok) b1=$(field beat) q1=$(last_seq) n1=$(log_lines)
	sleep 2.2
	ok2=$(field ok) b2=$(field beat) q2=$(last_seq) n2=$(log_lines)
	[ "$ok1$ok2" = 11 ] || { echo "status: $(cat "$s")" >&2; return 1; }
	[ "${b2:-0}" -gt "${b1:-0}" ] || { echo "the app's beat does not advance" >&2; return 1; }
	[ "${q2:-0}" -gt "${q1:-0}" ] || { echo "the ledger does not grow" >&2; return 1; }
	[ "$n2" -gt "$n1" ] || { echo "the log does not grow" >&2; return 1; }
}

if check; then printf 'app_ok=1'; else printf 'app_ok=0'; fi
