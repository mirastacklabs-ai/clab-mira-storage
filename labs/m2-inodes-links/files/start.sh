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
	mkfs.ext4 -q -F -I 256 -L app "$dev"
	mount "$dev" "$a"

	n=$(($(od -An -N1 -tu1 /dev/urandom) % 40 + 3))
	pick=$(($(od -An -N1 -tu1 /dev/urandom) % 3))
	new=releases/v1.4.$n
	old=releases/v1.4.$((n - 1))
	for r in "$old" "$new"; do
		mkdir -p "$a/$r/conf" "$a/$r/data"
		printf 'release=%s\n' "${r#releases/}" >"$a/$r/conf/app.conf"
	done
	mkdir -p "$a/shared"

	l=$a/$new/data/ledger
	seq 1 50 | sed 's/^/seq=/' >"$l"
	ln "$l" "$a/shared/ledger"
	printf 'host=db.internal\nport=5432\n' >"$a/shared/db.conf"
	printf 'token=not-a-real-secret\n' >"$a/shared/secrets.conf"
	printf 'relay=mail.internal\n' >"$a/shared/mail.conf"
	ln -s "releases/v1.4.$((n + 1))" "$a/current"
	ln -s /var/log/m2-app "$a/logs"
	ln -s "$old" "$a/previous"
	i=0
	for c in db secrets mail; do
		if [ "$i" = "$pick" ]; then to=../shared/$c.conf; else to=$a/shared/$c.conf; fi
		ln -s "$to" "$a/$new/conf/$c.conf"
		i=$((i + 1))
	done

	sleep 3
	cp "$a/shared/ledger" /tmp/l
	rm "$a/shared/ledger"
	cp /tmp/l "$a/shared/ledger"
	rm /tmp/l
	seq 51 60 | sed 's/^/seq=/' >>"$l"

	for p in "$a/current" "$a/logs" "$a/previous" "$a/$new/conf"/db.conf "$a/$new/conf"/secrets.conf \
		"$a/$new/conf"/mail.conf; do
		printf '%s %s\n' "$p" "$(readlink "$p")"
	done >"$t/links"
	printf 'v1.4.%s\n' "$n" >"$t/ver"
	ms_majmin "$dev" >"$t/app_dev"
	stat -c %i "$l" >"$t/ledger_ino"
	chmod 0400 "$t/links" "$t/ver" "$t/app_dev" "$t/ledger_ino"
	root=$(stat -c %.9W "$a")
	{
		for p in "$l" "$a/current" "$a/logs" "$a/previous" "$a/$new/conf"/db.conf "$a/$new/conf"/secrets.conf \
			"$a/$new/conf"/mail.conf; do
			awk -v f="$(stat -c %.9W "$p")" -v m="$root" 'BEGIN {exit !(m + 0 > 0 && f + 0 >= m + 0 && f - m < 3)}' ||
				echo "setup too slow or no birth times: $p born $(stat -c %.9W "$p"), disk $root; run: mira lab reset"
		done
		for p in "$t/links" "$t/ver"; do
			awk -v f="$(stat -c %.9Z "$p")" -v m="$root" 'BEGIN {exit !(f + 0 >= m + 0 && f - m < 10)}' ||
				echo "setup too slow: $p changed $(stat -c %.9Z "$p"), disk $root; run: mira lab reset"
		done
	} >"$t/diag"
fi

install -m 755 /opt/lab/m2-app /usr/local/bin/m2-app
pgrep -x m2-app >/dev/null || setsid -f /usr/local/bin/m2-app </dev/null >>/var/log/m2-service.log 2>&1

if [ -s "$t/diag" ]; then
	cat "$t/diag"
else
	touch /run/mira/ready
fi
