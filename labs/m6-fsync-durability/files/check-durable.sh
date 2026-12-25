#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-durable: power cuts on a throwaway disk, after the program ends and while it is still running.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m6-fsync-durability/files/crash-lib.sh
. /opt/lab/crash-lib.sh
bin=/usr/local/bin/m6-ledger
name=chk-ledger

# field $1 of a crash_count line $2
field() { printf '%s\n' "$2" | sed -n "s/.* $1=\([0-9]*\).*/\1/p"; }

# Second cut: the program's ack pipe is nearly full, so it stops part of the way through its run.
cut_running() {
	mkfifo "$tmp/pipe" || return 1
	exec 3<>"$tmp/pipe"
	exec 4<"$tmp/pipe"
	head -c $((65536 - 1600)) /dev/zero >&3
	sync -f "$tmp/mnt" || return 1
	"$bin" --dir "$tmp/mnt" --acks "$tmp/pipe" --count 200 --run 2 </dev/null >/dev/null 2>&1 3>&- 4<&- 9>&- &
	pid=$!
	i=0
	while :; do
		state=$(awk '$1 == "State:" {print $2}' "/proc/$pid/status" 2>/dev/null)
		case $state in '' | Z) break ;; esac
		grep -q pipe "/proc/$pid/wchan" 2>/dev/null && break
		i=$((i + 1))
		[ "$i" -lt 150 ] || { echo "the program did not get to its acks" >&2; return 1; }
		sleep 0.1
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	pid=
	exec 3>&-
	cat <&4 >"$tmp/acks.2"
	exec 4<&-
	crash_cut "$name" "$tmp/mnt" || return 1
	line=$(crash_count "$tmp/mnt/ledger.dat" 2 "$tmp/acks.2" 200)
}

check() {
	mount -o commit=60 "/dev/mapper/$(ms_id)-$name" "$tmp/mnt" || return 1
	line=$(crash_run "$name" "$tmp/mnt" "$bin" 200 1 "$tmp/acks.1") || return 1
	echo "after the run: $line" >&2
	[ "$(field acked "$line")" = 200 ] || return 1
	after=$(field lost "$line")
	cut_running || return 1
	echo "during a run: $line" >&2
	[ "$(field acked "$line")" -ge 1 ] || return 1
	lost=$(field lost "$line")
	[ "$after" = 0 ] || lost=$after
}

# The second half runs in its own mount namespace; its mounts end with it.
if [ "${1:-}" = inner ]; then
	tmp=$2
	pid=
	trap '[ -z "$pid" ] || kill -9 "$pid" 2>/dev/null' EXIT
	trap 'exit 1' INT TERM HUP
	umount -l /srv/ledger 2>/dev/null
	lost=NA
	check || lost=NA
	printf 'lost=%s' "$lost"
	exit 0
fi

# The disk is made and removed out here: its holder process must not keep the namespace above alive.
tmp=
# shellcheck disable=SC2317
cleanup() {
	dmsetup resume --noudevsync "$(ms_id)-$name" 2>/dev/null
	ms_rm "$name" >/dev/null
	[ -z "$tmp" ] || rm -rf "$tmp"
}

prepare() {
	[ -x "$bin" ] || { echo "no $bin" >&2; return 1; }
	# a leftover of a check that was killed
	dmsetup resume --noudevsync "$(ms_id)-$name" 2>/dev/null
	ms_rm "$name" >/dev/null || return 1
	rm -rf /run/m6/chk.??????
	tmp=$(mktemp -d /run/m6/chk.XXXXXX) || return 1
	mkdir "$tmp/mnt" || return 1
	dev=$(ms_disk "$name" 64 9>&-) || return 1
	mkfs.ext4 -q -F "$dev"
}

mkdir -p /run/m6
exec 9>/run/m6/chk.lock
flock -w 20 9 || { echo "another check is running" >&2; printf 'lost=NA'; exit 0; }
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
if prepare; then
	unshare -m sh "$0" inner "$tmp"
else
	printf 'lost=NA'
fi
