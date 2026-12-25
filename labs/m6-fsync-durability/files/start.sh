#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m6
src=/root/m6-fsync-durability-src
mkdir -p /root/results /run/mira /run/m6 /srv/ledger "$t"

dev=$(ms_disk ledger 128)
if [ ! -f "$t/majmin" ]; then
	mkfs.ext4 -q -F -L ledger "$dev"
	mount -o commit=60 "$dev" /srv/ledger
	touch /srv/ledger/ledger.dat
	sync -f /srv/ledger
	[ -d "$src" ] || cp -r /opt/lab/src "$src"
	make -s -f /usr/local/share/mira-storage/app.mk -C "$src" install
	install -m 755 /opt/lab/m6-crash /usr/local/bin/m6-crash
	install -D -m 755 /usr/local/bin/m6-ledger /usr/local/share/m6/m6-ledger.orig
	sha256sum /usr/local/bin/m6-ledger | cut -d' ' -f1 >"$t/bin0.sha"
	ms_majmin "$dev" >"$t/majmin"
	chmod 0400 "$t/bin0.sha" "$t/majmin"
fi
mountpoint -q /srv/ledger || mount -o commit=60 "$dev" /srv/ledger

touch /run/mira/ready
