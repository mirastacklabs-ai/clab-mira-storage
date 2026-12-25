# Brief F8: Instructor kit (`teacher/`)

| Field | Value |
|---|---|
| Task in plan | F8 (wave A, no VM) |
| Worktree / branch | `/Users/aarvee/repos/github/public/clab-mira-storage-wt/kit` / `lab/kit` |
| Edit only | `teacher/` |
| Model | the compute kit: `/Users/aarvee/repos/github/public/clab-mira-compute/teacher/` (read-only) |

## Rules

- Read the plan's Global Constraints, Decisions (D4, D5, D16, D21), "What v0.3.0 does" (tutor, `show` allowlist)
  and Lab contract §8–§9, then the eight lab briefs `docs/plans/labs/m1.md` … `m8.md` on branch `plan` or `g0-g4`.
- Docs only: no VM, no slot, no lab runs. `make lint-md` must be clean (it runs in a container). Stage by name;
  `git commit -s` with the trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; do not push; never
  spawn subagents. Blocked: report and stop.

## Deliverables

1. **`teacher/instructions.md`** (course tutor text, wired by `course.yaml` `teacher:`; ≤ 48 KiB, plain Markdown,
   no persona; core appends it after its own rules with a preamble, `server.go:80-98`, so do not repeat core's
   rules). Sections: course arc (M1 → M8: device → filesystem → names/inodes → space → latency → durability →
   redundancy → incident); the storage stack in five lines; how to look (what `show` can run here: `iostat`,
   `pidstat -d`, `vmstat`, `ps`, `top -b -n1`, `cat /proc/pressure/io`, `cat /proc/<pid>/io|status`, cgroup
   `io.stat`/`io.pressure`; for `df`, `lsblk`, `findmnt`, `lsof`, `dmsetup`, `mdadm`, `/proc/mdstat`: ask the learner
   to run them or `mira-storage snapshot` and read `cat /root/results/snapshot.txt`; never claim to have run them);
   safety (only this node's devices, the `mst…` prefix from `mira-storage id`; never suggest real devices, a global
   `sync`, `drop_caches` or sysctls; `mdadm --stop` or `mkfs` on the wrong device needs `mira lab reset`); per-lab
   coaching stance in 2–4 lines each (the concept to land, the common wrong turn, when to point at the hint); what is
   modelled (loop-file disks, dm-delay, dm-flakey power cut, error-target disk failure).
2. **`teacher/slides.md`**: one `##` per module M1–M8 plus intro and wrap-up; per module 5–8 bullet slides (concept,
   the tool view, the fault, the diagnosis path, the fix, the takeaway); speaker notes as blockquotes.
3. **`teacher/rubric.md`**: per lab a table of criteria (diagnosis, fix, explanation, evidence in `/root/results`)
   with levels 0–3; the checks cover "fix", the instructor grades "explanation".
4. **`teacher/answers/m1.md` … `m8.md`**: expected `/root/results` contents (formats from the briefs), the root cause
   in two sentences, the commands, accepted alternatives (for example m3 growing the volume, m4 copytruncate, m5 a
   zero-delay table, m6 `O_DSYNC` or batched `fdatasync`), common wrong answers and why the checks reject them.
   Written from the briefs; the controller reconciles them with each merged `solution.md` at G1.

## Done

`make lint-md` clean; `wc -c teacher/instructions.md` ≤ 49152; commit on `lab/kit`; report the file list and sizes.
