#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-cause: the saved file names what each volume ran out of.
# shellcheck source=labs/m3-disk-vs-inode-full/files/lib.sh
. /opt/lab/lib.sh
f=/root/results/m3-cause.txt

# the word the file gives for mount point $1, as inodes or blocks
answer() {
	v=$(awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); sub(/\/$/, "", key); val = tolower($2)
		gsub(/[ \t\r]/, "", val) } key == k { v = val } END { print v }' "$f")
	case $v in
	inode | inodes) echo inodes ;;
	block | blocks | space | disk) echo blocks ;;
	esac
}

check() {
	[ -r "$f" ] || { echo "no $f yet" >&2; return 1; }
	volumes_ok || return 1
	n=0
	while IFS='=' read -r mnt cause; do
		[ "$(answer "$mnt")" = "$cause" ] || { echo "the line for $mnt is missing or wrong" >&2; return 1; }
		n=$((n + 1))
	done <"$T/cause"
	[ "$n" = 2 ]
}

if check; then printf 'cause_ok=1'; else printf 'cause_ok=0'; fi
