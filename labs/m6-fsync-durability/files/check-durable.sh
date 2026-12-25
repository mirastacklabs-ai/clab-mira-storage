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

# The entries the traced program acknowledged before a sync had put them on the disk. NA without any ack.
early_acks() {
	LC_ALL=C awk -v ledger="$tmp/mnt/ledger.dat" -v mnt="$tmp/mnt" -v pipe="$tmp/pipe" '
		function path(s) { return match(s, /^[a-z0-9_]+\([0-9]+<[^>]*>/) ? substr(s, index(s, "<") + 1, RLENGTH - index(s, "<") - 1) : "" }
		function fdnum(s) { return substr(s, index(s, "(") + 1) + 0 }
		function seqs(s, out,    n) {
			n = 0
			while (match(s, /seq=[0-9]+/)) { out[++n] = substr(s, RSTART + 4, RLENGTH - 4); s = substr(s, RSTART + RLENGTH) }
			return n
		}
		function enter(pid, name, s,    p, n, i, a, k) {
			p = path(s)
			# data moved to the ack pipe by other routes cannot be matched to records, and io_uring hides its writes
			if (name == "io_uring_enter" || (name ~ /^(sendfile|sendfile64|splice|vmsplice|tee)$/ && index(s, "<" pipe ">"))) {
				acked = 1
				bad++
			}
			if (name == "close" && p == ledger) delete always[fdnum(s)]
			if (name ~ /write/ && p == pipe) {
				n = seqs(s, a)
				for (i = 1; i <= n; i++) { acked = 1; if (!(a[i] in durable) && !(a[i] in early)) { early[a[i]] = 1; bad++ } }
			}
			if (((name == "fsync" || name == "fdatasync") && p == ledger) || (name == "syncfs" && index(p, mnt) == 1)) {
				snap[pid] = ""
				for (k in pending) snap[pid] = snap[pid] " " k
			}
		}
		function done(pid, s, ret,    name, p, n, i, a, r) {
			name = substr(s, 1, index(s, "(") - 1)
			if (!match(ret, /\) += [0-9]+/)) return
			r = substr(ret, RSTART, RLENGTH); sub(/.*= /, "", r); r += 0
			p = path(s)
			if (name == "fsync" || name == "fdatasync" || name == "syncfs") {
				n = split(snap[pid], a, " ")
				for (i = 1; i <= n; i++) { durable[a[i]] = 1; delete pending[a[i]] }
				delete snap[pid]
			} else if (name == "openat" || name == "open" || name == "openat2") {
				if (index(ret, "<" ledger ">")) always[r] = (s ~ /O_D?SYNC/)
			} else if ((name ~ /^dup/ || (name == "fcntl" && s ~ /F_DUPFD/)) && p == ledger) {
				always[r] = always[fdnum(s)]
			} else if (name ~ /write/ && p == ledger) {
				n = seqs(s, a)
				for (i = 1; i <= n; i++)
					if (always[fdnum(s)] || s ~ /RWF_D?SYNC/) durable[a[i]] = 1; else pending[a[i]] = 1
			}
		}
		{ pid = $1; line = $0; sub(/^[0-9]+ +/, "", line) }
		line ~ /^<\.\.\. .* resumed/ { if (pid in held) done(pid, held[pid], line); delete held[pid]; next }
		index(line, "(") {
			enter(pid, substr(line, 1, index(line, "(") - 1), line)
			if (line ~ /<unfinished \.\.\.>$/) held[pid] = line; else done(pid, line, line)
		}
		END { if (acked) print bad + 0; else print "NA" }' "$tmp/tr"
}

# processes of the pid namespace $pidns
members() {
	for p in /proc/[0-9]*; do
		[ "$(readlink "$p/ns/pid" 2>/dev/null)" != "$pidns" ] || echo "${p#/proc/}"
	done
}

