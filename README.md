# Linux Storage

A lab course on Linux storage for [mira](https://github.com/mirastacklabs-ai/mira-lab-core): block devices,
filesystems, inodes, I/O performance, durability and software RAID, taught by fixing faults in running containers.

## Install

1. Install `mira` v0.3.0 or later from the
   [mira-lab-core releases](https://github.com/mirastacklabs-ai/mira-lab-core/releases).
2. On macOS, start the lab VM with `mira vm up`; it loads the kernel modules the course needs (`dm_delay`,
   `dm_flakey`, `raid1`). On Linux, load them with `sudo modprobe -a loop dm_delay dm_flakey raid1`.
3. Add the course and start the first lab:

```sh
mira course add storage
mira lab start storage/m1
mira lab check
```

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| ext4, the VFS and block layers, device-mapper, mdadm | Disks are loop devices backed by files in the lab node |
| The kernel's I/O counters and faults injected by device-mapper | Speed depends on the VM disk; power loss is emulated |

Every lab node is a privileged container. Containers share the lab VM's kernel, so loop, dm and md devices are
visible across them; a lab only ever touches the devices it created.

## License

Apache-2.0, see [LICENSE](LICENSE). Development notes are in `CONTRIBUTING.md` in the repository.
