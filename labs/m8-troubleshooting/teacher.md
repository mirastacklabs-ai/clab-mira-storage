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

# M8 teacher notes

## Learning goals

- Work an incident from a symptom: triage volume by volume (utilisation, saturation, errors), then process by process.
- Separate three faults that stall the same database, and not stop at the first one found.
- Fix each without losing data or restarting the database.
- Say what an SLO counts, and why counting one-second samples beats a sliding percentile.
- Write a short incident report: cause, fix, how it was detected.

## Concepts by task

- t1: `df` against `du`, open files without a name, reopen on a signal (M4).
- t2: per-device latency with `iostat -x`, device-mapper tables, suspend/reload/resume (M5).
- t3: what is safe to delete; backup watermark; used space of a volume (M3).
- t4: SLO from kernel counters; reading a failure breakdown; incident report.

## Checks

Measured on the arm64 lab VM (kernel 6.8, 4 CPUs) and, where it says so, on CI runners of both arches.

### t1-logs

`/var/log/db` is on the lab's log volume, `df` and `du` differ by at most 16 MiB, at most 60% used, and the shipper
from lab start holds no deleted file and writes `app.log` there. Measured: `logs_ok=0` broken (`app.log.1 (deleted)`,
volume 100%), 1 after the signal (about 2% used). Refill time: the shipper writes about 3 KiB/s (measured 174 KiB a
minute) and no rotation runs in this lab, so the volume passes 60% about 6.5 hours after the fix and is full after
about 11 hours. After a longer break the learner has to empty `app.log` again.
Ask: "What uses blocks that no file name shows?"

### t2-await

Average write wait on `/srv/db`: 10 synced 4 KiB direct writes per interval, best of 3 intervals. Threshold: under
30 ms.

| State | `w_await_ms` (best of 3) | Database device, per second |
|---|---|---|
| broken (100 ms delay), arm64 VM | 104.0 to 107.5 | 102.8 to 111.2 ms per I/O |
| broken, CI both arches | 102.87 to 106.69 | no I/O: the database is stalled |
| fixed, arm64 | 0.00 to 0.15 | at most 0.62 ms per I/O |
| fixed, amd64 CI | 0.00 to 0.15 | at most 10.05 ms per I/O |

Ask: "Which column says how long one request takes?"

### t2-same

`/srv/db` and `table.dat` are on the original device; its table is exactly one `linear` line over the whole original
loop device from sector 0; `dmsetup deps` lists only that loop; the first 16 MiB are unchanged. A `delay` target
fails, whatever its value (20 ms passes `t2-await` but not this check; 0 ms fails too). Measured: 0 broken, 1 fixed.
Ask: "What would a copy to another volume have cost?"

### t3-wal

`/srv/wal` is on the journal volume, at most 60% used, every segment above `ARCHIVED` from lab start is there with
its checksum, and `m8-db` holds a newer segment. Measured: `wal_ok=0` broken (100% used), 1 after removing the
archived segments (44% used, stable: the database reuses its own segments). Ask: "How do you know a segment is safe
to delete?"

### t4-db

The `m8-db` from lab start runs and commits at least 10 times in 2 s (best of 3 windows). A commit is a 64-byte line
in the log file it holds open on the log volume (under any name), counted only with 8 KiB of `wchar` in `/proc/<pid>/io`
for each. The heartbeat in `/run/m8/db.stat` must advance, `enospc` there must stay the same (no new failed write), and
a stopped or traced process (state `T` or `t`) fails. Measured: 0 broken, 1 fixed. Ask: "Why does a restart not count
as a fix?"

### t4-slo

