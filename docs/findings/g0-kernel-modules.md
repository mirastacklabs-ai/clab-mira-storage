# G0: kernel modules and block-device access (P0 finding)

Date: 2026-12-26. Verdict: **go**, with `vm.modules` in `course.yaml` (core >= 0.3.0) and dm_dust dropped.

## Shared lab VM (colima-mira, arm64, kernel 7.3.6-070306-generic, cgroup v2)

Tested in a privileged `debian:trixie-slim` container, the way a containerlab `kind: linux` node runs:

| Feature | Result |
|---|---|
| `losetup -f --show <file>` | works; the VM pre-creates `/dev/loop0`–`loop7` |
| `dmsetup create` (linear) | works with `--noudevsync`, then `dmsetup mknodes` (no udev in the node) |
| `mkfs.ext4` + `mount` on a dm device | works |
| `io.max` (`wbps=1048576` on the dm device) | throttles exactly: 4 MiB in 4.01 s; `io.stat` and `io.pressure` of the cgroup record it |
| Teardown (`umount`, `dmsetup remove`, `losetup -d`) | no loop or dm device left |
| Built-in modules | `loop`, `dm_mod`, `md_mod`; dm targets `linear`, `striped`, `error` |
| Loadable, not loaded at first | `dm_delay`, `dm_flakey`, `raid1`, `raid456`, `xfs` (`.ko.zst` in the VM's `/lib/modules`) |
| Missing | `dm_dust` (not built for this kernel) |

Owner's ruling: load the modules once on the shared VM; `course.yaml` declares them in `vm.modules` so learners'
`mira vm up` loads them. Done on 2026-12-26 (gone after a VM restart; rerun to restore):

```sh
docker --context colima-mira run --rm --privileged -v /lib/modules:/lib/modules:ro debian:trixie-slim \
  sh -c 'apt-get update -qq && apt-get install -y -qq kmod >/dev/null && modprobe -a dm_delay dm_flakey raid1'
```

## GitHub runners (ubuntu-24.04 and ubuntu-24.04-arm)

`sudo modprobe` on the runner host: `loop`, `dm_mod`, `dm_delay`, `dm_flakey`, `raid1`, `raid456`, `xfs`, `dm_raid`
all load; `dm_dust` is missing. In a privileged container: a dm-delay device, a dm-flakey `drop_writes` device and an
md raid1 array over a dm-flakey leg and a loop device all came up and tore down cleanly. CI loads the modules in a
step before the replay.

## Consequences for the labs

- No lab uses dm_dust (concept §3 listed it as a tool only).
- Device names are global in the VM kernel: every loop, dm and md device a lab creates carries a per-instance prefix,
  and is removed on lab stop.
- Containers see the VM's `/dev/loopN` nodes only as created at container start; a node must `mknod` any loop,
  dm or md node it gets later.
