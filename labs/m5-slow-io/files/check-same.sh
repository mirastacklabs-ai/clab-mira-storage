#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-same: same device, filesystem, loop underneath and contents; the database still writing and reading quickly.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
t=/run/mira-storage/m5

ops() { sed -n 's/^ops=\([0-9]*\) .*/\1/p' /run/m5/db.stat 2>/dev/null; }

# the m5-db process that has the table on the lab volume open
dbpid() {
	for p in $(pgrep -x m5-db); do
		case $(readlink "/proc/$p/exe") in
		/usr/local/bin/m5-db | "/usr/local/bin/m5-db (deleted)") ;;
		*) continue ;;
		esac
		for fd in "/proc/$p/fd"/*; do
			case $(readlink "$fd") in
			*/table.dat) [ "$(stat -L -c '%Hd:%Ld' "$fd")" = "$mm" ] && { echo "$p"; return 0; } ;;
			esac
		done
	done
	return 1
}

written() { awk '$1 == "write_bytes:" {print $2}' "/proc/$1/io"; }

# completed reads and their milliseconds
reads() { awk '{print $1, $4}' "/sys/dev/block/$mm/stat"; }

# one disk underneath, mapped straight through by a table of one line
layout() {
	n=$(ms_id)-db
	mm=$(ms_majmin "/dev/mapper/$n") || return 1
	[ "$mm" = "$(cat "$t/db_majmin")" ] || return 1
	img=$(ms_dir)/db-l.img || return 1
	loop=$(ms_list | awk -v f="$img" '$1 == "loop" && $3 == f {print $2}')
	[ -n "$loop" ] || return 1
	loop=$(ms_majmin "$loop") || return 1
	[ "$loop" = "$(cat "$t/db_loop_majmin")" ] || return 1
	# exactly one line, a linear target over the whole volume, at offset 0 of the recorded loop
	[ "$(dmsetup table "$n")" = "0 $(blockdev --getsz "/dev/mapper/$n") linear $loop 0" ] || return 1
	deps=$(dmsetup deps -o devno "$n" | sed -n 's/^1 dependencies[[:space:]]*: (\([0-9]*\), \([0-9]*\))$/\1:\2/p')
	[ "$deps" = "$loop" ]
}

check() {
	layout || { echo "the volume no longer maps its own disk, and only that" >&2; return 1; }
	if [ "$(stat -c '%Hd:%Ld' /srv/db)" != "$mm" ] || [ "$(stat -L -c '%Hd:%Ld' /srv/db/table.dat)" != "$mm" ]; then
		echo "/srv/db and its table are not on the database volume" >&2
		return 1
	fi
	[ "$(blkid -p -s UUID -o value "/dev/mapper/$n")" = "$(cat "$t/db_uuid")" ] ||
		{ echo "the filesystem is not the original one" >&2; return 1; }
	sum=$(dd if=/srv/db/table.dat bs=1M count=16 iflag=direct status=none | sha256sum)
	[ "${sum%% *}" = "$(cat "$t/table.sum")" ] || { echo "table.dat has changed" >&2; return 1; }
	pid=$(dbpid) || { echo "m5-db is not running on the database volume" >&2; return 1; }

	# wait until the database has moved on and a few reads have completed, 5 s at most
	o1=$(ops)
	w1=$(written "$pid")
	r1=$(reads)
	i=0
	while :; do
		sleep 0.2
		i=$((i + 1))
		o2=$(ops)
		w2=$(written "$pid")
		r2=$(reads)
		if [ "${o2:-0}" -gt "${o1:-0}" ] && [ "${w2:-0}" -gt "${w1:-0}" ] && [ $((${r2% *} - ${r1% *})) -ge 5 ]; then
			break
		fi
		[ "$i" -lt 25 ] || break
	done
	if [ -z "$o1" ] || [ "${o2:-0}" -le "$o1" ] || [ "${w2:-0}" -le "${w1:-0}" ]; then
		echo "m5-db is not making progress" >&2
		return 1
	fi
	echo "$r1 $r2" | awk '{n = $3 - $1; if (n < 1) exit 1; v = ($4 - $2) / n
		printf "reads=%d avg_ms=%.2f\n", n, v > "/dev/stderr"; exit !(v < 10)}' ||
		{ echo "reads from the database volume are slow" >&2; return 1; }
}

if check; then printf 'same_ok=1'; else printf 'same_ok=0'; fi
