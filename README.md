# Linux Storage

A lab course on Linux storage for [mira](https://github.com/mirastacklabs-ai/mira-lab-core): block devices,
filesystems, inodes, I/O performance, durability and software RAID, taught by fixing faults in running containers.

You learn to:

- explain the storage stack, from a system call down to a block device;
- diagnose a full disk, full inodes and space held by a deleted file;
- find which device makes a program wait, and prove it with numbers;
- say what "saved" means when the power can fail;
- repair a degraded mirror without unmounting it.

## You need

- macOS on Apple Silicon with [Colima](https://github.com/abiosoft/colima) and the Docker CLI, or Linux (amd64 or
  arm64) with Docker Engine and cgroup v2.
- `mira` (mira-lab-core) v0.3.0 or later.
- Kernel modules `loop`, `dm_delay`, `dm_flakey` and `raid1` in the kernel that runs the labs.

The course lists `compute` and `memory` as recommended first. That is advice only.

## Install

1. Download `mira` from the [mira-lab-core releases](https://github.com/mirastacklabs-ai/mira-lab-core/releases) and
   check it against `checksums.txt`. Set `os` and `arch` for your machine:

   ```sh
   v=0.3.0 os=darwin arch=arm64
   base=https://github.com/mirastacklabs-ai/mira-lab-core/releases/download/v$v
   curl -fLO "$base/mira_${v}_${os}_${arch}.tar.gz"
   curl -fLO "$base/checksums.txt"
   shasum -a 256 --ignore-missing -c checksums.txt   # Linux: sha256sum --ignore-missing -c checksums.txt
   tar -xzf "mira_${v}_${os}_${arch}.tar.gz" mira
   ```

   Put `mira` somewhere on your `PATH`.

2. Add the course. Do this before creating the VM, so that the VM gets the course's kernel modules:

   ```sh
   mira course add storage
   ```

3. On macOS, create or repair the lab VM. It loads the modules:

   ```sh
   mira vm up
   ```

   On Linux, load them yourself: `sudo modprobe -a loop dm_delay dm_flakey raid1`.

4. Start the first lab:

   ```sh
   mira lab start storage/m1
   # open the node; macOS: add --context colima-mira-lab after docker
   docker exec -it clab-mira-storage-m1-block-devices-node bash
   mira lab check            # run the checks
   mira lab hint             # one hint at a time
   mira lab stop             # destroy the lab
   ```

`mira lab reset` redeploys the lab from scratch. Results you save under `/root/results` in the node are lost at stop
and reset.

## Labs

| Lab id | Alias | Title | Level | The symptom |
|---|---|---|---|---|
| `m1-block-devices` | `m1` | Block devices and mounts | L1 | A new disk was attached and nobody set it up |
| `m2-inodes-links` | `m2` | Inodes and links | L1 | The app cannot read its config; a report shows stale data |
| `m3-disk-vs-inode-full` | `m3` | Disk full vs inode full | L2 | "No space left on device", yet `df -h` shows room |
| `m4-deleted-open-file` | `m4` | Deleted but open | L2 | A log volume fills up, but `du` finds almost nothing |
| `m5-slow-io` | `m5` | Slow I/O | L2 | Writes to `/srv/db` are slow |
| `m6-fsync-durability` | `m6` | Saved entries that vanish | L3 | A power cut loses entries that were reported saved |
| `m7-raid` | `m7` | RAID degrade and rebuild | L3 | Monitoring says the RAID is degraded |
| `m8-troubleshooting` | `m8` | The database stalls | L4 | The order database stalls for seconds at a time |

See [the labs](https://github.com/mirastacklabs-ai/clab-mira-storage/blob/main/docs/guide/labs.md) for goals and
tools.

## Learn with your own AI tutor

`mira mcp` turns the AI assistant you already use into a lab instructor: it knows where you are, asks before it
tells and follows the hint ladder. The project ships no AI; your assistant's provider sees what you say to it.

```sh
claude mcp add mira -- mira mcp
```

For opencode, and for what the tutor can and cannot see, read
[the tutor guide](https://github.com/mirastacklabs-ai/clab-mira-storage/blob/main/docs/guide/tutor.md). It cannot run
`df`, `lsblk`, `lsof`, `dmsetup` or `mdadm`. When it needs their output, run `mira-storage snapshot` in the node and
the tutor reads the result.

## Panel

While a lab runs, `mira lab panel` serves its tasks, checks and hints at `http://127.0.0.1:13100`. This course has no
dashboards yet, so the topology pane says that telemetry is off.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| ext4, the VFS, page cache and block layers, device-mapper, md RAID | Disks are loop devices backed by sparse files in the lab node |
| The kernel's I/O counters; `iostat`, `lsof`, `dmsetup`, `mdadm` | Faults are made with device-mapper; a real disk fails in messier ways |
| Unsynced data really is lost in the power-cut lab | The power cut is emulated; the machine keeps running |
| | Speed depends on the VM and its host |
| | Services and databases in the labs are small lab programs |

Every lab node is a privileged container. Containers share the lab VM's kernel, so loop, dm and md devices are
visible across them. A lab only ever touches the devices it created, and you should too: `mira-storage list` shows
yours.

## When something fails

| Symptom | Try |
|---|---|
| A lab does not start, or a device target is missing | `mira vm up` (macOS) or `sudo modprobe -a loop dm_delay dm_flakey raid1` (Linux) |
| `network clab not found` | Two labs started at once. Start them one at a time |
| `docker exec` finds no container | Pass the context: `docker --context colima-mira-lab ...` |
| The lab runs on the wrong Docker engine | Set `MIRA_DOCKER_CONTEXT` |
| Every command on a volume hangs | A suspended dm device: `dmsetup resume <name>` |

More in [Troubleshooting](https://github.com/mirastacklabs-ai/clab-mira-storage/blob/main/docs/guide/troubleshooting.md).

## Guides

In the repository, under [`docs/guide/`](https://github.com/mirastacklabs-ai/clab-mira-storage/tree/main/docs/guide):
the storage stack, the labs, a glossary, troubleshooting, the tutor and the instructor guide.

## License

Apache-2.0, see [LICENSE](LICENSE). Development notes are in `CONTRIBUTING.md` in the repository.
