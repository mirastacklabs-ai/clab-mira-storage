#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by the checks and the monitor: devices and processes, taken from the running system.

# the longest average wait per write or flush, in ms, that a good second may have
# shellcheck disable=SC2034
K=50

# this node's device prefix, from the container id in its own mount table
lab_id() {
	h=$(sed -n 's|.*containers/\([0-9a-f]\{64\}\)/hostname.*|\1|p' /proc/self/mountinfo | head -n1 | cut -c1-12)
	if [ -n "$h" ]; then
		echo "mst$h"
	else
		sh -c '. /usr/local/lib/mira-storage.sh && ms_id'
	fi
}

# major:minor of the lab's device-mapper disk db, wal or logs
dm_dev() {
	dmsetup info -c --noheadings -o major,minor "$(lab_id)-$1" 2>/dev/null | tr -d ' '
}

# major:minor of the loop device on the database disk's image file
loop_dev() {
	img=/var/lib/mira-storage/$(lab_id)/db-l.img
	for f in /sys/block/loop*/loop/backing_file; do
		[ "$(cat "$f" 2>/dev/null)" != "$img" ] || { cat "${f%/loop/backing_file}/dev"; return 0; }
	done
	return 1
}

# as_started NAME PID: PID has the start time lab start recorded for NAME, within 180 s of the node's first process
as_started() {
	young "$2" && pinned "/run/mira-storage/m8/start_$1" /srv/db &&
		[ "$(awk '{print $22}' "/proc/$2/stat" 2>/dev/null)" = "$(cat "/run/mira-storage/m8/start_$1")" ]
}

young() {
	s=$(awk '{print $22}' "/proc/$1/stat" 2>/dev/null)
	s1=$(awk '{print $22}' /proc/1/stat)
	[ -n "$s" ] && [ "$s" -ge "$s1" ] && [ $((s - s1)) -le $((180 * $(getconf CLK_TCK))) ]
}

running() {
	case $(awk '{print $3}' "/proc/$1/stat" 2>/dev/null) in '' | Z | X | T | t) return 1 ;; esac
}

# the_one NAME: the pid of the only process of that name, which is the lab's binary, from lab start and not stopped
the_one() {
	[ "$(pgrep -c -x "$1")" = 1 ] || { echo "there is not exactly one $1" >&2; return 1; }
	one=$(pgrep -x "$1")
	[ "$(readlink "/proc/$one/exe")" = "/usr/local/bin/$1" ] || { echo "$1 is not the lab's program" >&2; return 1; }
	as_started "$1" "$one" || { echo "$1 was restarted" >&2; return 1; }
	running "$one" || { echo "$1 is stopped" >&2; return 1; }
	echo "$one"
}

# the top-level processes running the monitor. Its subshells carry the same command line: a process whose parent is in
# the list, or that is already gone, is not counted.
monitors() {
	all=$(pgrep -x -f 'sh /opt/lab/m8-slo.sh')
	for m in $all; do
		parent=$(awk '{print $4}' "/proc/$m/stat" 2>/dev/null)
		[ -z "$parent" ] || echo "$all" | grep -qx "$parent" || echo "$m"
	done
}

# the only monitor
the_monitor() {
	top=$(monitors)
	[ "$(echo "$top" | grep -c .)" = 1 ] || top=$(monitors)
	[ "$(echo "$top" | grep -c .)" = 1 ] || { echo "there is not exactly one SLO monitor" >&2; return 1; }
	as_started monitor "$top" || { echo "the SLO monitor was restarted" >&2; return 1; }
	running "$top" || { echo "the SLO monitor is stopped" >&2; return 1; }
	echo "$top"
}

# fd_on PID PATTERN DEVICE: the fd of PID whose file name matches PATTERN and is on DEVICE
fd_on() {
	for f in /proc/"$1"/fd/*; do
		# shellcheck disable=SC2254
		case $(readlink "$f") in
		$2 | $2' (deleted)')
			[ "$(stat -L -c '%Hd:%Ld' "$f" 2>/dev/null)" != "$3" ] || { echo "${f##*/}"; return 0; }
			;;
		esac
	done
	return 1
}

# log_fd PID DEVICE: the fd of a regular file on DEVICE that PID holds open for writing, whatever its name now is
log_fd() {
	for f in /proc/"$1"/fd/*; do
		if ! [ -f "$f" ] || [ "$(stat -L -c '%Hd:%Ld' "$f" 2>/dev/null)" != "$2" ]; then continue; fi
		case $(awk '$1 == "flags:" {print $2}' "/proc/$1/fdinfo/${f##*/}" 2>/dev/null) in
		*[1256]) echo "${f##*/}"; return 0 ;;
		esac
	done
	return 1
}

# the database holds its table and a journal segment on the lab's disks, and writes its log to the logs disk; sets logfd
# shellcheck disable=SC2034
db_files() {
	{ fd_on "$1" '*/table.dat' "$(dm_dev db)" >/dev/null && fd_on "$1" '*/wal-*.seg' "$(dm_dev wal)" >/dev/null &&
		logfd=$(log_fd "$1" "$(dm_dev logs)"); } ||
		{ echo "the database must hold table.dat and a journal segment on the lab's disks, and a log file open for writing on the log volume" >&2; return 1; }
}

# pinned FILE MOUNT: FILE is as lab start wrote it: last changed within 120 s after MOUNT's filesystem was made
pinned() {
	awk -v f="$(stat -c %.9Z "$1" 2>/dev/null || echo 0)" -v m="$(stat -c %.9W "$2" 2>/dev/null || echo 0)" \
		'BEGIN {exit !(m + 0 > 0 && f + 0 >= m + 0 && f - m < 120)}' ||
		{ echo "$1 is not as lab start left it; run: mira lab reset" >&2; return 1; }
}

# progress PID LOGFD: log position, bytes written, heartbeat
# shellcheck disable=SC2034
progress() {
	p=$(awk '$1 == "pos:" {print $2}' "/proc/$1/fdinfo/$2" 2>/dev/null)
	w=$(awk '$1 == "wchar:" {print $2}' "/proc/$1/io" 2>/dev/null)
	b=$(sed -n 's/.* beat=\([0-9]*\)$/\1/p' /run/m8/db.stat 2>/dev/null)
}

# commits P0 P1 W0 W1: log lines of 64 bytes, never more than the 8 KiB writes that go with them
commits() {
	l=$((($2 - $1) / 64))
	k=$((($4 - $3) / 8192))
	[ "$k" -ge "$l" ] || l=$k
	echo "$l"
}
