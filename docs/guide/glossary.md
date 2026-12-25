# Glossary

| Term | Meaning |
|---|---|
| Block device | Something the kernel reads and writes in blocks, addressed by number. It has a name under `/dev` |
| major:minor | The pair of numbers by which the kernel identifies a device. Names are for people |
| Loop device | A block device backed by a file |
| Sparse file | A file that takes space only for the parts that were written |
| Device-mapper (dm) | The kernel framework for virtual block devices built on other devices |
| Target | What a range of a dm device does with requests, such as `linear` |
| Table | The list of `start length target arguments` lines that defines a dm device |
| `linear` | A dm target that passes requests to another device unchanged |
| dm-delay | A dm target that holds each request for a set time before passing it on |
| dm-flakey | A dm target that misbehaves on demand, for example by silently dropping writes |
| `error` | A dm target that fails every request |
| md | The kernel's software RAID driver, managed with `mdadm` |
| RAID1 | A mirror: every member holds the same data |
| md superblock | The record on each member that says which array it belongs to and in what role |
| Degraded | An array with a member missing. It still serves, with less or no redundancy |
| Resync | Making the members of an array agree again |
| Recovery, rebuild | Copying data onto a new member |
| Write-intent bitmap | A record of the regions with writes in flight or missed by a member, so that only they are copied |
| VFS | The kernel layer that gives every filesystem the same system calls |
| Superblock | A filesystem's own record of its size, state and layout. md has a superblock of its own |
| Inode | The record of one file: type, owner, size and where the data is. It holds no name |
| Dentry | A directory entry, mapping a name to an inode; also the kernel's cached copy of one |
| Hard link | Another name for the same inode. It cannot cross filesystems |
| Link count | The number of names that point at an inode |
| Symbolic link | A small file that holds a path, followed each time it is used. It can point at nothing |
| File descriptor | A process's handle on an open file. It refers to the inode, not the name |
| Unlink | Removing a name. The space is freed when no name and no open descriptor is left |
| Mount | Attaching a filesystem to a directory |
| `ENOSPC` | "No space left on device": out of blocks or out of inodes |
| Reserved blocks | Blocks that ext4 keeps for root, 5% by default |
| Page cache | File data kept in memory |
| Dirty page | A page changed in memory and not yet written to the device |
| Writeback | The kernel writing dirty pages to the device later |
| Journal | ext4's log of metadata changes, replayed after a crash so that the filesystem stays consistent |
| `fsync` | Returns when a file's data and metadata are on the device |
| `fdatasync` | Like `fsync`, but writes only the metadata needed to read the data back |
| `O_SYNC`, `O_DSYNC` | Open flags that make each write behave as if followed by `fsync` or `fdatasync` |
| `O_DIRECT` | An open flag that bypasses the page cache. It does not by itself make data durable |
| Group commit | One sync that covers many entries, acknowledged together after it returns |
| IOPS | Read and write requests per second |
| Throughput | Data moved per second |
| `await` | Average time a request took, queueing included, in milliseconds (`r_await`, `w_await`) |
| `aqu-sz` | Average number of requests in flight |
| `%util` | Share of time with at least one request in flight. It is not latency |
| PSI | Pressure stall information: the share of time tasks waited, here in `/proc/pressure/io` |
| Log rotation | Putting old log lines aside so that a log does not grow without limit |
| USE | A triage method: utilisation, saturation and errors, one resource at a time |
| SLO | Service level objective: a target such as "90% of recent samples are good" |
