#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-same: /srv/db is the same filesystem on the same disk, with the same rows.
# shellcheck source=labs/m8-troubleshooting/files/live.sh
. /opt/lab/live.sh
t=/run/mira-storage/m8

check() {
	dm=$(dm_dev db)
	loop=$(loop_dev) || return 1
	[ -n "$dm" ] || return 1
	f=/srv/db/table.dat
	{ [ "$(stat -c '%Hd:%Ld' /srv/db)" = "$dm" ] && [ "$(stat -c '%Hd:%Ld' "$f")" = "$dm" ]; } ||
		{ echo "/srv/db is not on the original device" >&2; return 1; }
	name=$(cat "/sys/dev/block/$dm/dm/name") || return 1
	[ "$(cat "/sys/dev/block/$dm/dm/suspended")" = 0 ] || { echo "the device is suspended" >&2; return 1; }
	# exactly one line: the whole of the original loop device, straight through
	table=$(dmsetup table "$name") || return 1
	[ "$table" = "0 $(cat "/sys/dev/block/$loop/size") linear $loop 0" ] ||
		{ echo "the table is not a plain mapping of the original disk: $table" >&2; return 1; }
	[ "$(dmsetup deps -o devno "$name" | sed -n 's/^[^:]*:[[:space:]]*//p' | tr -d ' ')" = "(${loop%:*},${loop#*:})" ] ||
		{ echo "the device depends on something else" >&2; return 1; }
	pinned "$t/table.sum" /srv/db || return 1
	sum=$(dd if="$f" bs=1M count=16 iflag=direct status=none | sha256sum)
	[ "${sum%% *}" = "$(cat "$t/table.sum")" ] || { echo "the rows changed" >&2; return 1; }
}

if check; then printf 'same_ok=1'; else printf 'same_ok=0'; fi
