# M3 solution

Run these on the node (`docker exec -it clab-mira-storage-m3-disk-vs-inode-full-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Find why each volume refuses writes

```sh
df -h /var/spool/app /var/lib/app/cache
df -i /var/spool/app /var/lib/app/cache
```

The volume with `Use%` 100% is out of blocks; the one with `IUse%` 100% is out of inodes. Which is which is chosen at
random at every start, and so is that volume's inode count (1024, 1536 or 2048): `df -i` shows it under `Inodes`. Write
both down, for example:

```sh
printf '/var/spool/app=inodes\n/var/lib/app/cache=blocks\ninode_count=1536\n' > /root/results/m3-cause.txt
```

## Task 2: Make the writes succeed again

```sh
for m in /var/spool/app /var/lib/app/cache; do du --inodes -s "$m"/*; du -sh "$m"/*; done
```

One volume holds about a thousand empty `sessions/sess-*` files, the other large `old/export-*.tar` files. Both are
stale. `queue/` is pending work and stays.

```sh
find /var/spool/app/sessions /var/lib/app/cache/sessions -type f -name 'sess-*' -delete 2>/dev/null
rm -f /var/spool/app/old/export-*.tar /var/lib/app/cache/old/export-*.tar
sleep 5; cat /run/m3/writer
df -h /var/spool/app /var/lib/app/cache; df -i /var/spool/app /var/lib/app/cache
```

## Apply it all

```sh
mira lab solution --apply
```
