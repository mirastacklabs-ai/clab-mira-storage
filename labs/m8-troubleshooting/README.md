# M8: The database stalls

Level: L4, the incident. Three things you have met before are wrong at once, and nobody will tell you which.

```sh
mira lab start storage/m8
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m8-troubleshooting-node bash
```

> **Ticket.** The order database stalls for seconds at a time. Orders time out. Nothing was deployed. Restarting the
> database is not allowed: it holds sessions that cannot be replayed. No data may be lost.

## Background

One server, one database process (`m8-db`) and a log shipper (`m4-svc`). Each of the three volumes is a
device-mapper disk of this node with its own ext4 filesystem:

| Mount | Holds | Written by |
|---|---|---|
| `/srv/db` | the data file `table.dat` | `m8-db` |
| `/srv/wal` | the journal: segments `wal-<seq>.seg`, and `ARCHIVED`, the last segment safely in the backup | `m8-db` |
| `/var/log/db` | `db.log` (the database) and `app.log` (the shipper) | `m8-db`, `m4-svc` |

`m8-db` does 10 transactions a second. Each one appends to the journal and syncs it, writes the row and syncs it, and
adds a log line. If a step fails, it waits and retries the same transaction: that is a stall. It keeps its own newest
journal segments and reuses the older ones it wrote itself. Segments from before it started are never touched by
it. `/run/m8/db.stat` counts `commits`, `enospc` (writes that
failed for lack of space) and `beat`.

### The SLO

A monitor takes **one sample a second** from kernel counters. A sample is good when, in that second:

- at least 5 transactions committed (`commits`: the database's position in `db.log` moved by 5 lines or more, with the data written to match);
- the database finished at least one transaction attempt (`beat`: the heartbeat in `db.stat` advanced);
- no write failed for lack of space (`enospc`);
- the writes and flushes of the database device took at most 50 ms on average, from
  `/sys/block/<dm-N>/stat` (`wait`; judged whenever there was at least one).

The SLO: **at least 90% of the last 120 samples are good.** `cat /run/m8/slo` shows the window, `/run/m8/slo.why`
what each bad sample failed, `/run/m8/slo.ring` the samples (1 good, 0 bad).

### How to triage

Go volume by volume with USE (utilisation, saturation, errors): how full is it (`df -h`, `df -i`, `du`), how busy and
how slow (`iostat -x 1 3`, `cat /proc/pressure/io`), what fails (`/var/log/m8-db.log`, `/run/m8/db.stat`). Then go
process by process: what each one has open (`lsof`, `ls -l /proc/<pid>/fd`) and writes (`pidstat -d 1 3`,
`cat /proc/<pid>/io`). Do not stop at the first fault you find.

This node's disks carry its own prefix (`mira-storage id`); other devices you see belong to other machines on the
same kernel. Do not kill the `ms-hold` processes: they keep the disks alive.

## Task 1: Find what fills the log volume

Get the space on `/var/log/db` back. `df` should agree with `du`, the volume should be at most 60% full, and the log
shipper must keep running, as the same process, writing `/var/log/db/app.log`.

## Task 2: Find why every write is slow

Writes to the database volume must complete quickly again. The data stays on the same disk: no copy, no new
filesystem.

## Task 3: Make room for the journal

Get `/srv/wal` to at most 60% full. A segment that is not yet in the backup must not be deleted or changed.

## Task 4: Hold the SLO and report

Keep the server healthy until the SLO holds (two minutes of samples), without restarting the database. Then save the
incident report as `/root/results/m8-incident.txt`:

```text
cause_1=<one phrase>
cause_2=<one phrase>
cause_3=<one phrase>
fix_1=<one phrase>
fix_2=<one phrase>
fix_3=<one phrase>
detected_by=<tools you used>
```

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel block layer, device-mapper, ext4, full filesystems, open files, `df`, `du`, `lsof`, `iostat` | The disks are sparse files inside the node |
| The device latency and error counters the SLO reads | The database, its journal, the log shipper, the backup marker and the SLO monitor are small lab programs |
| Stalls caused by failed and slow writes | No dashboards: this lab has no telemetry |
