# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Device helper for the storage labs: . /usr/local/lib/mira-storage.sh
# loop, dm and md devices live in the VM's kernel, not in the node. Every one made here is named or backed by this
# node's id, and is held by an ms-hold process with removal already requested, so it goes away when the node dies.
# Functions have ( ) bodies, so their variables stay private.

MS_RUN=/run/mira-storage
MS_STORE=/var/lib/mira-storage
MS_HOLD=/usr/local/libexec/mira-storage/ms-hold
export MDADM_NO_UDEV=1

ms_err() { printf 'mira-storage: %s\n' "$*" >&2; }

ms_id() (
	f=$MS_RUN/id
	mkdir -p "$MS_RUN"
	if [ ! -s "$f" ]; then
		if mkdir "$f.lock" 2>/dev/null; then
			h=$(sed -n 's|.*containers/\([0-9a-f]\{64\}\)/hostname.*|\1|p' /proc/self/mountinfo | head -n1 | cut -c1-12)
			[ -n "$h" ] || h=$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')
			printf 'mst%s\n' "$h" >"$f.tmp" && mv "$f.tmp" "$f"
			rmdir "$f.lock"
		else
			i=0
			while [ ! -s "$f" ] && [ "$i" -lt 50 ]; do
				sleep 0.1
				i=$((i + 1))
			done
		fi
	fi
	[ -s "$f" ] || { ms_err "no id in $f"; return 1; }
	cat "$f"
)

ms_dir() (
	d=$MS_STORE/$(ms_id) || return 1
	mkdir -p "$d" && chmod 0700 "$d" && printf '%s\n' "$d"
)

# NAME -> <id>-NAME; a full name is returned as it is.
_ms_full() (
	case $1 in
	mst????????????-*) printf '%s\n' "$1" ;;
	*) id=$(ms_id) || return 1; printf '%s-%s\n' "$id" "$1" ;;
	esac
)

_ms_checkname() {
	case $1 in
	'' | *[!a-z0-9-]*) ms_err "bad name '$1' (use a-z, 0-9, -)"; return 1 ;;
	esac
	[ "${#1}" -le 24 ] || { ms_err "name '$1' is longer than 24"; return 1; }
}

ms_majmin() (
	d=$1
	if [ -b "$d" ]; then
		# shellcheck disable=SC2046
		set -- $(stat -L -c '%t %T' "$d")
		printf '%d:%d\n' "0x$1" "0x$2"
		return 0
	fi
	k=${d##*/}
	if [ -r "/sys/class/block/$k/dev" ]; then
		cat "/sys/class/block/$k/dev"
		return 0
	fi
	for n in /sys/block/dm-*/dm/name; do
		if [ -r "$n" ] && [ "$(cat "$n")" = "$k" ]; then
			cat "${n%/dm/name}/dev"
			return 0
		fi
	done
	ms_err "no block device '$d'"
	return 1
)

ms_sysname() (
	m=$(ms_majmin "$1") || return 1
	p=$(readlink -f "/sys/dev/block/$m") || return 1
	printf '%s\n' "${p##*/}"
)

ms_node() (
	d=$1
	if [ ! -b "$d" ]; then
		case $d in
		/dev/mapper/*) dmsetup mknodes "${d##*/}" >/dev/null || return 1 ;;
		*)
			m=$(cat "/sys/class/block/${d##*/}/dev") || return 1
			mkdir -p "${d%/*}"
			mknod "$d" b "${m%:*}" "${m#*:}" 2>/dev/null || [ -b "$d" ] || return 1
			;;
		esac
	fi
	printf '%s\n' "$d"
)

# Keep DEV open for as long as the node lives.
_ms_hold() (
	exec <"$1" || return 1
	cd / && setsid -f "$MS_HOLD" infinity >/dev/null 2>&1
)

