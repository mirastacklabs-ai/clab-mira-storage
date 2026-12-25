#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Ready probe: the lab has reached its starting state.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
t=/run/mira-storage/m3

test -f /run/mira/ready && [ "$(ms_holders | cut -d= -f2)" -ge 4 ] || exit 1
grep -qE 'spool_fail=[1-9]' /run/m3/writer && grep -qE 'cache_fail=[1-9]' /run/m3/writer || exit 1

pick=$(cat "$t/pick") || exit 1
while read -r mnt _ majmin _; do
	# shellcheck disable=SC2046
	set -- $(df --output=ipcent,pcent "$mnt" | tail -n1 | tr -d '%')
	if [ "$majmin" = "$pick" ]; then
		[ "$1" = 100 ] && [ "$2" -lt 50 ] || exit 1
	else
		[ "$2" = 100 ] && [ "$1" -lt 50 ] || exit 1
	fi
done <"$t/vols"
