# M3: Disk full vs inode full

Level: L2. The app on this machine stores small files on two volumes. Its writes fail with
`No space left on device` on both, yet `df -h` shows one of them mostly empty.

```sh
mira lab start storage/m3
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m3-disk-vs-inode-full-node bash
```

## Background

A filesystem hands out two separate things, and either can run out:

1. **Data blocks** hold file contents. `df -h` shows how many are used.
2. **Inodes** hold the description of a file: owner, size, where its blocks are. Every file and directory needs one,
   even an empty file. `df -i` shows how many are used.

Running out of either gives the same error, `ENOSPC`: "No space left on device".

ext4 fixes its number of inodes when the filesystem is made: `mkfs.ext4 -N <count>` sets it, `-i <bytes>` sets one
inode per so many bytes. It cannot add inodes later, except by growing the filesystem, which adds them along with the
new blocks. `dumpe2fs -h <device>` prints `Inode count` and `Free inodes`.

ext4 also keeps a share of the blocks (by default 5%, `mkfs.ext4 -m`) for root, so ordinary users can see a volume as
full while some blocks are still free.

`df` asks the filesystem for its totals. `du` adds up the files it finds: `du -sh <dir>` counts space, `du --inodes -s
<dir>` counts inodes, and `find <dir> -type f | wc -l` counts files.

The app is `m3-writer` (`/usr/local/bin/m3-writer`). Once a second it writes a 512 byte file into `incoming/` on each
volume and removes its files older than 10 s. It counts results in `/run/m3/writer` and logs some of its errors to
`/var/log/m3-writer.log`.

| Volume | Mounted on |
|---|---|
| `spool` | `/var/spool/app` |
| `cache` | `/var/lib/app/cache` |

The `queue/` directory on each volume holds the app's pending jobs. The `ms-hold` processes keep this lab's disks
alive: do not kill them.

## Task 1: Find why each volume refuses writes

Each volume ran out of one thing. Find out which, and save `/root/results/m3-cause.txt` with one line per volume, plus
the total number of inodes (used and free) of the volume that ran out of inodes:

```text
/var/spool/app=<inodes|blocks>
/var/lib/app/cache=<inodes|blocks>
inode_count=<total inodes of the volume that ran out of them>
```

## Task 2: Make the writes succeed again

Free space and inodes so that the app's writes succeed on both volumes, with room to spare: at least 25% of blocks
and of inodes free on each. Keep every file in `queue/`, and keep the volumes (no new filesystem).

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| ext4 block and inode accounting, `ENOSPC`, `df`, `du` | 1024 to 2048 inodes stand in for the millions of tiny files of a real server |
| The kernel block layer and device-mapper | The volumes are 64 MiB sparse files inside the node |
| | The lab has no dashboards |
