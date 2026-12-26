# The labs

Start a lab with `mira lab start storage/<alias>`, open its node with
`docker exec -it clab-mira-storage-<lab id>-node bash` (on macOS add `--context colima-mira-lab` after `docker`) and follow
its task sheet.
Each check has two hints: `mira lab hint --check <check-id>`.

## M1: Block devices and mounts

- **Goal:** find a new disk, make a filesystem on it, mount it so that it can be mounted again from `/etc/fstab`.
- **Symptom:** a 256 MiB disk was attached for the app's data, and nobody set it up.
- **Tools:** `lsblk`, `dmsetup ls --tree`, `blkid`, `mkfs.ext4`, `mount`, `findmnt`.
- **Concept:** device, filesystem and mount are three different things.
- **Task sheet:** [README](../../labs/m1-block-devices/README.md)

## M2: Inodes and links

- **Goal:** find and repair broken links, and make two names one file again.
- **Symptom:** after a deploy and a restore, the app cannot read its config and a report shows stale data.
- **Tools:** `ls -li`, `stat`, `readlink`, `realpath`, `find`, `ln`.
- **Concept:** a name is not a file.
- **Task sheet:** [README](../../labs/m2-inodes-links/README.md)

## M3: Disk full vs inode full

- **Goal:** find out what each of two volumes ran out of, and give both room again without losing queued work.
- **Symptom:** writes fail with `No space left on device`, yet `df -h` shows one volume mostly empty.
- **Tools:** `df -h`, `df -i`, `du`, `find`, `dumpe2fs -h`.
- **Concept:** data blocks and inodes run out separately.
- **Task sheet:** [README](../../labs/m3-disk-vs-inode-full/README.md)

## M4: Deleted but open

- **Goal:** find where the space went, get it back without restarting the service, and fix the log rotation.
- **Symptom:** the log volume is almost full and growing, but `du` finds almost nothing in it.
- **Tools:** `df`, `du`, `lsof`, `fuser`, `/proc/<pid>/fd`.
- **Concept:** an unlinked file lives until its last descriptor closes.
- **Task sheet:** [README](../../labs/m4-deleted-open-file/README.md)

## M5: Slow I/O

- **Goal:** find the slow device and make the database fast again, with its data left where it is.
- **Symptom:** writes to `/srv/db` are slow, and the team blames the busy volume.
- **Tools:** `iostat -x`, `pidstat -d`, `lsblk`, `dmsetup`, `/proc/pressure/io`.
- **Concept:** throughput and `%util` are not latency.
- **Task sheet:** [README](../../labs/m5-slow-io/README.md)

## M6: Saved entries that vanish

- **Goal:** show that acknowledged entries get lost in a power cut, then make every one survive.
- **Symptom:** after a power cut the ledger has fewer entries than clients were told were saved.
- **Tools:** `m6-crash`, `strace`, the program's C source.
- **Concept:** a returned `write()` is not data on disk.
- **Task sheet:** [README](../../labs/m6-fsync-durability/README.md)

## M7: RAID degrade and rebuild

- **Goal:** find the failed member of a mirror, replace it while the filesystem stays mounted, and make the next
  rebuild fast.
- **Symptom:** monitoring says the file server's RAID is degraded.
- **Tools:** `/proc/mdstat`, `mdadm`, `mira-storage disk new`.
- **Concept:** degraded still serves, with no redundancy left.
- **Task sheet:** [README](../../labs/m7-raid/README.md)

## M8: The database stalls

- **Goal:** work an incident end to end: several faults, no restart of the database, no data loss, then hold a
  service level and write a report. The level: at least 90% of the last 120 one-second samples are good.
- **Symptom:** the order database stalls for seconds at a time, and nothing was deployed.
- **Tools:** `df`, `du`, `lsof`, `iostat -x`, `pidstat -d`, `dmsetup`, `/run/m8/slo` and `/run/m8/slo.why`.
- **Concept:** one symptom can have several causes; go volume by volume, then process by process.
- **Task sheet:** [README](../../labs/m8-troubleshooting/README.md)
