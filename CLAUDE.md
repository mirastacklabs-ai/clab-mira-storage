# clab-mira-storage

The Linux Storage course (labs m1–m8) for mira-lab-core. Plan: `docs/plans/2026-12-26-storage-g0-g4.md`.
Lab briefs: `docs/plans/labs/mN.md`. G0 finding: `docs/findings/g0-kernel-modules.md`. Instructor kit: `teacher/`.

## Execution standard: parallel by default (owner's rule)

- Go all in with async, parallel execution through subagents. Never run independent work one item at a time.
- Dispatch every independent task in the same turn: authors, reviewers, the answer-key sync and CI. Start a review
  the moment a branch is pushed, while CI runs.
- Timing-sensitive lab runs (m5, m8: I/O latency, SLOs) can't share one VM in parallel, because the copies
  would disturb each other. Run their measurements as ONE parallel GitHub Actions matrix on separate runners
  (a temporary probe branch with a draft PR, deleted afterwards), not as back-to-back runs on the local VM.
- When investigating a flake, run enough copies at once to catch it in a single round, and make the failure path print
  its diagnosis to stdout before the first round. Core keeps only a step's stdout in its error.
- The orchestrator only waits on work that is actually running.

## Course rules

- Core floor: `core: ">=0.3.0"`, because `course.yaml` needs `vm.modules` (dm_delay, dm_flakey, raid1 are loadable
  modules, not built in). Labs set `telemetry: false` and `topology.defaults.kind: linux`, and run scripts as
  `sh /opt/lab/x.sh` (installed files lose their exec bits).
- Node image: `ghcr.io/mirastacklabs-ai/mira-storage-node:<version>` (debian:trixie-slim, tini), pinned in every
  topology. Fault apps compile at lab start, never at image build.
- Loop, dm and md devices live in the shared VM kernel, not in the node. Back them only with files inside the node;
  never touch real devices. Name every device with the node's instance prefix, and tear all of them down on lab stop.
  The leak check (`make leak-check`) must show none after every run.
- I/O latency checks use per-interval kernel counters (`/sys/block/<dev>/stat`, `io.stat`, PSI), never a sliding
  window that one VM stall can inflate.
- `expect.regex` sees raw stdout, so print values with `printf 'key=%s'` and no newline.
- Every check needs live process or state evidence. A hand-written answer file alone must fail.
- Thresholds follow plan §5: threshold ≥ 1.5 × worst fixed value and ≤ 0.5 × best broken value, measured over at least
  5 broken and 5 fixed runs on both architectures.
- Every solution step prints its failure diagnosis to stdout. The last hint stops one step before the answer.
  Source comments stay neutral (SPDX only).

## Commands (containers only; install nothing on the host)

- `make lint` runs all checks; `make dev-mira` downloads core v0.3.0 into `.dev/mira` (checksum verified).
- After every lab edit: `.dev/mira course add ./`, or verify tests the old installed copy.
- `MIRA_LAB_HOME` must be under `$HOME` (Colima mounts only `$HOME`): `export MIRA_LAB_HOME="$PWD/.dev/home"`.
- Verify: `.dev/mira lab verify storage/<alias> --context colima-mira-storage --verbose`; `--all --course storage` for the gate.
- `lab verify` names its containers `mira-verify-*` (`lab start` uses `clab-mira-storage-<lab>-node`) and hides
  solution stdout when the lab passes. CI steps run under `bash -e`: background samplers need `set +e`.
- On the Mac, zsh doesn't word-split `$VAR` and `$P:r` is a modifier: use `while read` loops and `${P}:`.

## Lab VM (colima-mira-storage)

- Storage has its own VM (owner's ruling, 2026-12-26): Colima profile `mira-storage` (arm64, 4 CPU, 6 GiB), docker
  context `colima-mira-storage`, `dm_delay dm_flakey raid1` in `/etc/modules-load.d/mira-storage.conf`. Never use
  `colima-mira` (other courses share it) and never run `docker context use`: `colima start` switches the default
  context, so switch it back to `colima` at once.
- Only the controller starts or stops `mira-storage`; agents never touch a Colima profile. Stop it when no work runs.
- At most 2 labs run there at once. Slots are renamed, never deleted: before `lab start`/`verify`, run
  `mv .dev/vm-slot-1.free .dev/vm-slot-1.taken-<name>` (or `-2`) in the main checkout (`mv` fails = taken), and rename
  it back after `lab stop` and a clean leak check.

## Workflow

- Opus plans and reviews (qa-reviewer, read-only, P0–P3); Sonnet implements. One git worktree per lab branch under
  `../clab-mira-storage-wt/<lab>`, merged into `g0-g4`; the PR goes to main. Squash-merge and tag only after CI is green.
- Never touch clab-mira-rdma, clab-mira-compute, the other course repos, `~/.mira`, `~/.mira-lab`, or other sessions'
  containers. mira-lab-core is read-only: file core bugs as issues there, never PRs or tags.
- Stage files by name. Secrets go only in a gitignored `.env.local`.
