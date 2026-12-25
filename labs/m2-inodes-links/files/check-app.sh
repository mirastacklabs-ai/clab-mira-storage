#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
app=/srv/app
status=/run/m2/status
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m2-inodes-links/files/running.sh
. /opt/lab/running.sh

field() { sed -n "s/.*\\b$1=\\([0-9]*\\).*/\\1/p" "$status" 2>/dev/null; }
last_seq() { tail -n 1 "$app/current/data/ledger" 2>/dev/null | sed -n 's/^seq=\([0-9]*\)$/\1/p'; }
log_lines() { wc -l 2>/dev/null <"$app/logs/app.log" || echo 0; }

check() {
	cmp -s "$bin" /opt/lab/m2-app || { echo "$bin was changed" >&2; return 1; }
	running || { echo "m2-app is not running" >&2; return 1; }
	disk=$(ms_majmin "/dev/mapper/$(ms_id)-app") || return 1
	[ "$(stat -L -c '%Hd:%Ld' "$app/current/data/ledger" 2>/dev/null)" = "$disk" ] ||
		{ echo "the ledger under current is not on the lab disk" >&2; return 1; }
	for c in db secrets mail; do
		[ "$(stat -L -c '%Hd:%Ld' "$app/current/conf/$c.conf" 2>/dev/null)" = "$disk" ] ||
			{ echo "$c.conf under current is not on the lab disk" >&2; return 1; }
	done
	ok1=$(field ok) b1=$(field beat) q1=$(last_seq) n1=$(log_lines)
	sleep 2.2
	ok2=$(field ok) b2=$(field beat) q2=$(last_seq) n2=$(log_lines)
	[ "$ok1$ok2" = 11 ] || { echo "status: $(cat "$status")" >&2; return 1; }
	[ "${b2:-0}" -gt "${b1:-0}" ] || { echo "the app's beat does not advance" >&2; return 1; }
	[ "${q2:-0}" -gt "${q1:-0}" ] || { echo "the ledger does not grow" >&2; return 1; }
	[ "$n2" -gt "$n1" ] || { echo "the log does not grow" >&2; return 1; }
}

if check; then printf 'app_ok=1'; else printf 'app_ok=0'; fi