# The loop device backing FILE, if any.
_ms_loopof() (
	for b in /sys/block/loop*/loop/backing_file; do
		if [ -r "$b" ] && [ "$(cat "$b" 2>/dev/null)" = "$1" ]; then
			k=${b#/sys/block/}
			printf '/dev/%s\n' "${k%%/*}"
			return 0
		fi
	done
	return 1
)

ms_loop() (
	_ms_checkname "$1" || return 1
	img=$(ms_dir)/$1.img || return 1
	if d=$(_ms_loopof "$img"); then
		ms_node "$d"
		return
	fi
	[ -f "$img" ] || truncate -s "${2}M" "$img" || return 1
	i=0
	dio=on
	while [ "$i" -lt 10 ]; do
		i=$((i + 1))
		d=$(losetup -f) || return 1
		# "/dev/loop8 (lost)": the VM has the device, this node has no node for it yet
		d=${d%% *}
		ms_node "$d" >/dev/null 2>&1 || mknod "$d" b 7 "${d#/dev/loop}" 2>/dev/null || [ -b "$d" ] || return 1
		if losetup --direct-io="$dio" "$d" "$img" 2>/dev/null; then
			_ms_hold "$d" || { losetup -d "$d"; return 1; }
			# in use, so this only sets autoclear
			losetup -d "$d" || return 1
			printf '%s\n' "$d"
			return 0
		fi
		# another node took it, or the filesystem refuses direct I/O
		[ "$i" -lt 5 ] || dio=off
	done
	ms_err "could not attach a loop device to $img"
	return 1
)

ms_dm() (
	_ms_checkname "$1" || return 1
	n=$(_ms_full "$1") || return 1
	if ! dmsetup info "$n" >/dev/null 2>&1; then
		dmsetup create "$n" --noudevsync --table "$2" || return 1
		dmsetup mknodes "$n" || return 1
		_ms_hold "/dev/mapper/$n" || { dmsetup remove --noudevsync "$n"; return 1; }
		dmsetup remove --noudevsync --deferred "$n" || return 1
	fi
	ms_node "/dev/mapper/$n"
)

ms_linear() (
	s=$(blockdev --getsz "$2") || return 1
	m=$(ms_majmin "$2") || return 1
	ms_dm "$1" "0 $s linear $m 0"
)

ms_disk() (
	_ms_checkname "$1" || return 1
	l=$(ms_loop "$1-l" "$2") || return 1
	ms_linear "$1" "$l"
)

# ms_rm NAME: remove one of this node's disks or dm devices, mounted or not. Missing: nothing to do.
ms_rm() (
	set +e
	_ms_checkname "$1" || return 1
	n=$(_ms_full "$1") || return 1
	img=$(ms_dir)/$1-l.img || return 1
	left=0
	if dmsetup info "$n" >/dev/null 2>&1; then
		m=$(ms_majmin "/dev/mapper/$n") || return 1
		for h in "/sys/dev/block/$m"/holders/*; do
			[ ! -e "$h" ] || { ms_err "'$1' is in use by ${h##*/} (RAID array or stacked device)"; return 1; }
		done
		_ms_umount "$m"
		_ms_unhold "/dev/mapper/$n"
		i=0
		while dmsetup info "$n" >/dev/null 2>&1 && [ "$i" -lt 25 ]; do
			sleep 0.2
			i=$((i + 1))
		done
		if dmsetup info "$n" >/dev/null 2>&1; then
			dmsetup remove --noudevsync --force "$n" >&2
			! dmsetup info "$n" >/dev/null 2>&1 || left=$((left + 1))
		fi
	fi
	if [ "$left" = 0 ] && l=$(_ms_loopof "$img"); then
		_ms_unhold "$l"
		i=0
		while _ms_loopof "$img" >/dev/null && [ "$i" -lt 25 ]; do
			sleep 0.2
			i=$((i + 1))
		done
		if l=$(_ms_loopof "$img"); then
			ms_node "$l" >/dev/null && losetup -d "$l" >&2
			! _ms_loopof "$img" >/dev/null || left=$((left + 1))
		fi
	fi
	# a later disk of the same name starts blank
	[ "$left" != 0 ] || rm -f "$img"
	printf 'rm %s left=%s\n' "$1" "$left"
	[ "$left" = 0 ]
)

ms_target() (
	n=$(_ms_full "$1") || return 1
	t=$(dmsetup table "$n") || return 1
	printf '%s\n' "$t" | awk 'NR == 1 {print $3}'
)

ms_backing() (
	n=$(_ms_full "$1") || return 1
	t=$(dmsetup table "$n") || return 1
	printf '%s\n' "$t" | awk 'NR == 1 {for (i = 4; i <= NF; i++) if ($i ~ /^[0-9]+:[0-9]+$/) {print $i; f = 1; exit}}
		END {exit !f}'
)

