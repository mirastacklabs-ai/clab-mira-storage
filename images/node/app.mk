# SPDX-License-Identifier: Apache-2.0
# Builds every *.c of the current directory: make -f /usr/local/share/mira-storage/app.mk -C <dir> install
CFLAGS = -O1 -g -Wall -Wextra -D_GNU_SOURCE
BINS := $(patsubst %.c,%,$(wildcard *.c))

.PHONY: all install
all: $(BINS)

%: %.c
	$(CC) $(CFLAGS) -o $@ $<

install: $(BINS)
	install -m 755 $(BINS) /usr/local/bin/
