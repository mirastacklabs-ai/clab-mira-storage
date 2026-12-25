# M4 teacher notes

## Learning goals

- Tell a name, an inode and an open file descriptor apart.
- Explain why `df` and `du` can disagree, and find the process that holds a deleted file.
- Free the space without restarting the service.
- Write a log rotation that the writing process notices.

## Concepts by task

- t1: inodes and names, `df` and `du`, `/proc/<pid>/fd`, `lsof +L1`.
- t2: the last-close rule, signals, reopening a log.
- t3: rotation by move and signal, `copytruncate` and its trade-offs.

## Checks

### t1-holder

The saved `pid` and `fd` must be those of the service from lab start, found live (the descriptor number differs from
start to start, 3 to 8), and `size_mib` must be between 190 and 256 (the file grows while the learner works). Measured: `holder_ok=0` before, `holder_ok=1` after.
Ask: "Which of `df` and `du` can see a file that has no name?"

### t2-space

Used MiB from `df` minus the MiB `du` adds up, on the lab's volume only; `NA` if the path does not lead to it, or anything is mounted inside it.
Passes at 16 or less. Measured: `gap_mib` 191 to 192 before, 0 after (5 runs each, arm64).
Ask: "When does the filesystem give these blocks back?"

### t2-svc

The process from lab start must hold no deleted file, have `/var/log/app/app.log` open and write to it over 2 s. A
restarted service fails, and so does truncating the deleted file through `/proc/<pid>/fd`. Measured: `svc_ok=0`
before, `svc_ok=1` after. Ask: "How can a process be asked to reopen its log without stopping it?"

### t3-rotate

Runs `m4-rotate` once on a throwaway directory with its own freshly built service instance, in separate mount and PID
namespaces. The instance must survive, hold no
deleted file and write to a new, small `app.log`, and `app.log.1*` must contain the old lines. The real log is not
touched. Measured: `rotate_ok=0` before, `rotate_ok=1` after (both rotation styles).
Run time on arm64, 5 runs each, including the build: 1.15 to 1.17 s broken, 2.16 to 2.18 s fixed (limit 20 s).
Ask: "What does the service write into after the `mv`?"

## Sim pitfalls

- Left alone, the volume fills completely about 10 minutes after start (37 MiB free for root at 64 KiB/s). Writes then fail (`No space left on device` in
  `/var/log/m4-svc.log`) and the service keeps running. The tasks still work; `mira lab reset` restores the start.
- After task 2 the volume holds about 228 MiB free and fills again in about 60 minutes unless it is rotated (nothing
  rotates it by itself here).
- On a completely full volume the shipped `m4-rotate` stops with a `gzip: ... No space left on device` error and leaves
  `app.log.1` in place, held by the service but not deleted.
- `m4-rotate` exits 1 if `app.log.1` or `app.log.1.gz` is already there (one is left from lab start): move it away
  before rotating the real log.
- The deleted file shows as `app.log.1 (deleted)`: its name was changed before it was removed.
- `kill -9` on the service frees the space, but `t2-svc` then fails until `mira lab reset`.
- Truncating through `/proc/<pid>/fd/<n>` frees the space, but the service still holds a deleted file.
- Removing `app.log.1.gz` frees almost nothing.
- Running `m4-rotate` on `/var/log/app` while `app.log` is missing fails at the `mv`.

## If stuck

- "What adds up to the number `df` shows?"
- "Can a file exist without a name? Who would still know about it?"
- "Does the service know that its file was renamed?"

## Tutor commands

`show` cannot run `df`, `du` or `lsof`. Ask the learner to run `mira-storage snapshot` (it includes `df -h` and
`lsof +L1`), then use:

- `cat /root/results/snapshot.txt`
- `cat /root/results/m4-space.txt`
- `ps`
- `cat /proc/<pid>/status`
- `cat /proc/<pid>/io` (`wchar` grows while the service writes)
