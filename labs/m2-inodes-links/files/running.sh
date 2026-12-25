#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
bin=/usr/local/bin/m2-app

running() {
	for p in $(pgrep -x m2-app); do
		[ "$(cat "/proc/$p/comm" 2>/dev/null)" = m2-app ] || continue
		[ "$(tr '\0' '\n' <"/proc/$p/cmdline" 2>/dev/null | sed -n 2p)" = "$bin" ] || continue
		case $(sed -n 's/^State:[[:space:]]*\(.\).*/\1/p' "/proc/$p/status" 2>/dev/null) in
		R | S | D) ;;
		*) continue ;;
		esac
		for fd in "/proc/$p/fd"/*; do
			[ "$(readlink "$fd")" != "$bin" ] || return 0
		done
	done
	return 1
}