# the program itself is asleep, writing to the full ack pipe
blocked() {
	for p in $(members); do
		[ "$(readlink "/proc/$p/exe" 2>/dev/null)" = "$bin" ] || continue
		# one and the same thread must be asleep and in the pipe write
		for t in /proc/"$p"/task/*; do
			[ "$(sed 's/.*) //' "$t/stat" 2>/dev/null | cut -c1)" = S ] || continue
			! grep -q pipe_write "$t/wchan" 2>/dev/null || return 0
		done
	done
	return 1
}

# end everything the second run started
stop_run() {
	[ -n "$pid" ] || return 0
	# the program first: the tracer then ends by itself and writes out its whole trace
	for p in ${pidns:+$(members)}; do
		[ "$(readlink "/proc/$p/exe" 2>/dev/null)" != "$bin" ] || kill -9 "$p" 2>/dev/null
	done
	i=0
	while [ "$i" -lt 20 ] && grep -q '^State:.[^Z]' "/proc/$pid/status" 2>/dev/null; do
		i=$((i + 1))
		sleep 0.1
	done
	for p in "$pid" ${pidns:+$(members)}; do kill -9 "$p" 2>/dev/null; done
	wait "$pid" 2>/dev/null
	pid=
	i=0
	while [ -n "$pidns" ] && [ -n "$(members)" ]; do
		i=$((i + 1))
		[ "$i" -lt 30 ] || { echo "the program did not go away" >&2; return 1; }
		sleep 0.1
	done
}

# Second cut: the program's ack pipe is nearly full, so it stops part of the way through its run. Its system calls
# are traced to see the order of syncs and acks; sync(2) is not let through, it would flush the whole machine.
cut_running() {
	mkfifo "$tmp/pipe" || return 1
	exec 3<>"$tmp/pipe"
	exec 4<"$tmp/pipe"
	head -c $((16 * $(getconf PAGESIZE) - 1600)) /dev/zero >&3
	sync -f "$tmp/mnt" || return 1
	unshare -p -f --kill-child strace -f -qq -y -s 65536 -o "$tmp/tr" \
		-e trace=?open,openat,?openat2,close,?sendfile,?sendfile64,?splice,?vmsplice,?tee,?io_uring_enter,write,writev,pwrite64,pwritev,?pwritev2,fsync,fdatasync,sync,syncfs,dup,?dup2,dup3,fcntl \
		-e inject=sync:retval=0 \
		"$bin" --dir "$tmp/mnt" --acks "$tmp/pipe" --count 200 --run 2 </dev/null >/dev/null 2>&1 3>&- 4<&- 8>&- 9>&- &
	pid=$!
	i=0
	while :; do
		pidns=$(readlink "/proc/$pid/ns/pid_for_children" 2>/dev/null)
		[ "$pidns" != "$(readlink /proc/self/ns/pid)" ] || pidns=
		[ -z "$pidns" ] || ! blocked || break
		i=$((i + 1))
		if [ "$i" -ge 50 ] || ! grep -q '^State:.[^Z]' "/proc/$pid/status" 2>/dev/null; then
			echo "the program did not stop at its acks part of the way through" >&2
			return 1
		fi
		sleep 0.1
	done
	stop_run || return 1
	exec 3>&-
	cat <&4 | tr -d '\000' >"$tmp/acks.2"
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
	[ "$(field acked "$line")" -lt 200 ] || return 1
	early=$(early_acks)
	echo "acknowledged before a sync: $early" >&2
	[ "$early" != NA ] || return 1
	lost=$(field lost "$line")
	[ "$early" -le "$lost" ] || lost=$early
	[ "$after" = 0 ] || lost=$after
}

# The second half runs in its own mount namespace; its mounts end with it.
if [ "${1:-}" = inner ]; then
	tmp=$2
	pid=
	pidns=
	trap stop_run EXIT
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
	dev=$(ms_disk "$name" 64 8>&- 9>&-) || return 1
	mkfs.ext4 -q -F "$dev"
}

mkdir -p /run/m6
exec 9>/run/m6/chk.lock
flock -w 5 9 || { echo "another check is running" >&2; printf 'lost=NA'; exit 0; }
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
# m6-crash and this check take turns
exec 8>/run/m6/lock
if flock -w 5 8 && prepare; then
	unshare -m sh "$0" inner "$tmp" 8>&-
else
	printf 'lost=NA'
fi
