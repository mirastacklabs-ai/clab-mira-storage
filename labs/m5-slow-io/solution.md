# M5 solution

Run these on the node (`docker exec -it clab-mira-storage-m5-slow-io-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Find the slow device

```sh
iostat -x 1 5                        # one dm device has w_await of 70 ms or more; the busiest by wkB/s does not
lsblk -o NAME,MAJ:MIN,SIZE,MOUNTPOINT
dmsetup ls --tree
d=/dev/mapper/$(mira-storage id)-db
dmsetup table "${d##*/}"             # target: delay
k=$(lsblk -dno KNAME "$d")           # dm-N
printf 'device=%s\nkname=%s\nmount=/srv/db\nawait_ms=%s\n' "$d" "$k" MS > /root/results/m5-slow.txt   # MS: the w_await you saw
```

The `fio` job on `/srv/cache` moves about 2 MiB/s, far more than the database, and its requests are fast.

## Task 2: Make the database fast again

Swap the `delay` table for a `linear` one over the same loop device. The filesystem stays mounted and `m5-db` keeps
running; its requests only pause during the swap.

```sh
n=$(mira-storage id)-db
loop=$(dmsetup table "$n" | awk '{print $4}')     # major:minor underneath
size=$(blockdev --getsz "/dev/mapper/$n")
dmsetup suspend --noudevsync "$n"
dmsetup reload "$n" --table "0 $size linear $loop 0"
dmsetup resume --noudevsync "$n"
sh /opt/lab/check-await.sh /srv/db; echo
```

The table must be one `linear` line with offset 0 over that loop device; a `delay` table, even with 0 ms, does not pass
`t2-same`.

## Apply it all

```sh
mira lab solution --apply
```
