# M6 solution

Run these on the node (`docker exec -it clab-mira-storage-m6-fsync-durability-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Show that saved entries get lost

```sh
m6-crash
# run=1 acked=200 survived=0 lost=200 bin=...
printf 'acked=200\nlost=200\n' > /root/results/m6-loss.txt
```

All 200 entries were acknowledged while they were only in memory.

## Task 2: Make every saved entry survive

In `/root/m6-fsync-durability-src/m6-ledger.c`, make each record durable before it is acknowledged:

```c
if (put_record(fd, run, seq) != 0)
    return 1;
if (fdatasync(fd) != 0) { perror("fdatasync"); return 1; }
ack(acks, run, seq);
```

```sh
make -f /usr/local/share/mira-storage/app.mk -C /root/m6-fsync-durability-src install
m6-crash    # lost=0
```

Also correct: `O_DSYNC` or `O_SYNC` in the `open` flags, or one sync for a batch of records followed by the acks of
that batch. Not correct: one sync after all the acks (a cut during the run still loses acknowledged entries).

## Apply it all

```sh
mira lab solution --apply
```
