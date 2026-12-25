# Running the course for a group

This page is for instructors. It names how labs are built, so do not hand it to learners as a lab sheet.

## Before the session

- Give each learner their own machine or VM. One lab is active per Docker context, and all containers share one
  kernel, so devices from different labs are visible to each other.
- Have everyone follow the [install steps](../../README.md#install) and pass M1 before the day. The first start pulls
  the node image from `ghcr.io`, so do it on a good network.
- Run each lab you plan to teach yourself: `mira lab start storage/<alias>`, `mira lab solution --apply --yes`,
  `mira lab check`. `mira lab verify storage/<alias>` replays a lab from start to passing.
- Keep [troubleshooting](troubleshooting.md) at hand.

## The instructor kit

`teacher/` in the repository:

| File | Holds |
|---|---|
| `instructions.md` | The course guide for the AI tutor: the arc, what it may read, coaching stance |
| `slides.md` | Slide text with speaker notes |
| `rubric.md` | Grading criteria per lab, scored 0 to 3 |
| `answers/mN.md` | Expected results, root cause, commands, common wrong answers, coaching questions |

Each lab also has `solution.md` and `teacher.md` in `labs/<lab id>/`.

**These files are installed with the course.** `mira course add storage` puts `teacher/` and the labs on the
learner's machine, so a determined learner can read the answers. Grade explanations in conversation, not only results.

## The order

| Lab | What to land | Mechanism, for you |
|---|---|---|
| M1 | Device, filesystem, mount | Nothing is broken |
| M2 | A name is not a file | Dangling symlinks and a broken hard link |
| M3 | Blocks and inodes run out separately | One volume of each |
| M4 | Unlinked files live until the last close | A rotation that never signals the service |
| M5 | Latency is not throughput or `%util` | A dm `delay` target under the database volume |
| M6 | "Saved" must mean on the device | No sync before the acknowledgement; dm-flakey drops writes at the "power cut" |
| M7 | Degraded has no redundancy left | One mirror member, chosen at random, fails through a dm `error` target |
| M8 | Triage an incident with several causes | Faults of the M3, M4 and M5 kinds together <!-- confirm m8 --> |

Speed checks depend on the machine: keep it idle while M5 and M8 are graded.

## Grading

1. Ask learners to save their results files in `/root/results` as each task sheet says.
2. Have them run `mira lab check`, then collect the files **before** `mira lab stop` or `reset`:

   ```sh
   docker --context <context> cp clab-mira-storage-<lab id>-node:/root/results ./<lab id>-results
   ```

3. `mira course export` gives a summary of checks passed, by the learner or assisted, and hints used.
4. Grade with `teacher/rubric.md`. A lab's grade is its lowest criterion. A task solved with
   `mira lab solution --apply`, `apply` or `demo_fix` scores 0 for its fix.

A results file alone never passes a check: every check also looks at live state. Learners are root in their node, so
treat the checks as practice feedback, not as proof for a high-stakes exam.

## After the session

`mira lab stop` on each machine, then `mira vm down` on macOS. An M7 array can outlive its lab: see
[devices left behind](troubleshooting.md#devices-left-behind-after-a-crash).
