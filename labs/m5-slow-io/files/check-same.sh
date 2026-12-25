#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-same: same device, same loop underneath, same contents, and the database process still writing to it.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
t=/run/mira-storage/m5
want=$(cat "$t/db_majmin")

ops() { sed -n 's/^ops=\([0-9]*\) .*/\1/p' /run/m5/db.stat 2>/dev/null; }

# the m5-db process that has the table on the lab volume open
dbpid() {
	for p in $(pgrep -x m5-db); do
		[ "$(readlink "/proc/$p/exe")" = /usr/local/bin/m5-db ] || continue
		for fd in "/proc/$p/fd"/*; do
			case $(readlink "$fd") in
			*/table.dat) [ "$(stat -L -c '%Hd:%Ld' "$fd")" = "$want" ] && { echo "$p"; return 0; } ;;
			esac
		done
	done
	return 1
}

written() { awk '$1 == "write_bytes:" {print $2}' "/proc/$1/io"; }

check() {
	[ "$(findmnt -rn -o MAJ:MIN --mountpoint /srv/db | tail -n1)" = "$want" ] ||
		{ echo "/srv/db is not mounted from the database volume" >&2; return 1; }
	[ "$(ms_backing db)" = "$(cat "$t/db_loop_majmin")" ] ||
		{ echo "the volume no longer maps its own disk" >&2; return 1; }
	sum=$(dd if=/srv/db/table.dat bs=1M count=16 iflag=direct status=none | sha256sum)
	[ "${sum%% *}" = "$(cat "$t/table.sum")" ] || { echo "table.dat has changed" >&2; return 1; }
	pid=$(dbpid) || { echo "m5-db is not running on the database volume" >&2; return 1; }
	o1=$(ops)
	w1=$(written "$pid")
	sleep 2
	o2=$(ops)
	w2=$(written "$pid")
	if [ -z "$o1" ] || [ -z "$o2" ] || [ "$o2" -le "$o1" ] || [ "${w2:-0}" -le "${w1:-0}" ]; then
		echo "m5-db is not making progress" >&2
		return 1
	fi
}

if check; then printf 'same_ok=1'; else printf 'same_ok=0'; fi
