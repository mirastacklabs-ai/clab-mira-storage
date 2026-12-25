#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Power cut emulation. Source after /usr/local/lib/mira-storage.sh.

# in_use MNT MAJMIN: something besides this one mount holds the filesystem.
in_use() (
	fuser -sm "$1" 2>/dev/null && return 0
	[ "$(awk -v m="$2" '$3 == m' /proc/self/mountinfo | grep -c .)" = 1 ] || return 0
	mine=$(readlink /proc/self/ns/mnt)
	for p in /proc/[0-9]*; do
		ns=$(readlink "$p/ns/mnt" 2>/dev/null) || continue
		[ "$ns" != "$mine" ] || continue
		! grep -q " $2 " "$p/mountinfo" 2>/dev/null || return 0
	done
	return 1
)

# own_disk PATH NAME: PATH resolves to this node's disk NAME, which is one linear table over its own file.
own_disk() (
	n=$(ms_id)-$2 || return 1
	m=$(ms_majmin "/dev/mapper/$n") || return 1
	[ "$(stat -L -c '%Hd:%Ld' "$1" 2>/dev/null)" = "$m" ] || return 1
	t=$(dmsetup table "$n") || return 1
	[ "$(printf '%s\n' "$t" | awk '{print NF, $1, $3, $5}')" = "5 0 linear 0" ] || return 1
	l=$(ms_backing "$2") || return 1
	[ "$(dmsetup deps -o devno "$n" | sed 's/.*: //; s/[() ]//g; s/,/:/')" = "$l" ] || return 1
	[ "$(cat "/sys/dev/block/$l/loop/backing_file" 2>/dev/null)" = "$(ms_dir)/$2-l.img" ]
)

# crash_cut NAME MNT: every write from now on is lost, then the filesystem comes back as the disk holds it.
crash_cut() (
	# a cut is never left half done
	trap '' INT TERM HUP
	d=/dev/mapper/$(ms_id)-$1 || return 1
	s=$(blockdev --getsz "$d") || return 1
	l=$(ms_backing "$1") || return 1
	k=$(ms_sysname "$d") || return 1
	# asked before the cut: writes dropped under a filesystem that stays would damage it
	if in_use "$2" "$(ms_majmin "$d")"; then
		echo "crash: $2 is in use (a shell or a program inside it, or a second mount?), nothing was cut" >&2
		return 1
	fi
	ms_retable "$1" "0 $s flakey $l 0 0 1 1 drop_writes" >/dev/null || return 1
	if ! umount "$2"; then
		ms_retable "$1" "0 $s linear $l 0" >/dev/null
		echo "crash: could not unmount $2; run mira lab reset if it misbehaves" >&2
		return 1
	fi
	blockdev --flushbufs "$d"
	# the filesystem must be gone from memory, or the cut would prove nothing
	if [ -e "/sys/fs/ext4/$k" ]; then
		ms_retable "$1" "0 $s linear $l 0" >/dev/null
		mount -o commit=60 "$d" "$2"
		echo "crash: the filesystem is also mounted somewhere else; run mira lab reset" >&2
		return 1
	fi
	ms_retable "$1" "0 $s linear $l 0" >/dev/null || return 1
	mount -o commit=60 "$d" "$2"
)

# crash_count FILE RUN ACKS COUNT: the entries of run RUN that ACKS names, and how many of them FILE holds.
crash_count() (
	{
		tr -d '\000' <"$3" | sed 's/^/A /'
		tr '\000' '\n' <"$1" | sed 's/^/L /'
	} | LC_ALL=C awk -v run="$2" -v count="$4" '
		function bxor(a, b,    r, p, i) {
			r = 0; p = 1
			for (i = 0; i < 8; i++) {
				r += p * x[a % 16, b % 16]; a = int(a / 16); b = int(b / 16); p *= 16
			}
			return r
		}
		function crc(s,    c, i, n) {
			c = 4294967295; n = length(s)
			for (i = 1; i <= n; i++)
				c = bxor(int(c / 256), t[bxor(c % 256, ord[substr(s, i, 1)])])
			return 4294967295 - c
		}
		BEGIN {
			for (i = 0; i < 16; i++)
				for (j = 0; j < 16; j++) {
					v = 0; a = i; b = j
					for (p = 1; p < 16; p *= 2) {
						if (a % 2 != b % 2) v += p
						a = int(a / 2); b = int(b / 2)
					}
					x[i, j] = v
				}
			for (i = 0; i < 256; i++) {
				ord[sprintf("%c", i)] = i
				c = i
				for (k = 0; k < 8; k++)
					c = (c % 2) ? bxor(3988292384, int(c / 2)) : int(c / 2)
				t[i] = c
			}
		}
		$1 == "A" && $2 == "ack" && $3 == "run=" run && $4 ~ /^seq=[0-9]+$/ {
			n = substr($4, 5) + 0
			if (n >= 1 && n <= count && !(n in acked)) { acked[n] = 1; na++ }
		}
		$1 == "L" && $2 == "rec" && $3 == "run=" run && $4 ~ /^seq=[0-9]+$/ && $5 ~ /^crc=/ {
			n = substr($4, 5) + 0
			if ((n in acked) && !(n in got) && substr($5, 5) == sprintf("%08x", crc($2 " " $3 " " $4))) {
				got[n] = 1; ns++
			}
		}
		END { printf "run=%s acked=%d survived=%d lost=%d\n", run, na, ns, na - ns }'
)

# crash_run NAME MNT BIN COUNT RUN ACKS: run BIN, cut the power right after it, count what is left.
crash_run() (
	[ -e "$2/ledger.dat" ] || touch "$2/ledger.dat" || return 1
	sync -f "$2" || return 1
	: >"$6"
	timeout --foreground -k 1 8 unshare -p -f --kill-child "$3" --dir "$2" --acks "$6" --count "$4" --run "$5" >&2 ||
		echo "crash: $3 ended with an error" >&2
	crash_cut "$1" "$2" || return 1
	crash_count "$2/ledger.dat" "$5" "$6" "$4"
)
