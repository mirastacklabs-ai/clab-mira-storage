#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m2
a=/srv/app
mkdir -p /root/results /run/mira /run/m2 "$a" "$t"

if [ ! -f "$t/ledger_ino" ]; then
	dev=$(ms_disk app 64)
	mkfs.ext4 -q -F -L app "$dev"
	mount "$dev" "$a"

	for v in v1.4.1 v1.4.2; do
		mkdir -p "$a/releases/$v/conf" "$a/releases/$v/data"
		printf 'release=%s\n' "$v" >"$a/releases/$v/conf/app.conf"
	done
	mkdir -p "$a/shared"

	l=$a/releases/v1.4.2/data/ledger
	seq 1 50 | sed 's/^/seq=/' >"$l"
	ln "$l" "$a/shared/ledger"
	sleep 0.2
	printf 'host=db.internal\nport=5432\n' >"$a/shared/db.conf"
	printf 'token=not-a-real-secret\n' >"$a/shared/secrets.conf"
	cp "$a/shared/ledger" /tmp/l
	rm "$a/shared/ledger"
	cp /tmp/l "$a/shared/ledger"
	rm /tmp/l
	seq 51 60 | sed 's/^/seq=/' >>"$l"

	ln -s releases/v1.4.3 "$a/current"
	ln -s ../shared/secrets.conf "$a/releases/v1.4.2/conf/secrets.conf"
	ln -s /var/log/m2-app "$a/logs"
	ln -s "$a/shared/db.conf" "$a/releases/v1.4.2/conf/db.conf"
	ln -s releases/v1.4.1 "$a/previous"

	printf '%s\n' "$a/current" "$a/releases/v1.4.2/conf/secrets.conf" "$a/logs" >"$t/broken"
	ms_majmin "$dev" >"$t/app_dev"
	stat -c %i "$l" >"$t/ledger_ino"
	chmod 0400 "$t/broken" "$t/app_dev" "$t/ledger_ino"
fi

install -m 755 /opt/lab/m2-app /usr/local/bin/m2-app
pgrep -x m2-app >/dev/null || setsid -f /usr/local/bin/m2-app </dev/null >>/var/log/m2-service.log 2>&1

touch /run/mira/ready
