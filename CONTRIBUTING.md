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
