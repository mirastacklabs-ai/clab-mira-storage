# M6: Saved entries that vanish

Level: L3. After a power cut the ledger had fewer entries than the clients were told were saved.

```sh
mira lab start storage/m6
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m6-fsync-durability-node bash
```

## Background

`m6-ledger` takes entries from clients, appends them to `/srv/ledger/ledger.dat` and acknowledges each one
("saved") by appending a line to an ack file. The question of this lab is what "saved" has to mean.

A `write()` that returns has copied the data into the **page cache**, the kernel's memory. The page is now *dirty*.
**Writeback** puts it on the disk later: when it is old enough (`dirty_expire`, about 30 s), when memory runs short,
or when somebody asks. A crash loses whatever has not been written back.

An ext4 filesystem keeps a **journal** so that its own structure survives a crash. It commits every `commit=` seconds
(5 by default, 60 here). The journal protects the filesystem, not your application's promise: a file can come back
consistent and still be shorter than what you told a client.

To ask for durability, a program has these tools:

| Call or flag | What is on the disk when it returns |
|---|---|
| `fsync(fd)` | the file's data and all its metadata |
| `fdatasync(fd)` | the data, and the metadata needed to read it back (such as the size) |
| open with `O_DSYNC` | every `write()` behaves as if followed by `fdatasync` |
| open with `O_SYNC` | every `write()` behaves as if followed by `fsync` |

Waiting for the disk costs time, often milliseconds per call. Real systems pay it once for many entries (batching,
or **group commit**) and acknowledge the whole batch only after the sync returns.

`m6-crash` emulates a power cut: it runs `m6-ledger`, makes the disk silently drop every write from that moment on,
unmounts, forgets the cached blocks, then brings the disk and the filesystem back. It prints how many entries were
acknowledged and how many of those are still in the ledger. Close your shells inside `/srv/ledger` before you run it.

This node's disk carries its own prefix (`mira-storage id`, `mira-storage list`). The `ms-hold` processes keep it
alive: do not kill them. Do not use `sync` to test your idea: it would flush the data and hide what you are looking
for.

## Task 1: Show that saved entries get lost

Run `m6-crash` and compare what was acknowledged with what survived. Save `/root/results/m6-loss.txt`:

```text
acked=<entries acknowledged>
lost=<acknowledged entries that are gone>
```

## Task 2: Make every saved entry survive

The source is `/root/m6-fsync-durability-src/m6-ledger.c`. Fix it, rebuild, and test with the same tool:

```sh
make -f /usr/local/share/mira-storage/app.mk -C /root/m6-fsync-durability-src install
m6-crash
```

Nothing that was acknowledged may be lost, whenever the power fails. `mira lab check` repeats the test on a throwaway
disk, once after the program ends and once while it is still running.

Write the ledger with `write()` or `pwrite()`: the check reads these calls.

To see the calls a program makes:

```sh
strace -f -e trace=write,fsync,fdatasync m6-ledger --dir /srv/ledger --acks /dev/null --count 3 --run 0
```

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The page cache, writeback, ext4 and its journal replay at mount | The power cut: device-mapper drops the writes, then an unmount |
| Unsynced data is really lost | The machine keeps running; a disk's own write cache is not modelled |
| `write`, `fsync`, `fdatasync`, `O_DSYNC` | `commit=60` widens the window that a default server has at 5 s |
| | The disk is a sparse file inside the node; this lab has no dashboards |
