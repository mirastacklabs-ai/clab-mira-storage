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
must still miss exactly those entries, and the disk must have been mounted again since setup. Ask: "The program printed no error. Where was the data when it said saved?"

Measured (arm64): `loss_ok=0` before, `loss_ok=1` after. Ten `m6-crash` runs of the first build: each
`acked=200 survived=0 lost=200`.

### t2-durable

Two power cuts on a throwaway disk: one right after the program ends, one while it is still running (its ack pipe is
nearly full, so it stops 94 entries in). Both always run; `lost` is the first cut's count if that is not 0, else the
second's. Only the second cut fails a program that syncs once, after its last ack. `lost=NA` means the program did not acknowledge
all 200 entries, or acknowledged none in the second cut. Ask: "What if the power had failed halfway through the run?"

Measured on arm64 (colima, kernel 6.8), 10 runs each, all identical; acknowledged/lost per cut:

| Program | Runs | Cut after the run | Cut during the run | Printed | Check time |
|---|---|---|---|---|---|
| first build (no sync) | 10 | 200 / 200 | 94 / 94 | `lost=200` | 0.10 to 0.13 s |
| `fdatasync` before each ack | 10 | 200 / 0 | 94 / 0 | `lost=0` | 0.39 to 0.45 s |
| one `fsync` after the last ack | 10 | 200 / 0 | 94 / 94 | `lost=94` | not timed |

`O_DSYNC`, `O_SYNC` and a sync per batch of 20 before its acks also give `lost=0`.

### t2-proof

The newest `m6-crash` line must be a loss-free run of 200 entries by the current, rebuilt binary, and the ledger must
hold those 200 records now. Ask: "How do you know your change did anything?"

Measured: `proof_ok=0` before, `proof_ok=1` after. Ten `m6-crash` runs of the fixed build: each
`acked=200 survived=200 lost=0`.

## Sim pitfalls

- A global `sync`, from anywhere on the VM, would flush the data before the cut. The lab never runs one, and the learner
  should not "test" the fix with it.
- A shell or program inside `/srv/ledger`, or a second mount of the disk, makes `m6-crash` stop with "is in use":
  nothing is cut.
- Remounting `/srv/ledger` with `-o sync` or `commit=1` changes what `m6-crash` shows, but `t2-durable` mounts its own
  disk, so only the program's own syncing passes it.
- `strace` on a run against `/srv/ledger` appends records to the learner's ledger; this does no harm.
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
