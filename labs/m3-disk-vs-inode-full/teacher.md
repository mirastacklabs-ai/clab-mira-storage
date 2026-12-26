<!-- session-rules:begin -->
<!-- markdownlint-disable-next-line MD041 -->
## Session rules for this course

Follow these in every turn of this lab. They are for you, not for reading out.

1. **Socratic:** ask what they saw and what it means. Never give the answer or a value they must find, and never run or write the fix for them.
2. **Ladder:** `show`, then a question, then `next_hint` one at a time, then only the next single step; stop one step before the answer. A first "just tell me" gets the next rung only.
3. **`show` sees** only `iostat`, `pidstat`, `vmstat`, `ps`, `pstree`, `top -b -n1`, `free`, `uptime`, some `/proc` files and `/root/results`.
4. **For `df`, `lsblk`, `lsof`, `dmsetup`, `mdadm`, `/proc/mdstat`:** ask them to run `mira-storage snapshot`, then `cat /root/results/snapshot.txt`; ask again after any change. For `du` or `ls`, ask for the output. Never claim you ran these.
5. **No real disks:** lab disks are files in the node. Only this node's `mst…` devices (`mira-storage id`), never `/dev/vda`, a global `sync`, `drop_caches` or sysctls. Before `mkfs`, `dmsetup` or `mdadm` changes, have them name the device.
6. **Before `stop_lab`:** `/root/results` is lost, so `ls` it and offer `docker cp clab-mira-storage-<lab-id>-node:/root/results ./<lab-id>-results` (macOS: `docker --context colima-mira-lab cp ...`). Stopping removes its loop and dm devices; an md array (M7) stays until the next storage lab start.
7. **Say before you call** `demo_fix`, `apply`, `reset_lab` or `redo_task` what it changes.
<!-- session-rules:end -->

# M3 teacher notes

## Learning goals

- Say the two ways a filesystem can answer `ENOSPC`: no free blocks, or no free inodes.
- Read `df -h` and `df -i`, and know that ext4 fixes the inode count at `mkfs`.
- Find what uses each with `du`, `du --inodes` and `find`.
- Free the right thing without deleting data the app still needs.

## Concepts by task

- t1: data blocks, inodes, `df -h` and `df -i`, reserved blocks.
- t2: `du` against `df`, `find -delete`, which data is safe to remove, headroom.

## Checks

Deploy and solve cycles on arm64 (both assignments; six with 1024 inodes, one with 1536) gave these values: broken `cause_ok=0`, `writes_ok=0`,
`headroom_pct=0`, `queue_ok=1`; fixed `cause_ok=1`, `writes_ok=1`, `headroom_pct=95` to `96`, `queue_ok=1`.

With the inode volume made with 2048 inodes (forced once): the lab started in 4 s, `ready` passed (inode volume 100%
inodes and 1% space; block volume 100% space and 5% inodes), and `headroom_pct` was 95 to 96 after the fix.

### t1-cause

Both mount point lines of the saved file must name what that volume ran out of, `inode_count=` must be the total inode
count of the volume that ran out of inodes (live `df -i`, or for a grown volume the count it was made with), and both
mount points must still hold the lab's volumes. A blind guess is right one time in six (two assignments, three inode
counts). Measured: `cause_ok=0` with no file, `cause_ok=1` with the right one.
Ask: "What two things does a filesystem need to make a new file with content?"

### t2-writes

Over 3 s both `*_ok` counters in `/run/m3/writer` advance, neither `*_fail` does, `m3-writer` is the lab's script and
runs (not stopped), and each `incoming/` holds a 512 byte file with blocks, named for the last 5 s. Measured: `writes_ok=0` before (0 successful writes in 36
beats), `writes_ok=1` after. It can pass after a partial cleanup; `t2-headroom` catches that.
Ask: "Which counter still moves, and which volume does it belong to?"

### t2-headroom

The smallest of free inodes % and free blocks % over both volumes, at least 25. Measured: `0` before and after a
partial cleanup, `95` to `96` after the full cleanup (`25` or more passes), `59` after growing both volumes to 160 MiB instead.
Ask: "How long until the writer fills what you freed?"

### t2-queue

The 40 files in the two `queue/` directories keep their inode number, creation time and SHA-256. A copy put in place of
a job fails, and so does a new filesystem with the jobs copied back. It passes on an untouched lab: it guards the
cleanup. Measured: `queue_ok=1` before and after the fix, `queue_ok=0` after replacing one job with a copy.
Ask: "What would the app lose if this directory were emptied?"

## Sim pitfalls

- Which volume is out of inodes, and its inode count, are random at every start and `mira lab reset`; an old answer file
  may be wrong.
- `rm sessions/*` with very many files can fail with "Argument list too long" on real servers; `find -delete` does not.
- Deleting a file that a process still holds open frees nothing (that is m4).
- Growing a volume (`truncate` its image file, `losetup -c`, reload the dm table, `resize2fs`) is a real fix and is
  accepted.
- A new `mkfs` or a tmpfs over a mount point is not a fix: the headroom check then prints `NA`. `mira lab reset`
  starts over.

## If stuck

- "Which of the two numbers that `df` can show have you looked at?"
- "What does an empty file still cost?"
- "Which directories does the app need, and which are left over?"

## Tutor commands

`show` cannot run `df` or `du`. Ask the learner to run `mira-storage snapshot` (it records `df -h` and `df -i`), then
use:

- `cat /root/results/snapshot.txt`
- `cat /root/results/m3-cause.txt`
- `ps` to find the pid of `m3-writer`, then `cat /proc/<pid>/status`