The last 120 one-second samples, at least 90% good; `NA` until the window is full, if the monitor from lab start is not
running, if anything is mounted over `/run/m8`, or if a value of 90 or more does not match a live 3-second sample. A
sample is good with at least 5 commits (the database's position in `db.log`, with 8 KiB written for each), an
advancing heartbeat, no new `enospc`, and at most
`K` = 50 ms per write or flush (when there was any). `/run/m8/slo.why` gives the number measured for each failure.

| Real faults present | Good samples |
|---|---|
| all three | 0 of 35 |
| log and journal; log and delay; journal and delay | 0 of 35 each |
| log only; journal only; delay only | 0 of 35 each |
| none | 120 of 120 |

With the log or journal volume full, the failing conditions are `commits` and `enospc`; with only the delay, `wait`
(and sometimes `commits`).

By the controller's ruling (2026-12-26), `K` = 50 ms departs from the plan's §5 margin of 1.5 times the worst fixed
value, because amd64 runners spike to 42 ms; the SLO as a whole holds (fixed worst 97.5% against 90%, broken 0%).

`K` = 50 ms comes from CI runs of both arches (5 runs of 12 samples per arch and variant, with `K` = 30):

| | arm64 | amd64 |
|---|---|---|
| broken, `w_await_ms` | 102.86 to 105.05 | 102.86 to 105.05 |
| fixed, `w_await_ms` | at most 0.25 | at most 0.25 |
| fixed, per-second ms per I/O | at most 0.52 | spikes up to 22.35; bad seconds recorded 35 and 42 ms |

The only fixed bad seconds were `wait` on amd64 runners, never too few commits (at least 9 of the last 10 good). 50 ms
is at most half the best broken value and above the worst fixed one; a margin of 1.5 per sample is not reachable on
amd64 runners (1.5 x 42 = 63). The total holds: fixed worst 97.5% against the 90% threshold, broken 0%.
Ask: "Which of the three conditions still fails, and what does that leave?"

### t4-report

`report_ok=1` when `cause_1` to `cause_3` each name one of the three problems, in any order (a deleted file still held
open; delay or latency on a device or volume; journal segments that were archived or backed up), the monitor runs, at
least 24 of the last 30 samples are good and a live sample agrees. Measured: 0 broken, 1 fixed. A correct report with
unusual wording can fail: ask the learner to say what was deleted, what was slow and what filled the journal.
Ask: "How did you find the second fault once the first was fixed?"

### Start-time limits

The checks accept lab processes started within 180 s of the node's first process, and start records written within
120 s of `/srv/db` being made. Measured on the arm64 VM: the monitor, the last process started, is 2 s after the first
process, and its record 3.8 s after `/srv/db`. Not measured on amd64 runners.

## Sim pitfalls

- Fixing in any order works. The database stalls until both space faults are fixed, so `iostat` on the database volume
  shows few requests while a volume is full.
- A restart of `m8-db` may look like a cure for a moment, but fails `t4-db`; only `mira lab reset` recovers.
- The shipper also gets "No space left" errors: it is a victim of its own deleted file.
- Removing segments the database itself wrote after the lab started is harmless to the checks, but removing any
  segment above `ARCHIVED` from before fails `t3-wal` for good.
- Other labs on the VM appear in `iostat`; only this node's dm devices matter (`mira-storage list`).
- `/proc/pressure/io` is for the whole VM, not this node alone.
- `dmsetup suspend` without `--nolockfs` flushes the filesystem first, slowly here. A forgotten `resume` freezes the
  volume: `dmsetup resume <name>`.
- A second copy of the monitor or the database, or a restarted one, does not count: the checks fail until
  `mira lab reset`.
- A learner who has already fixed everything can forge the monitor's ring to skip the two-minute wait.
- Accepted limits (the learner is root, D21):
  - replacing the check scripts or tools (`/opt/lab`, `dmsetup`, `pgrep`) is not detected;
  - a bind mount over files under `/proc` of a lab process is not detected;
  - start records rewritten in the first 2 minutes of the node's life pass the pin;
  - setting the VM's clock can move the times the start records are pinned to;
  - holding `db.stat` updates back (with a faked heartbeat) while moving the log position with `pidfd_getfd` and
    `lseek` can hide failed writes from `t4-db` and `t4-slo`; `t1-logs` still fails.

## If stuck

- "What does the database itself say in `/var/log/m8-db.log`?"
- "Which volume is full? Is it the only one?"
- "Which column says how long one request takes?"
- "What do the reasons in `/run/m8/slo.why` have in common since your last change?"

## Tutor commands

`show` runs:

- `iostat -x 1 3`
- `pidstat -d 1 3`
- `cat /proc/pressure/io`
- `cat /proc/<pid>/io` (the pids of `m8-db` and `m4-svc`, from `pidstat`)
- `cat /root/results/m8-incident.txt`

`show` cannot run `df`, `lsof` or `dmsetup`. Ask the learner to run `mira-storage snapshot`, then use
`cat /root/results/snapshot.txt`.
