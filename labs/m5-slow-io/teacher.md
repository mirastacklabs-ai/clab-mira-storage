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

# M5 teacher notes

## Learning goals

- Attribute slow I/O to one device with `iostat -x`: `r_await`, `w_await`, `aqu-sz`, `%util`.
- Say why neither throughput nor `%util` is latency.
- Map a kernel name (`dm-N`) to a mount and a device-mapper table, and to the process that waits.
- Remove the delaying layer without moving the data.

## Concepts by task

- t1: the request path, `iostat -x` columns, Little's law, `lsblk` and `dmsetup ls --tree`, `pidstat -d`, PSI.
- t2: device-mapper targets and tables, suspend/reload/resume, the loop device underneath.

## Checks

Measured on the arm64 lab VM (kernel 6.8, 4 CPUs, another storage lab running).

### t1-device

The saved `device` and `kname` (`dm-N`) name the database volume's dm device, `mount` is `/srv/db` and is mounted from
it now, and `await_ms` is from 8 ms under to 30 ms over the added delay. The delay is 70, 110 or 160 ms, picked at each start;
the check reads it from the live table, and from the value kept at start once that table is gone. The accepted windows
(62 to 100, 102 to 140, 152 to 190) do not overlap, so one guess fits at most one delay. The window is absolute because
the overhead on top of the delay is additive; 30 ms is 1.7 times the worst seen. Measured:
`device_ok=0` before, `device_ok=1` after. It accepts a right answer typed by hand: ask how the number was read.

```text
device=/dev/mapper/<id>-db
kname=dm-N
mount=/srv/db
await_ms=<number>
```

Ask: "Which column says how long one request takes, and which says how much data moves?"

### t2-await

Average write wait on `/srv/db`: 10 synced 4 KiB direct writes per interval, best of 3 intervals, from the device's
`stat` counters. Threshold: under 30 ms (final).

| State | Runs | `w_await_ms` (best of 3) | Single intervals |
|---|---|---|---|
| broken (100 ms delay) | 10 | 103.82 to 107.82 | 103.82 to 110.74 |
| fixed (`linear`) | 13 | 0.00 to 0.51 | 0.00 to 0.75 |

CI probe (run 51843079500), 6 runs of 12 samples per arch for each state:

| Arch | broken `w_await_ms` | fixed `w_await_ms` |
|---|---|---|
| amd64 | 103.06 to 103.91 | 0 to 0.15 |
| arm64 | 102.98 to 104.48 | 0 to 0.20 |

The worst fixed value seen anywhere is 0.51 (local arm64).

Broken, per delay, local arm64 with another storage lab running, 3 runs each (`iostat` over 5 s under the lab's load):

| Delay | `w_await_ms` (check) | `iostat` `w_await` | `iostat` `r_await` | Measured / delay |
|---|---|---|---|---|
| 70 ms | 74.03 to 76.91 | 75.02 to 77.47 | 77.05 to 78.73 | 1.06 to 1.13 |
| 110 ms | 114.21 to 117.60 | 114.45 to 118.08 | 116.50 to 119.14 | 1.04 to 1.08 |
| 160 ms | 167.62 to 168.38 | 168.24 to 169.03 | 168.50 to 170.22 | 1.05 to 1.06 |

CI probe (run 51849131477), 6 runs of 12 samples per arch, delay picked at random:

| Delay | amd64 broken `w_await_ms` | arm64 broken `w_await_ms` |
|---|---|---|
| 70 ms | 71.0 to 87.5 | 71.0 to 71.8 |
| 110 ms | 111.8 to 111.9 | 111.8 |
| 160 ms | 166.0 to 168.3 | 166.3 to 167.8 |

Fixed stayed at or under 0.15 on both arches. Half the smallest broken value (71 ms) is 35.5, so the 30 ms threshold
holds. The first table and CI probe above were taken at a fixed 100 ms delay.

`0.00` means the whole interval took under 1 ms of counted time. A broken check takes about 11 s. `iostat -x` showed
`r_await` 104 to 106, `w_await` 106 to 107 and `%util` about 100 broken, and `w_await` about 0.5 and `%util` about 1
fixed; the cache volume stayed at a few ms or less and 2 MiB/s.
Ask: "What does a request have to pass through between ext4 and the file that is the disk?"

### t2-same

`/srv/db` is mounted from the original device with the original filesystem UUID; that device's table is one `linear` line at
offset 0 with one dependency, the original loop device; the first 16 MiB of `table.dat` are unchanged; `m5-db` is running on it and
writing; and reads completed during the check took under 10 ms on average. Measured: `same_ok=0` before (reads
averaged 103 to 107 ms), `same_ok=1` after (0.00 to 0.25 ms); 0 for a copy mounted over `/srv/db`, a table on another or a second disk, a new filesystem,
a table that is not `linear` (a `delay` table, even with small or zero delays), or a stopped `m5-db`.
Ask: "What would a copy to the fast volume have cost the users?"

## Sim pitfalls

- Reinstalling `/usr/local/bin/m5-db` while it runs makes `/proc/<pid>/exe` read `m5-db (deleted)`; the check accepts
  that process.
- Fixing only the write delay passes `t2-await` but not `t2-same`: reads are checked too.
- Other labs on the VM appear in `iostat`; only this node's dm devices matter (`mira-storage list`).
- `/proc/pressure/io` is for the whole VM, not this node alone.
- The first `iostat` report is the average since the VM booted; read the later ones.
- `dmsetup suspend` with the default lockfs flushes the filesystem, which is fine here. A forgotten `resume` freezes
  the volume and the checks time out: `dmsetup resume <name>`.
- The delay differs between starts but is the same for every request; a real slow disk varies.

## If stuck

- "Which device would you blame from `wkB/s`? And from `w_await`?"
- "What is the mount point of that `dm-N`?"
- "What does `dmsetup table` say that device does with a request?"

## Tutor commands

`show` runs:

- `iostat -x 1 3`
- `iostat -x -z 1 5`
- `pidstat -d 1 3`
- `cat /proc/pressure/io`
- `cat /proc/<pid>/io` (the pid of `m5-db`, from `pidstat`)
- `cat /root/results/m5-slow.txt`

`show` cannot run `lsblk` or `dmsetup`. Ask the learner to run `mira-storage snapshot`, then use
`cat /root/results/snapshot.txt`.
