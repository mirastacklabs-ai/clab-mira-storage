# Node image

`ghcr.io/mirastacklabs-ai/mira-storage-node:<course version>` is the one image every lab runs, for linux/amd64 and
linux/arm64. It holds tools and the course helper only; lab apps are compiled from `labs/<id>/files/src/` when the
lab starts.

| Package | Gives |
|---|---|
| util-linux, mount | `lsblk`, `losetup`, `blockdev`, `mount`, `findmnt` |
| dmsetup, mdadm, e2fsprogs | device-mapper, software RAID, `mkfs.ext4`, `e2fsck`, `debugfs` |
| fio, sysstat | load generation, `iostat`, `pidstat` |
| lsof, procps, psmisc, strace | `lsof`, `ps`, `top`, `fuser`, `strace` |
| gcc, libc6-dev, make | building the lab apps |
| tini | PID 1 |
| file, less, vim-tiny (`vi`) | editing and looking around |

## Changing the image

Only the course controller changes the image: every lab shares it. After a change run `make image image-smoke`.
