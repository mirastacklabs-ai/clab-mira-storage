# clab-mira-storage — Engineering Plan

## 1. Purpose

Containerlab labs for Linux storage: block devices, filesystems, inodes,
I/O performance, durability and RAID, taught by fixing faults.

## 2. Outcomes

- Explain the storage stack: VFS → filesystem → block layer → device
- Diagnose disk-full vs inode-full and deleted-but-open files
- Measure and attribute slow I/O
- Reason about fsync and crash durability
- Operate and recover software RAID

## 3. Real vs Modelled

| Real | Modelled / Limited |
|---|---|
| ext4/xfs, VFS, block layer, mdadm, device-mapper | Disks are loop devices backed by files |
| dm-delay, dm-flakey, dm-dust for faults | Device speed depends on the VM disk |
| fio, iostat, lsof, debugfs | Power loss is emulated (dm-flakey drop_writes + umount) |

## 4. Depends On

- mira-lab-core >= C2
- VM kernel with `dm_delay`, `dm_flakey`, `dm_dust`, `raid1`, `raid456`, `loop` (**verify first — P0 finding**)

## 5. course.yaml

```yaml
id: storage
title: Linux Storage
requires: [compute, memory]
vm: {profile: default, modules: [loop, dm_delay, dm_flakey, dm_dust, raid1, raid456]}
teacher: teacher/instructions.md
show_allowlist: ["df -h", "df -i", "lsblk", "iostat -x 1 3", "cat /proc/mdstat", "mount", "cat /proc/*"]
telemetry: {exporters: [host], dashboards: dashboards/}
```

## 6. Lab Catalog

| Folder | Module | Title | Level | Fault (topology `exec:`) | Key checks |
|---|---|---|---|---|---|
| m1-block-devices | M1 | Block devices & mounts | L1 | Unformatted loop device | Mounted at path; survives remount |
| m2-inodes-links | M2 | Inodes & links | L1 | Dangling symlinks | All links resolve |
| m3-disk-vs-inode-full | M3 | Disk vs inode full | L2 | Millions of tiny files | Writes succeed; cause saved |
| m4-deleted-open-file | M4 | Deleted but open | L2 | Process holds a deleted log | df and du agree; service still up |
| m5-slow-io | M5 | Slow I/O | L2 | dm-delay on data volume | Device + latency saved |
| m6-fsync-durability | M6 | fsync & durability | L3 | App writes without fsync; emulated crash | Data survives crash test |
| m7-raid | M7 | RAID degrade & rebuild | L3 | mdadm member failed via dm-flakey | Array clean in /proc/mdstat |
| m8-troubleshooting | M8 | Incident: DB stalls | L4 | m4 + m5 + full journal volume | Write latency below target |

## 7. Telemetry

Host exporter: diskstats (await, util, queue), PSI io, fs usage + inodes, mdstat.
Dashboards: `io-overview.json`, `filesystems.json`.

## 8. Milestones

| Milestone | Scope | Exit criteria |
|---|---|---|
| G0 | **P0 finding: dm/loop/md modules in pinned VM kernel (arm64 + amd64)** | Written in docs/findings, go/no-go |
| G1 | Repo, course.yaml, m1, m2 | Smoke green |
| G2 | m3, m4, m5 | No leaked loop/dm devices after `mira lab stop` |
| G3 | m6, m7 | Crash emulation reliable 10/10 |
| G4 | m8 + instructor kit | — |

## 9. Risks

| Risk | Mitigation |
|---|---|
| Modules missing from the pinned kernel | G0 before any lab work (same as p0-rdma-on-colima) |
| Stale loop/dm devices after a crash or reset | Teardown hook + smoke check for leaks |
| Privileged nodes can reach host-mounted paths | Back the loop files only with files under the lab directory; never real devices |
