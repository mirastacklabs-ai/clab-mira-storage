#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-proof: the newest m6-crash run used the current, rebuilt program and lost nothing.
# shellcheck source=images/node/mira-storage.sh
. /usr/local/lib/mira-storage.sh
# shellcheck source=labs/m6-fsync-durability/files/crash-lib.sh
. /opt/lab/crash-lib.sh

check() {
	# reading a suspended disk would hang this check
	[ "$(dmsetup info -c --noheadings -o suspended "$(ms_id)-ledger" 2>/dev/null)" = Active ] ||
		{ echo "the ledger disk is suspended or gone" >&2; return 1; }
	line=$(tail -n1 /run/m6/crash.log 2>/dev/null)
	[ -n "$line" ] || { echo "m6-crash has not been run" >&2; return 1; }
	sum=$(sha256sum /usr/local/bin/m6-ledger | cut -d' ' -f1) || return 1
	bin0=$(cat /run/mira-storage/m6/bin0.sha) || return 1
	[ "$sum" != "$bin0" ] || { echo "the program has not been rebuilt" >&2; return 1; }
	r=${line%% *}
	r=${r#run=}
	case $r in '' | *[!0-9]*) return 1 ;; esac
	[ "$line" = "run=$r acked=200 survived=200 lost=0 bin=$sum" ] ||
		{ echo "the newest line is not a full, loss-free run of this program: $line" >&2; return 1; }
	# the entries are in the ledger now
	own_disk /srv/ledger/ledger.dat ledger || { echo "/srv/ledger is not the lab's ledger disk" >&2; return 1; }
	now=$(crash_count /srv/ledger/ledger.dat "$r" "/run/m6/acks.$r" 200)
	[ "$now" = "run=$r acked=200 survived=200 lost=0" ] ||
		{ echo "the ledger does not hold that run: $now" >&2; return 1; }
}

if check; then printf 'proof_ok=1'; else printf 'proof_ok=0'; fi
