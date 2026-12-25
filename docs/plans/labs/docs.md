# Brief F9: Learner, instructor and contributor docs

| Field | Value |
|---|---|
| Task in plan | F9 (first pass in wave B from the briefs; final pass after F1–F7 merge) |
| Worktree / branch | `/Users/aarvee/repos/github/public/clab-mira-storage-wt/docs` / `lab/docs` |
| Edit only | `README.md`, `CONTRIBUTING.md`, `docs/guide/**` |
| Model | compute's `README.md` and `CONTRIBUTING.md` (read-only) |

## Rules

- Read the plan (Global Constraints, Decisions, "What v0.3.0 does", Devices, Lab contract) and the lab briefs.
  After F1–F7 merge, read the final lab READMEs on `g0-g4` and align names, commands and formats.
- Docs only: no VM, no slot. `make lint-md` clean. No video or marketing content (D20). Stage by name; `git commit
  -s` with the trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; do not push; never spawn
  subagents. Blocked: report and stop.

## Deliverables

Installed with the course (`extract.go:25` allows only these top-level names): **`README.md`** only. Repo only:
`CONTRIBUTING.md`, `docs/guide/`.

1. **`README.md`** (learner landing page, installed): what the course teaches (concept §2), prerequisites, install
   with `mira` v0.3.0 (download the release, checksum, `mira vm up` loads `loop dm_delay dm_flakey raid1` from
   `vm.modules`, `mira course add storage`, `mira lab start storage/m1`), the tutor (`claude mcp add mira -- mira mcp`
   or opencode with the same command; what it can and cannot see, `mira-storage snapshot`), the panel (`mira lab
   panel`), the lab table (alias, title, level, symptom), what's real vs modelled (concept §3, adjusted: no dm_dust),
   a short troubleshooting list, links to `docs/guide/` on GitHub.
2. **`docs/guide/storage-stack.md`**: VFS → filesystem → page cache → block layer → device-mapper → loop → file,
   with a text diagram, where each lab sits, and which tool reads which layer.
3. **`docs/guide/labs.md`**: one section per lab: goal, symptom, tools, the concept it lands, link to its README.
4. **`docs/guide/glossary.md`**: block device, major:minor, loop, device-mapper, target, table, md, superblock,
   inode, dentry, hard/soft link, page cache, dirty page, writeback, journal, fsync/fdatasync, await, aqu-sz, %util,
   PSI, ENOSPC, degraded, resync, bitmap, and more as the labs use them.
5. **`docs/guide/troubleshooting.md`**: missing modules (`grep -E '^(dm_delay|dm_flakey|raid1) ' /proc/modules` in a
   node; `mira vm up`; the G0 reload command for developers), "no free loop device", leaked devices (`mira-storage
   list`; why md arrays outlive a lab, D11; how the next lab start sweeps them; the one-line sweep with a throwaway
   node), a lab that stays "not ready", `dmsetup suspend` without `resume` (frozen volume), slow VM noise in
   `iostat`, `lab reset` vs `lab stop`.
6. **`docs/guide/tutor.md`**: connecting the tutor through `mira mcp` (Claude Code, opencode), the `show`
   allowlist of this course and why `df`/`lsblk` are missing (core #11), the snapshot workaround, the panel next to it.
7. **`docs/guide/instructor.md`**: how to run the course for a group, what `teacher/` holds (instructions, slides,
   rubric, answers), how grading uses `/root/results` and the rubric.
8. **`CONTRIBUTING.md`** (extends T0's): dev loop (T0.9), worktrees, VM slots, `make leak-check`/`leak-sweep`, the
   helper API rule (devices only via `ms_*`), the image is controller-only, thresholds and the probe matrix (§5,
   P1), `make sync-m8`, release steps.

## Done

`make lint-md` clean; every command in the docs exists in the plan or a lab; commit on `lab/docs`; report the file
list. Final pass: a second commit after the labs merge.
