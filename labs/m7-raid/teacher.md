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

# M7 teacher notes

## Learning goals

- Read the health of an md array from `/proc/mdstat`, `mdadm --detail` and `/sys/block/<md>/md/`.
- Say what degraded means for raid1: still serving, no redundancy left.
- Replace a failed member while the filesystem stays mounted.
- Say what a write-intent bitmap shortens, and what it does not.

## Concepts by task

- t1: RAID levels, md superblocks, array states, member roles.
- t2: fail, remove, add, recovery; why the filesystem does not notice.
- t3: resync against recovery, write-intent bitmaps.

## Checks

### t1-failed

The saved `array` must be this node's array, `failed` the member that failed (`leg0` or `leg1`, picked at each start), `state` `degraded`. The
member's names stay accepted after its disk is deleted. Measured: `failed_ok=0` before, `failed_ok=1` after.
Ask: "Which line of mdadm tells you this array is not all right?"

### t2-clean

Same array (block device sequence number and UUID), `degraded` 0, `sync_action` idle, two raid devices and `[2/2] [UU]` in
`/proc/mdstat`; one `in_sync` member is the disk that never failed and the other a plain disk of this node (one-line
linear table on a file of this node); no faulty member left; the old disk is not used (`diskseq`, so a new disk that
reuses its device number counts); the two members sit on different files, and the new one on neither original file
(device, inode, birth time). Measured: `clean_ok=0` before, `clean_ok=1` after.
Ask: "How many more disks can this array lose right now?"

### t2-data

The writer keeps the journal open: the mount of `/srv/raid/journal` must be the one that open file is on, on the
array's device. The 32 files match their checksums when read with direct I/O, the writer is running (not stopped), and
the journal grows over 3 s. It passes before the learner does anything and must still pass after: it guards the data.
Measured: `data_ok=1` before and after; `data_ok=0` after a remount or a changed file.
Ask: "What did the application notice when the disk failed?"

### t3-bitmap

`/sys/block/<md>/md/bitmap/location` of the same array. Measured: `bitmap=none` before, `bitmap=+8` after; `bitmap=NA`
when the array is gone.
Ask: "A cable comes loose for a minute. What has to be copied when the disk comes back, with and without a bitmap?"

## Sim pitfalls

- `mdadm --stop` needs the filesystem unmounted (the writer keeps it busy) and takes it down; the checks then stay
  failed until `mira lab reset`.
- The failed disk is `leg0` or `leg1`, picked at each start and at each reset.
- Root can work out the failed disk from the files under `/run/mira-storage/m7/`. That is accepted: `/proc/mdstat`
  shows it live anyway.
- Killing the `ms-hold` processes makes this node look dead to other nodes' sweeps: its array and disks can be removed
  under it.
- md arrays outlive the lab: a removed node's array stays in the VM until the next storage lab starts (its init sweeps
  it) or the course developer runs `make leak-sweep`.
- `/proc/mdstat` shows every array of the VM, other labs' too.
- The rebuild of 128 MiB takes a few seconds; the learner may never see the recovery line.
- Re-adding the old disk does not work: every I/O to it fails.
- Saved file: `array=<md device>`, `failed=<failed member>`, `state=degraded`.
- Creating a new array or a new filesystem loses the recorded UUID and mount: `mira lab reset`.

## If stuck

- "Which of the arrays in /proc/mdstat is yours? What name would it carry?"
- "Can the array take a new member while the old one still sits in it? Look at its member list."
- "Did you have to unmount anything to change the members?"

## Tutor commands

- `cat /proc/pressure/io`
- `iostat -x 1 3` (during the rebuild)
- `cat /root/results/m7-raid.txt`
- `ps -ef`

`show` cannot run `mdadm` or read `/proc/mdstat`. Ask the learner to run `mira-storage snapshot` (it includes
`/proc/mdstat`) and to paste `mdadm --detail <array>`, then use:

- `cat /root/results/snapshot.txt`
