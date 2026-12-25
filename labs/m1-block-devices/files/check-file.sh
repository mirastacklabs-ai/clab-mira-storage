#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-file: /srv/data/ready lives on the lab disk, not on the directory underneath it.
want=$(cat /run/mira-storage/m1/majmin)

if [ -f /srv/data/ready ] && [ "$(stat -c '%Hd:%Ld' /srv/data/ready)" = "$want" ]; then
	printf 'file_ok=1'
else
	echo "no /srv/data/ready on the new disk's filesystem" >&2
	printf 'file_ok=0'
fi
