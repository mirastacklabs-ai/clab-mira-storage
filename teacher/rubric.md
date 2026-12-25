<!-- markdownlint-disable-file MD041 -->
# Linux Storage: rubric

Score each criterion 0 to 3. Levels are cumulative: 1 = pass, 2 = merit, 3 = distinction, 0 = not met. A lab's grade is its lowest criterion.

- **Fix** level 1 is what `mira lab check` passes. A task solved with `mira lab solution --apply`, `demo_fix` or `apply` scores 0 for it.
- **Explanation** is graded by the instructor from a short spoken or written account; no extra keys in results files.
- **Evidence** is what is in `/root/results` (collect it before `mira lab stop`) and any pasted output.
- M1 has nothing broken: its "diagnosis" is finding the disk, its "fix" is setting it up.

## M1: `m1-block-devices`

Checks: `t1-disk`, `t2-mounted`, `t2-file`, `t3-fstab`. Results: `m1-disk.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Saves the right device and `major:minor` | Shows how size and prefix picked it out | Explains the loop and device-mapper stack |
| Fix | All four checks pass | Tests fstab by unmounting and mounting | Says what a wrong fstab line would do and how to limit it |
| Explanation | Says a disk needs a filesystem and a mount | Explains why the file must be created after mounting | Explains why UUID or LABEL beats a device name |
| Evidence | Results file present | Cites `lsblk` or `blkid` output | Before and after `findmnt` |

## M2: `m2-inodes-links`

Checks: `t1-broken`, `t2-links`, `t2-app`, `t3-ledger`. Results: `m2-broken.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Lists the three dangling links | Says for each why it does not resolve | Explains relative resolution from the link's directory |
| Fix | All four checks pass | Chooses between retargeting and creating the target, with a reason | Verifies the `ln -f` direction before running it |
| Explanation | Says a link holds a path | Separates hard from symbolic links | Explains how the copy broke the hard link and why link count matters |
| Evidence | Results file present | Cites `ls -l` or `readlink` | Cites inode numbers and line counts before and after |

## M3: `m3-disk-vs-inode-full`

Checks: `t1-cause`, `t2-writes`, `t2-headroom`, `t2-queue`. Results: `m3-cause.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Names what each volume ran out of, with the inode count | Shows `df -h` and `df -i` as the reason | Explains reserved blocks and the fixed inode count |
| Fix | All four checks pass | Removes only stale data and says how that was decided | Proposes prevention (retention, mkfs sizing, alerts) |
| Explanation | Says files need inodes as well as blocks | Says why the error is the same | Compares deleting with growing the volume |
| Evidence | Results file present | Cites `du` output | Before and after `df` for both volumes |

## M4: `m4-deleted-open-file`

Checks: `t1-holder`, `t2-space`, `t2-svc`, `t3-rotate`. Results: `m4-space.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Saves pid, fd and size | Shows the `df` and `du` gap and `lsof` | Explains why the path reads `app.log.1 (deleted)` |
| Fix | Space freed, same process still logging, rotation passes | Says why restart and truncate were not used | Weighs move-and-signal against copytruncate |
| Explanation | Says the file is open although deleted | Explains name, inode and descriptor | Says what a service without reopen support would need |
| Evidence | Results file present | Cites `/proc/<pid>/fd` | Before and after for `df`, `du` and fd list |

## M5: `m5-slow-io`

Checks: `t1-device`, `t2-await`, `t2-same`. Results: `m5-slow.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Saves device, kernel name, mount and write wait | Rules out the busy volume with numbers | Relates await, rate and queue size |
| Fix | Latency restored with data in place and database running | Explains suspend, reload, resume | Says what a copy or restart would have cost |
| Explanation | Says one layer added delay | Says why throughput and `%util` mislead | Names other causes of real latency and how to tell them apart |
| Evidence | Results file present | Cites `iostat -x` | Before and after `w_await` and the dm table |

## M6: `m6-fsync-durability`

Checks: `t1-loss`, `t2-durable`, `t2-proof`. Results: `m6-loss.txt`.

`t2-durable` fails a sync after the acknowledgement and a single sync at exit (both `lost=95`). It also fails, by design, `mmap` with `msync`, `io_uring` and AIO: the ledger must be written with `write()` or `pwrite()`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Saves a run that lost acknowledged entries | Shows with `strace` that nothing is synced | Explains page cache and writeback timing |
| Fix | No acknowledged entry lost | Every sync happens before its acknowledgement | Weighs per-record sync, batching and `O_DSYNC` with their cost |
| Explanation | Says data was only in memory | Explains what `fsync` adds | Separates journal consistency from data durability |
| Evidence | Results file present | Before and after `m6-crash` lines | Trace showing the order of write, sync, acknowledge |

## M7: `m7-raid`

Checks: `t1-failed`, `t2-clean`, `t2-data`, `t3-bitmap`. Results: `m7-raid.txt`.

<!-- confirm against the built lab -->

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Saves array, failed member and state | Reads `/proc/mdstat` and `mdadm --detail` | Explains why the service did not notice |
| Fix | Clean two-member array, data intact, bitmap added | Never unmounts, checks data afterwards | Plans the order and what could go wrong at each step |
| Explanation | Says redundancy was lost | Separates rebuild from resync | Explains the bitmap and why RAID is not a backup |
| Evidence | Results file present | `mdstat` during recovery | Detail before and after, bitmap location |

## M8: `m8-troubleshooting`

Checks: `t1-logs`, `t2-await`, `t2-same`, `t3-wal`, `t4-db`, `t4-slo`, `t4-report`. Results: `m8-incident.txt`.

<!-- confirm against the built lab -->

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Finds all three causes | Names the tool that showed each | Shows what was ruled out and the order of attack |
| Fix | All checks pass, database never restarted | Verifies each fix before the next | Explains the risk each shortcut carried |
| Explanation | Report names the three faults | Each cause is a mechanism, not a symptom | Adds prevention or alerting for each |
| Evidence | Report file present | `detected_by` matches what was done | Timeline with measurements before and after |
