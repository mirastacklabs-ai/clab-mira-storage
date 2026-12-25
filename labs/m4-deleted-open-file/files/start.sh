#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m4
d=/var/log/app
mkdir -p /root/results /run/mira "$d" "$t"

if [ ! -f "$t/starttime" ]; then
	dev=$(ms_disk logs 256)
	mkfs.ext4 -q -F -L logs "$dev"
	mount "$dev" "$d"

	rm -rf /root/m4-src
	cp -r /opt/lab/src /root/m4-src
	make -s -f /usr/local/share/mira-storage/app.mk -C /root/m4-src install
	install -m 755 /opt/lab/m4-rotate /usr/local/bin/m4-rotate

	# 0 to 5 more open files, so the log's descriptor number differs from start to start
	extra=$(($(od -An -N1 -tu1 /dev/urandom) % 6))
	(
		n=3
		while [ "$n" -lt $((3 + extra)) ]; do
			eval "exec $n</dev/null"
			n=$((n + 1))
		done
		exec setsid -f m4-svc --log "$d/app.log" --pidfile "$d/m4-svc.pid" --prefill 190 --rate 64 \
			</dev/null >>/var/log/m4-svc.log 2>&1
	)
	i=0
	until [ -s "$d/m4-svc.pid" ] && [ "$(stat -c %s "$d/app.log")" -ge $((190 * 1048576)) ]; do
		i=$((i + 1))
		[ "$i" -le 300 ] || { echo "m4-svc did not start" >&2; cat /var/log/m4-svc.log >&2; exit 1; }
		sleep 0.2
	done
	start=$(awk '{print $22}' "/proc/$(cat "$d/m4-svc.pid")/stat")

	sh /usr/local/bin/m4-rotate "$d"
	printf '%s\n' "$start" >"$t/starttime"
	chmod 0400 "$t/starttime"
fi

touch /run/mira/ready
