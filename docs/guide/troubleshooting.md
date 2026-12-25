# Troubleshooting

Start with `mira vm status` (macOS) or `mira doctor` (Linux), and `mira lab status`.

On macOS, plain `docker` needs the context that `mira` uses, usually `colima-mira-lab`. Commands below write it as
`<context>`; on Linux leave out `--context`. A lab's node is `clab-mira-storage-<lab id>-node`.

## A kernel module is missing

A lab fails to start, or `dmsetup` reports an unknown target, or `mdadm` cannot create a mirror. Check in the node:

```sh
grep -E '^(dm_delay|dm_flakey|raid1) ' /proc/modules
```

A module built into the kernel does not appear there; on the course's VM all three are loadable.

- **macOS:** run `mira vm up`. It loads the modules of every installed course, so the course must be added first.
- **Linux:** `sudo modprobe -a loop dm_delay dm_flakey raid1`. To keep them across reboots, list them in a file under
  `/etc/modules-load.d/`.
- **Developers** of this course, on a VM not made by `mira vm up` (the modules are gone after a VM restart):

  ```sh
  docker --context <context> run --rm --privileged -v /lib/modules:/lib/modules:ro debian:trixie-slim \
    sh -c 'apt-get update -qq && apt-get install -y -qq kmod >/dev/null && modprobe -a dm_delay dm_flakey raid1'
  ```

## The lab runs on the wrong Docker engine

On macOS `mira` picks `colima-mira-lab` if that context exists, else `colima-mira`. If your labs belong elsewhere,
`docker exec` says there is no such container, or modules you loaded are "missing". Set the context for every `mira`
command, then start again:

```sh
export MIRA_DOCKER_CONTEXT=<context>
```

`--context <context>` does the same for one command. The tutor needs the same setting ([tutor](tutor.md)).

## `network clab not found`

Two labs were starting at the same moment and raced for containerlab's management network. Start them one at a time:
wait for the other to be up, then run `mira lab start` again.

## A lab stays "not ready"

The lab is ready only when its broken state is in place. Check the module section above, then look in the node:

```sh
docker --context <context> exec clab-mira-storage-<lab id>-node cat /var/log/mira-storage.log
docker --context <context> exec clab-mira-storage-<lab id>-node mira-storage list
```

Then `mira lab reset`, or `mira lab stop` followed by `mira lab start`.

## `could not attach a loop device`

The VM has no loop device to give, usually because devices are left over or many are attached. List them as in the
next section and sweep the dead ones. Stopping other running labs also frees them.

## Devices left behind after a crash

Loop, dm and md devices live in the VM's kernel, not in the node. `mira lab stop` removes a node by force, so no
clean-up code runs in it ([core issue #10](https://github.com/mirastacklabs-ai/mira-lab-core/issues/10)).

- The lab's loop and dm devices remove themselves when the node dies.
- **md arrays do not.** An array holds its members open, so M7's array can outlive its lab. So can a loop device that
  you attached by hand with `losetup`; make extra disks only with `mira-storage disk new`.

`mira-storage list` in a node shows that node's devices. To see every node's:

```sh
docker --context <context> exec clab-mira-storage-<lab id>-node \
  sh -c '. /usr/local/lib/mira-storage.sh; ms_list --all'
```

Every new storage lab node sweeps the devices of dead nodes when it starts, so starting any lab is usually enough.
Without starting one, use a throwaway node:

```sh
docker --context <context> run --rm --privileged ghcr.io/mirastacklabs-ai/mira-storage-node:0.1.0 \
  sh -c '. /usr/local/lib/mira-storage.sh; ms_sweep'
```

It prints `sweep dead=<ids or none> left=<n>` and leaves running nodes alone. Restarting the VM (`mira vm down`, then
`mira vm up`) clears everything.

If `mira-storage teardown` prints `teardown could not unmount <target>` or `teardown could not stop /dev/mdN`,
something still uses the filesystem or the array. Stop that process and run it again.

## Commands on a volume hang

A dm device that was suspended and never resumed blocks everything that touches it, including `df` and `ls`.

```sh
dmsetup info                 # look for "State: SUSPENDED" on a device with your node's prefix
dmsetup resume <name>
```

Resume it before `mira lab stop` or `mira lab reset`.

## `iostat` looks noisy

The disks are files on a VM, so single samples jump. Take several (`iostat -x 1 5`), ignore the first report (it is
the average since boot) and compare devices in the same run. Stop other heavy work, including a second lab, before
judging a latency check. `iostat` also lists other machines' devices; read only yours.

## `reset` or `stop`?

| Command | What happens |
|---|---|
| `mira lab reset` | The lab is destroyed and deployed again, broken as at the start |
| `mira lab stop` | The lab is destroyed |

Both lose your changes and `/root/results`. To keep the results, copy them first:

```sh
docker --context <context> cp clab-mira-storage-<lab id>-node:/root/results ./<lab id>-results
```

Your progress (checks passed, hints used) is kept on your machine across both.
