#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m4
d=/var/log/app
mkdir -p /root/results /run/mira "$d" "$t"

if [ ! -f "$t/pid" ]; then
	dev=$(ms_disk logs 256)
	mkfs.ext4 -q -F -L logs "$dev"
	mount "$dev" "$d"

	rm -rf /root/m4-src
	cp -r /opt/lab/src /root/m4-src
	make -s -f /usr/local/share/mira-storage/app.mk -C /root/m4-src install
	install -m 755 /opt/lab/m4-rotate /usr/local/bin/m4-rotate

	setsid -f m4-svc --log "$d/app.log" --pidfile "$d/m4-svc.pid" --prefill 190 --rate 64 \
		</dev/null >>/var/log/m4-svc.log 2>&1
	i=0
	until [ -s "$d/m4-svc.pid" ] && [ "$(stat -c %s "$d/app.log")" -ge $((190 * 1048576)) ]; do
		i=$((i + 1))
		[ "$i" -le 100 ] || { echo "m4-svc did not start" >&2; cat /var/log/m4-svc.log >&2; exit 1; }
		sleep 0.2
	done
	pid=$(cat "$d/m4-svc.pid")
	fd=
	for f in /proc/"$pid"/fd/*; do
		[ "$(readlink "$f")" != "$d/app.log" ] || fd=${f##*/}
	done
	[ -n "$fd" ]
	awk '{print $22}' "/proc/$pid/stat" >"$t/starttime"
	printf '%s\n' "$fd" >"$t/fd"
	ms_majmin "$dev" >"$t/majmin"

	sh /usr/local/bin/m4-rotate "$d"
	printf '%s\n' "$pid" >"$t/pid"
	chmod 0400 "$t/pid" "$t/starttime" "$t/fd" "$t/majmin"
fi

touch /run/mira/ready
