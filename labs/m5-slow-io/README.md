# M5: Slow I/O

Level: L2. Users say the database is slow. One volume of this machine moves far more data than the other, so the team
blames it.

```sh
mira lab start storage/m5
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m5-slow-io-node bash
```

## Background

Two programs run on this node: `m5-db`, the database, works on `/srv/db`; a `fio` job streams data to `/srv/cache`.

### The path of a request

A write or read goes down a stack: the system call reaches the **VFS**, then usually the **page cache**, the
**filesystem** (ext4 here), the **block layer**, any **device-mapper** (dm) devices, the **loop** device and finally
the file that stands in for the disk. `fdatasync` waits until the data has reached the bottom. A request can lose time
at any layer, and the program that waits sees only the total.

### Reading `iostat -x`

| Column | Meaning |
|---|---|
| `r/s`, `w/s` | read and write requests completed per second |
| `rkB/s`, `wkB/s` | data moved per second |
| `r_await`, `w_await` | average milliseconds a request spent in the device, queueing included |
| `aqu-sz` | average number of requests in flight |
| `%util` | share of the time with at least one request in flight |

Little's law ties them together: `aqu-sz ≈ (r/s + w/s) × await`, with `await` in seconds.

`%util` is not latency. A device that serves many requests in parallel can show 100% and still answer quickly, and a
device that gets few requests can answer slowly and look almost idle. Throughput is not latency either.

### From a kernel name to a mount

`iostat` prints kernel names such as `dm-3`. `lsblk` shows name, `major:minor` and mount point together,
`dmsetup ls --tree` shows what sits on what, and `dmsetup table <name>` shows what each dm device does with a request.

### Who is waiting

`pidstat -d 1` shows reads and writes per process, `/proc/<pid>/io` the totals of one process, and
`/proc/pressure/io` the share of time in which tasks were stalled on I/O.

`iostat` also lists devices of other machines that share the kernel. Look at this node's devices (`mira-storage list`)
and leave the rest alone. The `ms-hold` processes keep this lab's disks alive: do not kill them.

## Task 1: Find the slow device

Find the device on which requests take long, and where it is mounted. Useful: `iostat -x 1 5`, `lsblk`,
`dmsetup ls --tree`, `pidstat -d 1 3`.

Save `/root/results/m5-slow.txt`:

```text
device=<the slow device>
kname=<its kernel name, dm-N>
mount=<its mount point>
await_ms=<the write latency you measured, in milliseconds>
```

## Task 2: Make the database fast again

Find what adds the wait and remove it, so that write latency is back to normal. Keep the data where it is: same
device, same filesystem, same contents. `m5-db` keeps running. Reads are graded as well as writes.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel block layer's accounting, device-mapper, ext4 | The slow device is emulated in the kernel's block layer; the latency is real kernel I/O time |
| `iostat`, `pidstat`, `lsblk`, `dmsetup`, PSI | The disks are files on the VM's disk, so latency numbers depend on the host |
