# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Shared by the checks: the service from lab start, found in the live process table.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

# major:minor of the log volume
vol() {
	ms_majmin "/dev/mapper/$(ms_id)-logs"
}

# pid of the service: the recorded start time, close to PID 1's, running and not stopped
svc_pid() {
	want=$(cat /run/mira-storage/m4/starttime) || return 1
	init=$(awk '{print $22}' /proc/1/stat)
	[ $((want - init)) -le $((60 * $(getconf CLK_TCK))) ] || return 1
	for p in $(pgrep -x m4-svc); do
		case $(awk '{print $3}' "/proc/$p/stat") in
		T | t | Z | X) continue ;;
		esac
		[ "$(awk '{print $22}' "/proc/$p/stat")" = "$want" ] || continue
		case $(readlink "/proc/$p/exe") in
		/usr/local/bin/m4-svc*) echo "$p" && return 0 ;;
		esac
	done
	return 1
}

# the descriptor of process $1 that is open on device $2
fd_on() {
	for f in /proc/"$1"/fd/*; do
		[ "$(stat -L -c '%Hd:%Ld' "$f" 2>/dev/null)" != "$2" ] || { echo "${f##*/}" && return 0; }
	done
	return 1
}
