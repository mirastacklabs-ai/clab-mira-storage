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

# M6 teacher notes

## Learning goals

- Say where data is when `write()` returns, and what a crash does to it.
- Choose between `fsync`, `fdatasync`, `O_DSYNC` and a batched sync.
- Tell what the filesystem journal protects from what the application must protect.
- Prove a durability claim with a failure test instead of by reading the code.

## Concepts by task

- t1: page cache, dirty pages, writeback, acknowledged versus durable.
- t2: `fsync`/`fdatasync`, sync flags, group commit, `strace`, the cost of a flush.

## Checks

### t1-loss

The saved `acked`/`lost` must be those of an `m6-crash` run of the first build that lost entries, the live ledger
must still miss exactly those entries, and the disk must have been mounted again since setup.
Accepted limit: the learner is root, so a forged log line, ack file and results file pass it once the disk has been
mounted a second time; `lost=200` is what every run of the first build prints. The check is not proof against that. Ask: "The program printed no error. Where was the data when it said saved?"

Measured (arm64): `loss_ok=0` before, `loss_ok=1` after. Ten `m6-crash` runs of the first build: each
`acked=200 survived=0 lost=200`.

### t2-durable

Two power cuts on a throwaway disk: one right after the program ends, one while it is still running (its ack pipe is
nearly full, so it stops 94 entries in). Both always run; `lost` is the first cut's count if that is not 0, else the
second's. Only the second cut fails a program that syncs once, after its last ack. `lost=NA` means the program did not acknowledge
all 200 entries, or did not stop part of the way through the second run.
The second run is also traced: an ack written before a sync had put its record on the disk counts as lost, so syncing
after the ack fails too.
By design the check also fails a fix that writes or syncs the ledger through `mmap` with `msync`, `io_uring` or Linux
AIO, or fills it with `copy_file_range` or `sendfile`: it reads only the plain write and sync calls. Ask: "What if the power had failed halfway through the run?"

Measured on arm64 (colima, kernel 6.8), 10 runs each, all identical; acknowledged/lost per cut:

| Program | Runs | Cut after the run | Cut during the run | Acks before a sync | Printed |
|---|---|---|---|---|---|
| first build (no sync) | 10 | 200 / 200 | 94 / 94 | 95 | `lost=200` |
| `fdatasync` before each ack | 10 | 200 / 0 | 94 / 0 | 0 | `lost=0` |
| one `fsync` after the last ack | 10 | 200 / 0 | 94 / 94 | 95 | `lost=95` |
| ack, then `fdatasync` | 10 | 200 / 0 | 94 / 0 | 95 | `lost=95` |

The last row passes both cuts and fails only on the order of the calls. The 95th ack is the one blocked in its write,
so it is in the trace but was never delivered. A group commit with a writer thread (10 runs), a sync per batch of 20,
`O_DSYNC`, `O_SYNC` and `syncfs` give `lost=0`; `sync()` per record gives `lost=95`. The check takes 0.2 to 0.7 s, and
about 9 s when the program hangs.

CI probe (run 51845621222; 3 runs of 12 samples for each of amd64 and arm64 and each variant): the first build printed
`lost=200` in 72 of 72 samples, the fixed build `lost=0` in 72 of 72.

### t2-proof

The newest `m6-crash` line must be a loss-free run of 200 entries by the current, rebuilt binary, and the ledger must
hold those 200 records now. Ask: "How do you know your change did anything?"

Measured: `proof_ok=0` before, `proof_ok=1` after. Ten `m6-crash` runs of the fixed build: each
`acked=200 survived=200 lost=0`.

## Sim pitfalls

- `sync(2)` (and the `sync` command) flushes the whole VM, every lab on it. A program that calls it does not pass
  `t2-durable`, which does not let the call through.
- A global `sync`, from anywhere on the VM, would flush the data before the cut. The lab never runs one, and the learner
  should not "test" the fix with it.
- A shell or program inside `/srv/ledger`, or a second mount of the disk, makes `m6-crash` stop with "is in use":
  nothing is cut.
- Remounting `/srv/ledger` with `-o sync` or `commit=1` changes what `m6-crash` shows, but `t2-durable` mounts its own
  disk, so only the program's own syncing passes it.
- `strace` on a run against `/srv/ledger` appends records to the learner's ledger; this does no harm.
- A correct fix that uses `mmap` with `msync`, `io_uring`, AIO, `copy_file_range` or `sendfile` fails `t2-durable` by
  design. Ask the learner to use `write()` or `pwrite()` for the ledger.
- `/run/m6/crash.log` starts empty again after `mira lab reset`.
- The program is slower after the fix: every entry now waits for the disk.

## If stuck

- "How many entries did the program say it saved, and how many can you read back?"
- "Which system call would make the program wait for the disk?"
- "Where exactly in the loop is the promise made to the client?"

## Tutor commands

`show` cannot run `strace`, `findmnt` or `dmsetup`, and `m6-ledger` is too short-lived for `/proc/<pid>/io`. Ask the
learner to run `mira-storage snapshot`, then use:

- `cat /root/results/snapshot.txt`
- `cat /root/results/m6-loss.txt`
- `cat /proc/pressure/io`
