# M4: Deleted but open

Level: L2. The log volume is almost full and growing, but `du` finds almost nothing in it.

```sh
mira lab start storage/m4
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m4-deleted-open-file-node bash
```

## Background

A file on Linux is an **inode**: the owner, the size and the list of data blocks. A **name** is only a directory entry
that points at an inode, and one inode can have several names (hard links). A process that opens a file gets a
**file descriptor**, which refers to the inode, not to the name.

`rm` removes a name. The blocks are freed only when the last name **and the last open file descriptor** are gone. In
between, the file still exists, still takes space, and the process can still write to it.

That is why two tools can disagree:

- `df` asks the filesystem how many blocks are in use.
- `du` walks the directory tree and adds up the files it finds by name.

`ls -l /proc/<pid>/fd` shows what a process has open. `lsof` and `fuser -vm <mount point>` show the same from the
file's side.

A log that is never **rotated** fills its disk. Rotation puts the old lines aside (often compressed) so the service
can start an empty file. Two common ways:

- **Move, then signal.** Rename the log, then tell the service to reopen its path, often with `SIGHUP`. No line is
  lost, but the service has to support the signal.
- **Copy, then truncate** (`copytruncate`). Copy the log, then empty the original in place. The service needs no
  change, but lines written between the copy and the truncate are lost, and the copy needs free space.

Here the service is `m4-svc` (`m4-svc --help`). It writes `/var/log/app/app.log` and keeps its pid in
`/var/log/app/m4-svc.pid`. The script `/usr/local/bin/m4-rotate DIR` rotates the log in `DIR`.

The volume keeps filling while you work. The `ms-hold` processes keep this lab's disk alive: do not kill them.

## Task 1: Find where the space went

Compare `df -h /var/log/app` with `du -sh /var/log/app`, then find what holds the difference. Useful: `lsof`,
`fuser`, `ls -l /proc/<pid>/fd`.

Save `/root/results/m4-space.txt`:

```text
pid=<process that holds the space>
fd=<its file descriptor number>
size_mib=<size of that file in MiB, whole number>
```

## Task 2: Free the space, keep the service

Make `df` and `du` agree again. The same `m4-svc` process (same PID, not a restart) must keep running and write to a
`/var/log/app/app.log` that exists.

## Task 3: Fix the rotation

Change `/usr/local/bin/m4-rotate` so that a rotation never leaves a deleted file open. It must still keep the old
lines in `app.log.1` or `app.log.1.gz`, start an `app.log` that the service writes to, and work on the directory
given as its argument. The script is POSIX `sh` (it runs as `sh m4-rotate DIR`), so no bash-only syntax.

Then rotate the real log with your script. An earlier rotation left `app.log.1.gz`, and the script refuses to
overwrite it, so move it away first:

```sh
mv /var/log/app/app.log.1.gz /root/
sh /usr/local/bin/m4-rotate /var/log/app
```

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| ext4, file descriptor and unlink behaviour, `df`, `du`, `lsof`, signals | The service and the rotation script are small lab programs |
| The space comes back when the last descriptor closes | The service writes 64 KiB/s, so the volume fills in minutes, not days |
| The kernel block layer and device-mapper | The disk is a sparse file inside the node |
