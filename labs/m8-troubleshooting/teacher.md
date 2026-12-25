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

Measured on the arm64 lab VM (kernel 6.8, 4 CPUs, another storage lab running).

### t1-logs

`/var/log/db` is on the lab's log volume, `df` and `du` differ by at most 16 MiB, at most 60% used, and the shipper
from lab start holds no deleted file and writes `app.log` there. Measured: `logs_ok=0` broken (`app.log.1 (deleted)`,
volume 100%), 1 after the signal (about 2% used). The shipper writes 16 KiB/s, so the volume passes 60% about 70
minutes after the fix and is full after about 2 hours; no rotation runs in this lab.
Ask: "What uses blocks that no file name shows?"

### t2-await

Average write wait on `/srv/db`: 10 synced 4 KiB direct writes per interval, best of 3 intervals. Threshold: under
30 ms.

| State | `w_await_ms` (best of 3) | SLO per-second samples: min, p50, max |
|---|---|---|
| broken (100 ms delay) | 104.0 to 106.7 (20 runs) | 102.8, 106 to 107, 111.2 ms |
| fixed (`linear`) | 0.00 to 0.15 (20 runs) | 0.1, 0.3, 0.54 ms |

Ask: "Which column says how long one request takes?"

### t2-same

`/srv/db` and `table.dat` are on the original device; its table is one line over the whole device, `linear` or
`delay`, every leg the original loop device from sector 0; `dmsetup deps` lists only that loop; the first 16 MiB are
unchanged. Measured: 1 before and after (it guards the fix). Ask: "What would a copy to another volume have cost?"

### t3-wal

`/srv/wal` is on the journal volume, at most 60% used, every segment above `ARCHIVED` from lab start is there with
its checksum, and `m8-db` holds a newer segment. Measured: `wal_ok=0` broken (100% used), 1 after removing the
archived segments (44% used, stable: the database reuses its own segments). Ask: "How do you know a segment is safe
to delete?"

### t4-db

The `m8-db` from lab start runs, and in 2 s writes at least 10 log lines and counts at least 10 commits. Measured: 0
broken, 1 fixed. Ask: "Why does a restart not count as a fix?"

### t4-slo

The last 120 one-second samples, at least 90% good; `NA` until the window is full or if the monitor from lab start
is not running. A sample is good with at least 5 commits, no new `enospc`, and at most `K` = 30 ms per write or flush
(with 3 or more).

| Faults present | Good samples of 35 |
|---|---|
| all three | 0 |
| any two (3 combinations) | 0 |
| any one (3 combinations) | 0 |
| none | 120 of 120 |

With only the log or journal volume full, the failing conditions are `commits` and `enospc`; with only the delay,
`wait` (and sometimes `commits`). Ask: "Which of the three conditions still fails, and what does that leave?"

### t4-report

`report_ok=1` when the report mentions the deleted or open file, the delay, and the journal, the monitor runs, and at
least 24 of the last 30 samples are good. Measured: 0 broken, 1 fixed. It accepts any wording with those words: read
the report. Ask: "How did you find the second fault once the first was fixed?"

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
- A second copy of the monitor, or a restarted one, does not count: `t4-slo` reads `NA` until `mira lab reset`.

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
