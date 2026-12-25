# T0 finding: what happens to a lab's devices when its node goes

Loop, dm and md devices live in the VM's kernel, not in the node. Measured on the course VM (arm64, kernel 6.8); the
loop and dm behaviour also on 7.3.6. amd64 is checked only by CI.

## Destroy force-kills the node

`mira lab stop`, `reset` and `verify` remove nodes without stopping them first (core issue
mirastacklabs-ai/mira-lab-core#10). Docker events show `kill signal=9`, then `die` and `destroy`: PID 1 never gets
SIGTERM, so the init's teardown trap does not run. A plain `docker stop` does run it (`teardown id=... left=0`).

## Loop and dm devices clean themselves (D10)

The helper keeps each one open with an `ms-hold` process and requests removal right away (autoclear for loops,
deferred remove for dm). When the node is SIGKILLed the holder dies and the kernel removes the device. `lab stop` with
a filesystem mounted leaves `leak-check live=0 orphaned=0`, and a table reload still works on such a device.

## What does not clean itself, and the sweep (D11)

Each node's init runs `ms_sweep`. It removes the devices of other nodes only when it can tell they are gone:

- **md array.** It holds its legs open, so they survive the node. The node is gone when none of its dm devices has an
  opener besides what is stacked on it. Build arrays on dm devices (`ms_disk`), not on bare loops.
- **Loop attached by hand** under `/var/lib/mira-storage/<id>/`. It has no holder and no autoclear. A node without an
  array counts as gone when every loop it has was attached by hand, none carries a mounted ext4 filesystem, and no dm
  device of it is held. It is looked at twice, 2 s apart, because `ms_loop` sets autoclear just after attaching.
- Anything whose state cannot be read counts as alive.

Limit: a live node that has no helper device left and only an unmounted hand-attached loop looks the same as a dead
one, and another node's init detaches that loop. Every lab makes a dm disk at start, so this needs the learner to have
removed them all.

Proof (hand loops planted, then the node killed): a new node's init removed the dead node's loop and left a live
node's disks, array and hand loop, and a second live node's mounted hand loop, in place. `make leak-sweep` removed a
dead node's hand loop too; it needs no such guess, because it asks Docker which nodes run.

## Teardown in a live node

If a mounted filesystem is in use, `mira-storage teardown` prints `teardown could not unmount <target>: ...`; if an
array is, `teardown could not stop /dev/mdN: ...`. It then fails and leaves the node's devices as they are. It never
unmounts lazily and kills no process of the learner's.

## Loop devices 8 and up

A node's `/dev` has no file for a loop the VM adds after the node started, and `losetup -f` then prints
`/dev/loopN (lost)`. The helper drops the suffix and makes the file. `make image-smoke` covers this.

## Leak check

- `make leak-check` lists devices whose node is not running, and fails if there are any. `STRICT=1` also fails on
  devices of running nodes.
- `make leak-sweep` removes the devices of dead nodes, then checks again.
- CI runs `make leak-check STRICT=1` after verify, without a sweep first, with the runner's md units and udev md
  assembly switched off.
