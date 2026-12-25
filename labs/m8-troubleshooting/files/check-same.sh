#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-same: /srv/db is the same filesystem on the same disk, with the same rows.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
t=/run/mira-storage/m8

check() {
	dm=$(cat "$t/db_majmin") || return 1
	loop=$(cat "$t/db_loop_majmin") || return 1
	f=/srv/db/table.dat
	{ [ "$(stat -c '%Hd:%Ld' /srv/db)" = "$dm" ] && [ "$(stat -c '%Hd:%Ld' "$f")" = "$dm" ]; } ||
		{ echo "/srv/db is not on the original device" >&2; return 1; }
	name=$(cat "/sys/dev/block/$dm/dm/name") || return 1
	[ "$(cat "/sys/dev/block/$dm/dm/suspended")" = 0 ] || { echo "the device is suspended" >&2; return 1; }
	table=$(dmsetup table "$name") || return 1
	# one line over the whole device, linear or delay, every leg the original loop device from sector 0
	printf '%s\n' "$table" | awk -v l="$loop" -v s="$(cat "/sys/dev/block/$dm/size")" '
		NR == 1 && $1 == 0 && $2 == s && ($3 == "linear" || $3 == "delay") {
			step = $3 == "linear" ? 2 : 3
			ok = (NF - 3) % step == 0 && NF > 3
			for (i = 4; i <= NF; i += step) if ($i != l || $(i + 1) != 0) ok = 0
		}
		END {exit !(ok && NR == 1)}' || { echo "the table does not map the original disk: $table" >&2; return 1; }
	[ "$(dmsetup deps -o devno "$name" | sed -n 's/^[^:]*:[[:space:]]*//p' | tr -d ' ')" = "(${loop%:*},${loop#*:})" ] ||
		{ echo "the device depends on something else" >&2; return 1; }
	sum=$(dd if="$f" bs=1M count=16 iflag=direct status=none | sha256sum)
	[ "${sum%% *}" = "$(cat "$t/table.sum")" ] || { echo "the rows changed" >&2; return 1; }
}

if check; then printf 'same_ok=1'; else printf 'same_ok=0'; fi
