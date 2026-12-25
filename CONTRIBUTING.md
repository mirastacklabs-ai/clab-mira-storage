# Contributing

The plan and the lab briefs are in `docs/plans/`. The lab contract in the plan binds every lab;
`labs/m1-block-devices` is the reference to copy.

## Rules

- Tools run in containers; install nothing on the host. `make dev-mira` downloads `mira` into the gitignored `.dev/`.
- Labs run only on the docker context `colima-mira-storage`; lint and image builds use `colima`. Every `mira` call
  must have `MIRA_DOCKER_CONTEXT=colima-mira-storage` exported or `--context colima-mira-storage` passed: without it,
  mira can pick another course's VM.
- At most two labs of this course run on the VM at once. Slots are files in `<main checkout>/.dev/`, renamed and
  never deleted. Before `lab start` or `lab verify`, take one with
  `mv .dev/vm-slot-1.free .dev/vm-slot-1.taken-<name>` (or `vm-slot-2`; `mv` fails when it is taken). Release it after
  `lab stop` and a clean leak check with `mv .dev/vm-slot-1.taken-<name> .dev/vm-slot-1.free`.
- Create loop, dm and md devices only through the helper (`ms_*` in `images/node/mira-storage.sh`).
- Stage files by name and sign off commits (`git commit -s`).
- Shared files (`images/`, `scripts/`, `Makefile`, `course.yaml`, `.github/`, root docs) change through the course
  controller.
- `make lint` must be clean. `make help` lists the targets.

## Dev loop

```sh
# controller, once per image change:
make image image-smoke

# author, in their own worktree:
git -C <main checkout> worktree add <main checkout>-wt/<lab-id> -b lab/<lab-id> g0-g4
cd <main checkout>-wt/<lab-id>
make dev-mira
export MIRA_LAB_HOME="$PWD/.dev/home" MIRA_DOCKER_CONTEXT=colima-mira-storage
.dev/mira course add ./                        # again after every edit, with the lab stopped
.dev/mira lab start storage/<alias>
.dev/mira lab check                            # must fail
.dev/mira lab solution --apply --yes
.dev/mira lab check                            # must pass
.dev/mira lab stop
make leak-check
.dev/mira lab verify storage/<alias> --verbose > .dev/verify.log 2>&1
make leak-check
```

Never pass `--name` to `mira lab start`: the default name keeps containers unique per lab.

## Devices and leaks

Loop, dm and md devices live in the VM's kernel, not in the lab node, and `mira` removes nodes by force. The helper
therefore keeps each loop and dm device open with an `ms-hold` process and marks it for removal when it is closed, so
it goes away with the node. An md array cannot do that, and neither can a loop attached by hand: the next node to start
removes those of dead nodes ([findings](docs/findings/t0-devices.md)).

- `make leak-check` lists devices whose node is gone and fails if there are any. `STRICT=1` also fails on devices of
  running nodes (use it when no lab should be running).
- `make leak-sweep` removes the devices of dead nodes, then checks again.

## Things that bite

- `expect.regex` sees the raw stdout. A trailing newline defeats `$`, so print values with `printf 'key=%s'`.
- Files are installed without the exec bit: run scripts as `sh /opt/lab/x.sh`.
- A privileged node sees every block device of the VM in `lsblk` and `blkid`. Filesystem labels can repeat across
  labs; UUIDs and this node's `mira-storage id` prefix do not.
- Every topology sets `topology.defaults.kind: linux` and every `lab.yaml` sets `telemetry: false`.

## Parallel work

One worktree per branch under `<main checkout>-wt/`, merged into the integration branch, then removed. Edit only your
lab's directory; shared files go through the controller. Do not start two labs at the same moment: containerlab can
fail with `network clab not found`. The gate and CI run labs one at a time.

Check the VM for leftovers before releasing a slot: your lab stopped, none of your containers in
`docker --context colima-mira-storage ps -a`, `make leak-check` clean and no background jobs of yours.

## Devices

- Lab scripts create devices only through `/usr/local/lib/mira-storage.sh` (`ms_disk`, `ms_dm`, `ms_retable`,
  `ms_md`, `ms_rm`). `make contract-check` rejects `losetup -f`, `dmsetup create` and `mdadm --create` in lab files.
- Back devices only with files inside the node. Never touch real devices.
- No global `sync`, no `drop_caches`, no `/proc/sys` writes: they act on the whole VM. Use `sync -f <path>`.
- Build md arrays on dm devices, never on bare loops, or the sweep cannot tell that their node is gone.

## The node image

Only the controller changes `images/node/` and builds it (`make image image-smoke`). Ask for a package or helper
function with the exact diff. Every topology pins the image by the course version, which `make version-check` enforces.

## Timing thresholds

A threshold is at least 1.5 times the worst fixed value and at most 0.5 times the best broken value (reversed when
higher is better), over at least 5 broken and 5 fixed runs on each architecture. Record the measured ranges in the
lab's `teacher.md`. Use per-interval kernel counters, never a sliding window.

Do not run timing copies side by side on one VM: they disturb each other. `.github/workflows/probe.yml` measures on
separate runners, as a matrix of arch, lab, broken or fixed, and run. Push a temporary `probe/<name>` branch (with a
draft PR), read the values, then delete both. It sets no threshold.

## Synced files

- **M8 copies.** M8 carries byte-identical copies of files from earlier labs, listed in `SYNC_M8` in the `Makefile`.
  After changing a source file, run `make sync-m8`; `make lint` fails on drift (`sync-m8-check`).
- **Tutor session rules.** `teacher/session-rules.md` is the source of the rules at the top of every lab's
  `teacher.md`. Edit only that file, then run `make sync-rules`; `make lint` fails on drift (`sync-rules-check`).
  The file and both targets arrive with the instructor kit branch.

## Release

1. `course.yaml` `version` and every topology's image tag agree (`make version-check`).
2. `make lint`, and `make verify` with no other lab running (it ends with `leak-check STRICT=1`).
3. Open the PR; CI must be green on both architectures. The owner merges.
4. With the owner's confirmation, tag on `main`: `git tag -s v<version> -m "storage v<version>"` and push the tag.
5. The release workflow runs CI, pushes the multi-arch image, then publishes `course.tar.gz` and its checksum. After
   the first release, make the GHCR package `mira-storage-node` public by hand.
6. Check from a clean `MIRA_LAB_HOME`: `mira course add storage`, then `mira lab verify storage/m1`.
