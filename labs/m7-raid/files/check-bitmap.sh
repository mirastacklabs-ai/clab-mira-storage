#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t3-bitmap: where the array keeps its write-intent bitmap.
# shellcheck source=labs/m7-raid/files/array.sh
. /opt/lab/array.sh

v=NA
if array_ok; then v=$(cat "/sys/block/$m/md/bitmap/location" 2>/dev/null) || v=none; fi
printf 'bitmap=%s' "${v:-none}"
