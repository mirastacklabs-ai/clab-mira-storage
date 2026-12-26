# Linux Storage: slides

## Introduction

### 1. The course in one line

- Follow a byte from `write()` to the disk
- Then break each layer and find it
- Eight labs, one node each

> Every lab starts from a symptom a user would report.

### 2. The storage stack

- System call and VFS
- Page cache
- Filesystem (ext4)
- Block layer: md and device-mapper
- Device

> Draw it once and point at the layer in every module.

### 3. The arc

- M1 device, M2 names
- M3 and M4 space
- M5 latency, M6 durability
- M7 redundancy, M8 incident

> Each module answers one question about the layer below the last.

### 4. How the labs work

- `mira lab start`, `docker exec -it clab-mira-storage-<lab id>-node bash`
  (macOS: add `--context colima-mira-lab` after `docker`)
- `mira lab check` reads live state
- Two hints per check
- Answers go in `/root/results`

> Results are lost at stop; collect them first.

### 5. What is modelled

- Disks are files behind loop devices
- Faults come from device-mapper targets
- Speed depends on the VM

> Be open about this; the tools and the kernel paths are real.

## M1: Block devices and mounts

### 1. Concept

- A block device has a name and `major:minor`
- Devices stack: loop under device-mapper
- A new device has no filesystem
- A mount attaches a filesystem to a directory

> The number is what the kernel uses; names are for people.

### 2. The tool view

- `lsblk`, `lsblk -s`, `dmsetup ls --tree`
- `blkid`
- `findmnt`
- `/sys/block/<name>/size` in 512-byte units

> Have someone convert a `size` value to MiB.

### 3. The situation

- A 256 MiB disk was attached and never set up
- A spare disk is there too
- Nothing is broken

> The risk is formatting the wrong one.

### 4. The path

- Find by size and node prefix
- Confirm it is empty with `blkid`
- `mkfs.ext4 -L`, then mount
- Add an fstab line

> Create files only after the mount, or they land underneath it.

### 5. The fix that lasts

- Name the filesystem by `UUID=` or `LABEL=`
- Never by `/dev/dm-N`
- Test with `umount` and `mount /srv/data`

> Ask what a reboot can renumber.

### 6. Takeaway

- Device, filesystem, mount, fstab: four separate things
- Test the fstab line before you need it

> Bridge: what is inside the filesystem?

## M2: Inodes and links

### 1. Concept

- An inode is the file; a directory maps names to inodes
- Hard link: a second name
- Symbolic link: a stored path
- Relative targets start at the link's directory

> Neither hard-linked name is the original.

### 2. The tool view

- `ls -li`, `stat -c '%i %h'`
- `readlink`, `realpath`
- `find -xtype l`

> Show a dangling link: `readlink` works, `realpath -e` fails.

### 3. The fault

- A deploy renamed directories
- A restore copied a file back
- The app cannot read its config; a report is stale

> Two symptoms, two different link types.

### 4. Diagnosis

- List every dangling link first
- Read each target from the link's directory
- Compare inode numbers of the two ledgers

> A `cp` never shares the source's inode; many editors write a new one.

### 5. The fix

- `ln -sfn <target> <link>`
- Create a missing target directory
- `ln -f <newer> <other name>`

> Say which file survives before pressing enter.

### 6. Takeaway

- Names are cheap; inodes hold data
- A copy breaks a hard link silently

> Bridge: inodes are also a limited resource.

## M3: Disk full vs inode full

### 1. Concept

- Blocks hold contents
- Inodes describe files, even empty ones
- ext4 fixes the inode count at `mkfs`
- Some blocks are reserved for root

> Either one running out gives `ENOSPC`.

### 2. The tool view

- `df -h` and `df -i`
- `du -sh` and `du --inodes -s`
- `dumpe2fs -h`

> `df` asks the filesystem; `du` adds up names.

### 3. The fault

- Writes fail on two volumes
- Same error text
- One volume looks mostly empty

> Which volume has which problem is random at each start.

### 4. Diagnosis

- Compare both `df` views per mount
- Find which directory holds the files
- Decide what is stale and what is pending work

> `queue/` is work in progress.

### 5. The fix

- Remove stale session and export files
- `find -delete` for very many files
- Leave headroom; growing the volume also works

> Freeing one file's worth is not a fix.

### 6. Takeaway

- Monitor inodes as well as space
- The error message does not say which ran out

> Bridge: what if the space is used by nothing you can see?

## M4: Deleted but open

### 1. Concept

- `rm` removes a name
- Blocks are freed at the last name and last close
- A descriptor refers to the inode

> Ask who still knows about a file with no name.

### 2. The tool view

- `df` against `du`
- `lsof +L1`
- `ls -l /proc/<pid>/fd`, `fuser -vm`

> The gap between `df` and `du` is the clue.

### 3. The fault

- A rotation renamed and compressed the log
- The service was never told
- It still writes to a deleted file