# --nolockfs: a swap never flushes the filesystem on top.
ms_retable() (
	n=$(_ms_full "$1") || return 1
	dmsetup suspend --noudevsync --nolockfs "$n" || return 1
	rc=0
	dmsetup reload "$n" --table "$2" || rc=1
	dmsetup resume --noudevsync "$n" || rc=1
	[ "$rc" = 0 ] && ms_target "$n"
)

# ms_md NAME LEVEL DEV...
ms_md() (
	_ms_checkname "$1" || return 1
	n=$(_ms_full "$1") || return 1
	level=$2
	shift 2
	link=/dev/md/$n
	if [ -b "$link" ]; then
		printf '%s\n' "$link"
		return 0
	fi
	mkdir -p /dev/md
	i=0
	while [ "$i" -lt 20 ]; do
		num=$((127 - i))
		i=$((i + 1))
		[ ! -e "/sys/block/md$num" ] || continue
		[ -b "/dev/md$num" ] || mknod "/dev/md$num" b 9 "$num" || return 1
		if mdadm --create "/dev/md$num" --run --quiet --level="$level" --raid-devices="$#" --metadata=1.2 \
			--bitmap=none --homehost='<none>' --name="$n" "$@" >&2; then
			ln -sfn "../md$num" "$link"
			printf '%s\n' "$link"
			return 0
		fi
		# another node took the number
		[ -e "/sys/block/md$num" ] || break
	done
	ms_err "could not create the array $n"
	return 1
)

ms_stat() (
	k=$(ms_sysname "$1") || return 1
	awk '{printf "rios=%d rticks=%d wios=%d wticks=%d inflight=%d\n", $1, $4, $5, $8, $9}' "/sys/block/$k/stat"
)

# ms_await DEV SECS [N]: best (lowest) average I/O time over N intervals of SECS.
ms_await() (
	k=$(ms_sysname "$1") || return 1
	secs=$2
	count=${3:-3}
	best=NA
	i=0
	while [ "$i" -lt "$count" ]; do
		i=$((i + 1))
		a=$(awk '{print $1 + $5, $4 + $8}' "/sys/block/$k/stat")
		sleep "$secs"
		b=$(awk '{print $1 + $5, $4 + $8}' "/sys/block/$k/stat")
		best=$(echo "$a $b $best" | awk '{n = $3 - $1; if (n >= 5) {v = ($4 - $2) / n;
			if ($5 == "NA" || v < $5 + 0) {printf "%.2f", v; exit}}; printf "%s", $5}')
	done
	printf 'await_ms=%s\n' "$best"
)

# --all: any node's devices; ID: that node's.
_ms_match() {
	case $2 in
	--all) case $1 in mst????????????-* | "$MS_STORE"/mst????????????/*) return 0 ;; esac ;;
	*) case $1 in "$2"-* | "$MS_STORE/$2"/*) return 0 ;; esac ;;
	esac
	return 1
}

ms_list() (
	want=${1:-}
	[ -n "$want" ] || want=$(ms_id) || return 1
	for b in /sys/block/loop*/loop/backing_file; do
		[ -r "$b" ] || continue
		f=$(cat "$b" 2>/dev/null) || continue
		_ms_match "$f" "$want" || continue
		k=${b#/sys/block/}
		printf 'loop /dev/%s %s\n' "${k%%/*}" "$f"
	done
	for p in /sys/block/dm-*/dm/name; do
		[ -r "$p" ] || continue
		n=$(cat "$p" 2>/dev/null) || continue
		_ms_match "$n" "$want" || continue
		t=$(dmsetup table "$n" 2>/dev/null | awk 'NR == 1 {print $3}')
		o=$(dmsetup info -c --noheadings -o open "$n" 2>/dev/null | tr -d ' ')
		printf 'dm %s /dev/mapper/%s %s %s\n' "$n" "$n" "${t:-none}" "${o:-0}"
	done
	for p in /sys/block/md*/md; do
		[ -d "$p" ] || continue
		md=${p%/md}
		slaves=
		ours=
		for s in "$md"/slaves/*; do
			[ -e "$s" ] || continue
			s=${s##*/}
			slaves=$slaves${slaves:+,}$s
			n=$(cat "/sys/block/$s/dm/name" 2>/dev/null || cat "/sys/block/$s/loop/backing_file" 2>/dev/null) || n=
			if _ms_match "$n" "$want"; then ours=1; fi
		done
		[ -n "$ours" ] || continue
		md=${md##*/}
		printf 'md %s /dev/%s %s %s\n' "$md" "$md" "$(cat "$p/array_state")" "$slaves"
	done
)

