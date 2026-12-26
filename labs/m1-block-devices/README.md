# M1: Block devices and mounts

Level: L1. A new 256 MiB disk was attached to this machine for the app's data, but nobody set it up.

```sh
mira lab start storage/m1
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m1-block-devices-node bash
```

## Background

Storage is a stack, from the bottom up:

1. A **block device** is something the kernel reads and writes in fixed-size blocks. It has a name under `/dev` and a
   pair of numbers, `major:minor`, that the kernel really uses. `/sys/block/<name>/` describes it; `size` there is in
   512-byte units.
2. Block devices can be **stacked**. A *loop* device makes a file look like a disk. A *device-mapper* (dm) device sits
   on top of other devices; a `linear` one just passes blocks through. `lsblk -s` and `dmsetup ls --tree` show what
   sits on what.
3. A new device holds no **filesystem**. `mkfs` writes one, with a UUID and an optional label. `blkid` reads them
   back.
4. A **mount** attaches a filesystem to a directory. Until then the directory is just a directory on the filesystem
   above it. `findmnt` shows the mount table.
5. `/etc/fstab` lists what to mount where: device spec, mount point, type, options, dump, fsck pass. Device names
   such as `/dev/dm-3` can change between boots, so the spec is usually `UUID=…` or `LABEL=…`.

This node's disks carry its own prefix: `mira-storage id` prints it and `mira-storage list` shows its devices. `lsblk`
also shows devices of other machines that share the kernel; leave them alone. The `ms-hold` processes keep this lab's
disks alive: do not kill them.

## Task 1: Find the new disk

Find the device-mapper device that was added for the data: 256 MiB, this node's prefix. Useful: `lsblk`, `lsblk -s`,
`dmsetup ls --tree`, `blkid`, `cat /sys/block/<name>/size`.

Save `/root/results/m1-disk.txt`:

```text
device=<path of the 256 MiB device-mapper device>
majmin=<major:minor>
fstype=<none, or the filesystem type on it>
```

## Task 2: Format and mount the disk

Put an ext4 filesystem with the label `appdata` on the disk, mount it on `/srv/data`, then create the file
`/srv/data/ready` (any content).

## Task 3: Make the mount survive a remount

Add a line to `/etc/fstab` that names the filesystem by `UUID=` or `LABEL=`, with mount point `/srv/data` and type
`ext4`, so that `mount /srv/data` works with nothing else.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel block layer, device-mapper, ext4, mounts and `/etc/fstab` | The disks are sparse files inside the node |
| `lsblk`, `blkid`, `findmnt`, `mkfs.ext4` | No reboot: fstab is tested by a remount, and is not read at start |