> The path reads `app.log.1 (deleted)`.

### 4. Diagnosis

- Find the holder's PID and descriptor
- Read its size
- Read the service's `--help`

> Look for a way to make it reopen.

### 5. The fix

- `SIGHUP` to reopen
- Rotation: move then signal
- Or copy then truncate, which can lose lines

> Discuss the trade-off and the space a copy needs.

### 6. Takeaway

- Rotation is a contract with the writer
- A restart works but costs an outage

> Bridge: space is fine, now it is slow.

## M5: Slow I/O

### 1. Concept

- A request crosses every layer
- `await` is time per request
- `aqu-sz` is about rate times await
- `%util` is not latency

> Little's law, with one worked number.

### 2. The tool view

- `iostat -x`
- `pidstat -d`
- `/proc/pressure/io`
- `dmsetup ls --tree` and `table`

> Skip the first `iostat` report: it is the average since boot.

### 3. The fault

- Users say the database is slow
- Another volume moves far more data
- One layer under the database adds delay

> Do not reveal which until they measure.

### 4. Diagnosis

- Compare `w_await` across this node's devices
- Map `dm-N` to a mount
- Read its table

> Throughput blames the wrong volume.

### 5. The fix

- Suspend, reload a `linear` table (a zero delay is not enough), resume
- Same loop device, same filesystem
- The database keeps running

> Moving the data is not a fix here.

### 6. Takeaway

- Measure latency where the user waits
- Busy is not slow

> Bridge: fast writes, but are they safe?

## M6: Saved entries that vanish

### 1. Concept

- `write()` fills the page cache
- Writeback happens later
- `fsync` and `fdatasync` wait for the device
- The journal protects the filesystem, not your data

> Define what an acknowledgement promises.

### 2. The tool view

- `strace -e trace=write,fsync,fdatasync`
- `m6-crash`: acknowledged against survived
- `/proc/pressure/io`

> No sync call in the trace is the finding.

### 3. The fault

- After a power cut, saved entries are gone
- The program acknowledged them
- The data was still in memory

> The cut is modelled with dm-flakey.

### 4. Diagnosis

- Reproduce the loss first
- Read the write and acknowledge loop
- Locate the moment of the promise

> Proof before fix.

### 5. The fix

- `fdatasync` before the acknowledgement
- Or `O_DSYNC`, or a batch synced before its acknowledgements
- Keep `write()` or `pwrite()` for the ledger, and test with the same crash

> Group commit: fewer syncs, later acknowledgements.

### 6. Takeaway

- Durability costs latency
- Test it by cutting power, not by reading code

> Bridge: and if the disk itself dies?

## M7: RAID degrade and rebuild

### 1. Concept

- raid1 mirrors two members
- Degraded: serving, no redundancy
- Rebuild copies to a new member
- A write-intent bitmap records changed regions

> RAID is not a backup.

### 2. The tool view

- `cat /proc/mdstat`
- `mdadm --detail`
- `/sys/block/<md>/md/`

> Read `[2/1] [U_]` aloud.

### 3. The fault

- Monitoring says the array is degraded
- One member fails every I/O
- The filesystem still works

> Nothing is down, and that is the danger.

### 4. Diagnosis

- Find this node's array
- Find the faulty member: it differs per start
- Note the state

> `/proc/mdstat` also shows other nodes' arrays.

### 5. The fix

- Remove the failed member
- Add a new disk, watch the recovery
- Add a bitmap

> All with the filesystem mounted.

### 6. Takeaway

- Alert on degraded
- Practise replacement before you need it

> Bridge: now several things at once.

## M8: Incident

### 1. Concept

- One symptom, several causes
- Triage before theory
- An objective says when you are done: 90% good of 120 one-second samples

> Do not name the causes on the slide or aloud.

### 2. The tool view

- Per volume: space, inodes, latency, errors
- Per process: I/O, open files
- The objective's own log

> Utilisation, saturation, errors.

### 3. The ticket

- The order database stalls for seconds
- Nothing was deployed
- Do not restart it

> Let the room ask questions as if on call.

### 4. The diagnosis path

- Measure each volume
- Rule causes in or out
- Fix one, verify, look again

> A fixed symptom may hide the next one.

### 5. The fixes

- Free space safely
- Keep data in place
- Delete only what is backed up elsewhere

> Ask what each shortcut would have cost.

### 6. Takeaway

- Write the cause as a mechanism
- Add the alert that would have told you earlier

> The report is part of the fix.

## Wrap-up

### 1. The stack again

- Which layer was each fault on?
- Which tool showed it?

> Let learners fill in the table.

### 2. Habits

- Measure before and after
- Change one thing
- Know which device you are changing

> The habits transfer beyond Linux.

### 3. What the lab did not show

- Real disks fail slowly and partly
- Other filesystems and RAID levels
- Backups and restore tests

> Name the gaps honestly.
