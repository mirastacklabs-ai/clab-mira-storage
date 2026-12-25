#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-clean: the same array, two good members of this node, the failed one gone, nothing left to sync.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m7-raid/files/array.sh
. /opt/lab/array.sh

# K (dm-N) is one of this node's plain disks: a one-line linear table on a loop of this node's own file,
# and not the loop that was under the failed disk.
own_disk() {
	name=$(cat "/sys/block/$1/dm/name" 2>/dev/null) || return 1
	case $name in "$(ms_id)"-*) ;; *) return 1 ;; esac
	table=$(dmsetup table "$name") || return 1
	[ "$(printf '%s\n' "$table" | awk '{print NR, $3}')" = "1 linear" ] || return 1
	set -- "/sys/block/$1"/slaves/*
	[ "$#" = 1 ] && [ -e "$1/loop/backing_file" ] || return 1
	[ "$(dmsetup deps -o devno "$name" | grep -o '([0-9]*, [0-9]*)' | tr -d '() ' | tr ',' ':')" = "$(cat "$1/dev")" ] || return 1
	case $(cat "$1/loop/backing_file") in "$(ms_dir)"/*) ;; *) return 1 ;; esac
	[ "$(cat "$1/diskseq")" != "$(cat "$t/leg1_loop_seq")" ]
}

check() {
	array_ok || return 1
	s=/sys/block/$m/md
	[ "$(cat "$s/degraded")" = 0 ] || { echo "the array is degraded" >&2; return 1; }
	[ "$(cat "$s/sync_action")" = idle ] || { echo "the array is still syncing" >&2; return 1; }
	[ "$(cat "$s/raid_disks")" = 2 ] || { echo "the array does not have two raid devices" >&2; return 1; }
	grep -A1 "^$m : " /proc/mdstat | grep -q '\[2/2\] \[UU\]' || { echo "/proc/mdstat does not show two members up" >&2; return 1; }
	good=0
	survivor=0
	for d in "$s"/dev-*; do
		state=$(cat "$d/state")
		case $state in *faulty*) echo "a faulty member is still in the array" >&2; return 1 ;; esac
		# diskseq, not the device number: a new disk may reuse the number of a deleted one
		seq=$(cat "$d/block/diskseq")
		[ "$seq" != "$(cat "$t/leg1_seq")" ] || { echo "the failed disk is still in the array" >&2; return 1; }
		[ "$state" = in_sync ] || continue
		k=${d##*/dev-}
		own_disk "$k" || { echo "$k is not a disk of this node made for this" >&2; return 1; }
		[ "$seq" != "$(cat "$t/leg0_seq")" ] || survivor=1
		good=$((good + 1))
	done
	[ "$good" = 2 ] || { echo "$good members are in sync, want 2" >&2; return 1; }
	[ "$survivor" = 1 ] || { echo "the member that never failed is not in the array" >&2; return 1; }
}

if check; then printf 'clean_ok=1'; else printf 'clean_ok=0'; fi
