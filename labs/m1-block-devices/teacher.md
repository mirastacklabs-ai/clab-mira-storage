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

# M1 teacher notes

## Learning goals

- Say what a block device is and find it by size and `major:minor`.
- Read a device stack (loop under device-mapper) with `lsblk -s`.
- Explain why a new device cannot be mounted before `mkfs`, and what a mount changes.
- Write an fstab line that keeps working when device names change.

## Concepts by task

- t1: block devices, `major:minor`, `/sys/block`, stacking, `blkid`.
- t2: filesystems, labels, the mount table; a directory before and after a mount.
- t3: `/etc/fstab`, UUID and LABEL.

## Checks

### t1-disk

The saved `device` and `majmin` must be the lab's 256 MiB dm device. `fstype=none` stays accepted after the disk is
formatted, because it is what the learner saw. Measured: `disk_ok=0` before, `disk_ok=1` after.
Ask: "What on this device tells the kernel where it lives?"

### t2-mounted

The mount table must show the lab disk, ext4, on `/srv/data`, with label `appdata`. A tmpfs, a bind mount or the spare
disk fails. Measured: `mount_ok=0` before, `mount_ok=1` after.
Ask: "What is at /srv/data before anything is mounted there?"

### t2-file

`/srv/data/ready` must have the disk's device number, so a file made before the mount fails. Measured: `file_ok=0`
before, `file_ok=1` after. Ask: "Where does a file go if you create it before mounting?"

### t3-fstab

The fstab line must use `UUID=` or `LABEL=` of this disk, and a private-namespace remount from fstab alone must bring
back `ready`. Measured: `remount_ok=0` before, `remount_ok=1` after. Ask: "What would break if the line named
/dev/dm-3?"

## Sim pitfalls

- `lsblk` and `blkid` show every loop and dm device of the VM, other labs' too: pick by the `mst…` prefix of this node.
- After `mkfs`, `blkid` shows the same UUID on the loop device underneath: the data is the same bytes.
- Device numbers and names change on `mira lab reset`; the saved file then becomes stale.
- `mkfs` on the wrong disk is undone only by `mira lab reset`.
- Another lab's filesystem may carry the same label; a `UUID=` line never has that problem.

## If stuck

- "What size was the new disk?"
- "Where does the file live? Try `df /srv/data/ready`."
- "How would the machine find this disk after its name changed?"

## Tutor commands

`show` cannot run `lsblk`, `findmnt` or `blkid`. Ask the learner to run `mira-storage snapshot`, then use:

- `cat /root/results/snapshot.txt`
- `cat /root/results/m1-disk.txt`