# ids that appear in `ms_list --all`; md lines have none of their own (their slaves are listed).
_ms_ids() {
	ms_list --all | sed -n "s|.*\(mst[0-9a-f]\{12\}\).*|\1|p" | sort -u
}

# major:minor of every device of ID.
_ms_devs() (
	ms_list "$1" | while read -r type a b _; do
		case $type in
		loop) ms_majmin "$a" ;;
		dm) ms_majmin "$a" ;;
		md) ms_majmin "$b" ;;
		esac
	done 2>/dev/null
)

# Kill this node's holders of DEV (all of them without an argument).
_ms_unhold() (
	set +e
	want=${1:+$(ms_majmin "$1")}
	for p in $(pgrep -x ms-hold); do
		if [ -n "$want" ]; then
			# shellcheck disable=SC2046
			set -- $(stat -L -c '%t %T' "/proc/$p/fd/0" 2>/dev/null)
			[ "$#" = 2 ] || continue
			[ "$(printf '%d:%d' "0x$1" "0x$2")" = "$want" ] || continue
		fi
		kill "$p" 2>/dev/null
	done
	return 0
)

# Mount targets of the devices "major:minor"..., deepest first.
_ms_mounts() (
	devs=" $(echo "$1" | tr '\n' ' ') "
	findmnt -rn -o MAJ:MIN,TARGET | while read -r m t; do
		case $devs in *" $m "*) printf '%b\n' "$t" ;; esac
	done | sort -r
)

_ms_umount() (
	set +e
	_ms_mounts "$1" | while read -r t; do
		umount "$t" 2>/dev/null || umount -l "$t"
	done
)

_ms_ppid() {
	awk '/^PPid:/ {print $2}' "/proc/$1/status" 2>/dev/null
}

# "pid/comm ..." of the processes using the filesystem at TARGET. This process and its parents do not count; with
# "parents" given, those from the top shell up do.
_ms_users() (
	self=" "
	p=$(sh -c 'echo $PPID')
	while [ "${p:-0}" -gt 0 ]; do
		[ "$p" != "$$" ] || [ -z "${2:-}" ] || break
		self="$self$p "
		p=$(_ms_ppid "$p")
	done
	users=
	IFS=' '
	for p in $(fuser -m "$1" 2>/dev/null); do
		case $self in *" $p "*) continue ;; esac
		c=$(cat "/proc/$p/comm" 2>/dev/null) || continue
		users=$users${users:+ }$p/$c
	done
	printf '%s' "$users"
)

_ms_busy() {
	printf 'teardown could not unmount %s: in use by %s. Stop the process using it, then run teardown again.\n' "$1" "$2"
}

# Unmount the devices "major:minor"..., never lazily. Nothing is unmounted while another process uses any of them;
# a umount that this shell or a parent blocks fails below.
_ms_unmount() (
	set +e -f
	targets=$(_ms_mounts "$1")
	IFS='
'
	busy=0
	for t in $targets; do
		u=$(_ms_users "$t")
		[ -z "$u" ] || { _ms_busy "$t" "$u"; busy=1; }
	done
	[ "$busy" = 0 ] || return 1
	for t in $targets; do
		umount "$t" 2>/dev/null && continue
		u=$(_ms_users "$t" parents)
		_ms_busy "$t" "${u:-unknown}"
		return 1
	done
)

# What teardown ID leaves behind when it gives up.
_ms_left() {
	ms_list "$1" | sed 's/^/teardown left: /'
	printf 'teardown id=%s left=%s\n' "$1" "$(ms_list "$1" | grep -c .)"
}

