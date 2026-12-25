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

Measured on the arm64 lab VM (kernel 6.8, 4 CPUs, one other storage lab running, Mac load average 5 to 7).

### t1-device

The saved `device` is the database volume's dm device, `mount` is `/srv/db` and is mounted from it now, and `await_ms`
is between 10 and 2000. Measured: `device_ok=0` before, `device_ok=1` after. It accepts a right answer typed by hand:
ask how the number was read.
Ask: "Which column says how long one request takes, and which says how much data moves?"

### t2-await

Average write wait on `/srv/db`: 10 synced 4 KiB direct writes per interval, best of 3 intervals, from the device's
`stat` counters. Threshold: under 10 ms.

| State | Runs | `w_await_ms` (best of 3) | Single intervals |
|---|---|---|---|
| broken (30 ms delay) | 22 | 30.00 to 30.30 | 30.00 to 30.41 |
| fixed (`linear`) | 22 | 0.00 to 0.15 | 0.00 to 0.34 |

`0.00` means the whole interval took under 1 ms of counted time. `iostat -x` with only the lab's own programs running
showed `w_await` 30.0 to 30.3 and `%util` about 90 broken, about 0.5 and 1 fixed; the cache volume stayed at 0.3 to
2.1 ms and 2 MiB/s.
Ask: "What does a request have to pass through between ext4 and the file that is the disk?"

### t2-same

`/srv/db` is mounted from the original device, that device still maps the same loop device, the first 16 MiB of
`table.dat` are unchanged, and `m5-db` is running on it and writing. Measured: `same_ok=1` before and after (it guards
the fix); 0 for a copy mounted over `/srv/db`, a table on another disk, or a stopped `m5-db`.
Ask: "What would a copy to the fast volume have cost the users?"

## Sim pitfalls

- Other labs on the VM appear in `iostat`; only this node's dm devices matter (`mira-storage list`).
- `/proc/pressure/io` is for the whole VM, not this node alone.
- The first `iostat` report is the average since the VM booted; read the later ones.
- `dmsetup suspend` with the default lockfs flushes the filesystem, which is fine here. A forgotten `resume` freezes
  the volume and the checks time out: `dmsetup resume <name>`.
- The delay is fixed and the same for every request; a real slow disk varies.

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
