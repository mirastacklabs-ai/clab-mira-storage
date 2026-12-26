# M7: RAID degrade and rebuild

Level: L3. Monitoring says the RAID on the file server is degraded. Nobody has looked yet.

```sh
mira lab start storage/m7
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m7-raid-node bash
```

## Background

A **RAID** array joins several disks into one block device. RAID 0 stripes (speed, no redundancy), RAID 5 and 6 add
parity, and **RAID 1** mirrors: every member holds the same bytes. This server uses RAID 1, the simplest level: it
survives the loss of a disk without any calculation, and a replacement is rebuilt by copying.

Linux software RAID is the **md** driver, managed with `mdadm`. Each member carries an **md superblock** that says which
array it belongs to (a UUID) and what its role is, so an array can be put together again from its disks.

Where to look:

- `cat /proc/mdstat`: every array of the kernel. `[2/2] [UU]` is two of two members up; an underscore is a missing one.
- `mdadm --detail <array>`: the array's state, the number of failed devices and the role of every member.
- `/sys/block/<md>/md/`: the same as files (`degraded`, `sync_action`, `dev-*/state`, `bitmap/location`).

Array states you will meet: **clean** (all writes are on disk), **active** (writes in flight), **degraded** (a member is
missing), **recovering** (a new member is being filled). Member roles are *active sync*, *spare* and *faulty*.

A degraded mirror still serves reads and writes, which is why nobody notices. It has no redundancy left: the next
failure loses the data. That makes it an incident even though nothing is down.

A **resync** makes the members agree again (after creation or a crash); a **recovery** (rebuild) copies the data onto a
new member. Without more information both copy the whole disk. A **write-intent bitmap** records which regions have
writes in flight or missed by an absent member, so a member that comes back needs only those regions copied. It does
not shorten the rebuild of a brand new disk.

The data is on `/srv/raid`, and a small service appends to `/srv/raid/journal` every second. This node's devices carry
its own prefix: `mira-storage id` prints it and `mira-storage list` shows them. Make disks only with
`mira-storage disk new`.

`/proc/mdstat` shows other labs' arrays too; work only on yours. The `ms-hold` processes keep this lab's disks alive:
do not kill them.

## Task 1: Find the failed disk

Find this node's array and the member that failed. Save `/root/results/m7-raid.txt`:

```text
array=<md device, for example /dev/md127>
failed=<the failed member, for example /dev/mapper/...>
state=<the array's condition in one word>
```

## Task 2: Replace the disk and rebuild

Take the failed member out of the array and add a new disk of the same size:

```sh
mira-storage disk new <name> 128
```

Let the array rebuild. The filesystem stays mounted on `/srv/raid` and the data stays intact.

## Task 3: Make the next rebuild fast

Make the array keep a write-intent bitmap, so a member that drops out briefly and returns is caught up quickly.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The md raid1 driver, superblocks, `mdadm`, the rebuild and the bitmap | The disks are sparse files inside the node |
| ext4 staying mounted through failure and replacement | The dying disk is a device-mapper `error` target: a real disk fails partly, slowly, with SMART warnings |
| `/proc/mdstat` and `/sys/block/<md>/md/` | The disks are tiny, so the rebuild takes seconds instead of hours |