ms_teardown() (
	set +e
	own=$(ms_id) || return 1
	id=${1:-$own}
	case $id in
	mst????????????) ;;
	*) ms_err "bad id '$id'"; return 1 ;;
	esac
	# our subshells must not be the reason a filesystem is busy
	cd / || return 1
	_ms_unmount "$(_ms_devs "$id")" || { _ms_left "$id"; return 1; }
	stuck=$(ms_list "$id" | while read -r type name dev _ slaves; do
		[ "$type" = md ] || continue
		ms_node "$dev" >/dev/null || continue
		mdadm --stop "$dev" >&2 || { echo "$dev"; continue; }
		rm -f "/dev/md/$id"-*
		for s in $(echo "$slaves" | tr ',' ' '); do
			if n=$(cat "/sys/block/$s/dm/name" 2>/dev/null); then s=/dev/mapper/$n; else s=/dev/$s; fi
			ms_node "$s" >/dev/null && mdadm --zero-superblock "$s" >/dev/null 2>&1
		done
	done)
	# Removing the disks under a running array would break it, and dropping their holders would make this node look
	# dead to another node's sweep: leave them all.
	if [ -n "$stuck" ]; then
		for dev in $stuck; do
			printf 'teardown could not stop %s: it is in use. Stop the process using it, then run teardown again.\n' "$dev"
		done
		_ms_left "$id"
		return 1
	fi
	[ "$id" != "$own" ] || _ms_unhold
	i=0
	while [ -n "$(ms_list "$id")" ] && [ "$i" -lt 50 ]; do
		sleep 0.2
		i=$((i + 1))
	done
	# whatever is left: dm first (twice, for stacked tables), then loops
	for _ in 1 2; do
		ms_list "$id" | while read -r type name _; do
			[ "$type" = dm ] && dmsetup remove --noudevsync --force "$name" >&2
		done
	done
	ms_list "$id" | while read -r type dev _; do
		[ "$type" = loop ] && ms_node "$dev" >/dev/null && losetup -d "$dev" >&2
	done
	left=$(ms_list "$id" | grep -c .)
	ms_list "$id" | sed 's/^/teardown could not remove: /'
	printf 'teardown id=%s left=%s\n' "$id" "$left"
	[ "$left" = 0 ]
)

# True when the dm device NAME has no opener but the kernel's own stacking (md): its node's ms-hold is gone.
_ms_unheld() (
	open=$(dmsetup info -c --noheadings -o open "$1" 2>/dev/null | tr -d ' ')
	k=$(ms_sysname "/dev/mapper/$1") || return 1
	users=0
	for h in "/sys/block/$k"/holders/*; do
		[ ! -e "$h" ] || users=$((users + 1))
	done
	[ "${open:-x}" = "$users" ]
)

# True when ID, which has no md array, has loops that no live node can account for: every loop was attached by hand
# (ms_loop's have autoclear set, so they never outlive their node), none carries a mounted filesystem, and no dm device
# of ID is held. Anything unreadable counts as alive.
_ms_stray() (
	list=$(ms_list "$1")
	loops=$(printf '%s\n' "$list" | awk '$1 == "loop" {print $2}')
	[ -n "$loops" ] || return 1
	for l in $loops; do
		k=${l##*/}
		[ "$(cat "/sys/block/$k/loop/autoclear" 2>/dev/null)" = 0 ] || return 1
		[ ! -e "/sys/fs/ext4/$k" ] || return 1
	done
	for n in $(printf '%s\n' "$list" | awk '$1 == "dm" {print $2}'); do
		_ms_unheld "$n" || return 1
	done
)

# Remove the devices of nodes that are gone. Loop and dm devices made by the helper go away by themselves. An md array
# does not, and it keeps its legs: its node is gone when none of its dm devices is held by anyone, so build arrays on
# dm devices (ms_disk), not on bare loops. A loop attached by hand stays too (_ms_stray).
ms_sweep() (
	set +e
	own=$(ms_id) || return 1
	dead=
	left=0
	for id in $(_ms_ids); do
		[ "$id" != "$own" ] || continue
		list=$(ms_list "$id")
		if printf '%s\n' "$list" | grep -q '^md '; then
			# only dm devices show whether they are held: without one, assume the node is alive
			dms=$(printf '%s\n' "$list" | awk '$1 == "dm" {print $2}')
			[ -n "$dms" ] || continue
			held=
			for n in $dms; do
				_ms_unheld "$n" || held=1
			done
			[ -z "$held" ] || continue
		else
			# look twice: a live ms_loop sets autoclear a moment after it attaches
			_ms_stray "$id" || continue
			sleep 2
			_ms_stray "$id" || continue
		fi
		dead=$dead${dead:+,}$id
		ms_teardown "$id" >&2 || left=$((left + $(ms_list "$id" | grep -c .)))
	done
	printf 'sweep dead=%s left=%s\n' "${dead:-none}" "$left"
)

ms_holders() {
	printf 'holders=%s\n' "$(pgrep -c -x ms-hold)"
}
