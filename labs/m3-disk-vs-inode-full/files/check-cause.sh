#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-cause: the saved file names what each volume ran out of.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh
f=/root/results/m3-cause.txt

# value of key $1 in the file (lower case, spaces ignored, the last line wins)
value() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); sub(/\/$/, "", key); val = tolower($2)
		gsub(/[ \t\r]/, "", val) } key == k { v = val } END { print v }' "$f"
}

# the word the file gives for mount point $1, as inodes or blocks
answer() {
	case $(value "$1") in
	inode | inodes) echo inodes ;;
	block | blocks | space | disk) echo blocks ;;
	esac
}

# True when $2 is the inode count of the filesystem on device $1, mounted on $3: the count now, or for a volume that
# has been grown since, the one it was made with (growing keeps the inodes per group).
count_ok() {
	[ "$2" = "$(df --output=itotal "$3" | tail -n1 | tr -d ' ')" ] && return 0
	per=$(dumpe2fs -h "$1" 2>/dev/null | sed -n 's/^Inodes per group: *//p')
	name=spool
	[ "$3" = /var/spool/app ] || name=cache
	groups=$(cat "$T/groups-$name") || return 1
	[ -n "$per" ] && [ "$2" = $((per * groups)) ]
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	volumes_ok || return 1
	pick=$(cat "$T/pick") || return 1
	n=0
	while read -r mnt dev majmin _; do
		cause=blocks
		if [ "$majmin" = "$pick" ]; then
			cause=inodes
			count_ok "$dev" "$(value inode_count)" "$mnt" ||
				{ echo "the inode_count= line is missing or wrong" >&2; return 1; }
		fi
		[ "$(answer "$mnt")" = "$cause" ] || { echo "the line for $mnt is missing or wrong" >&2; return 1; }
		n=$((n + 1))
	done <"$T/vols"
	[ "$n" = 2 ]
}

if check; then printf 'cause_ok=1'; else printf 'cause_ok=0'; fi
