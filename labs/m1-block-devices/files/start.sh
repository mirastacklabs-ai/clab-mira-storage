#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Deploy-time setup.
set -eu
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh

t=/run/mira-storage/m1
mkdir -p /root/results /run/mira /srv/data "$t"

if [ ! -f "$t/dev" ]; then
	dev=$(ms_disk data 256)
	wipefs -a "$dev" >/dev/null
	ms_disk spare 128 >/dev/null
	printf '# <device spec> <mount point> <type> <options> <dump> <pass>\n' >/etc/fstab
	printf '%s\n' "$dev" >"$t/dev"
	ms_majmin "$dev" >"$t/majmin"
	chmod 0400 "$t/dev" "$t/majmin"
fi

touch /run/mira/ready
