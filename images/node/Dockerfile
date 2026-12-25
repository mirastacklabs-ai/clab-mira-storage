# SPDX-License-Identifier: Apache-2.0
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update && apt-get install -y --no-install-recommends \
      util-linux mount dmsetup mdadm e2fsprogs fio ioping sysstat lsof procps psmisc strace \
      gcc libc6-dev make file less vim-tiny tini \
    && rm -rf /var/lib/apt/lists/*
COPY mira-storage.sh /usr/local/lib/mira-storage.sh
COPY mira-storage /usr/local/bin/mira-storage
COPY mira-storage-init /usr/local/sbin/mira-storage-init
COPY app.mk /usr/local/share/mira-storage/app.mk
COPY mdadm.conf /etc/mdadm/mdadm.conf
RUN mkdir -p /usr/local/libexec/mira-storage /var/lib/mira-storage /run/mira-storage \
    && cp /bin/sleep /usr/local/libexec/mira-storage/ms-hold \
    && chmod 0644 /usr/local/lib/mira-storage.sh /usr/local/share/mira-storage/app.mk \
    && chmod 0755 /usr/local/bin/mira-storage /usr/local/sbin/mira-storage-init
LABEL org.opencontainers.image.source=https://github.com/mirastacklabs-ai/clab-mira-storage
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/usr/local/sbin/mira-storage-init"]
