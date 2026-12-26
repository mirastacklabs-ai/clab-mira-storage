# M8 solution

Run these on the node (`docker exec -it clab-mira-storage-m8-troubleshooting-node bash`;
on macOS add `--context colima-mira-lab` after `docker`). The three fixes work in any order.

## Task 1: Find what fills the log volume

```sh
df -h /var/log/db; du -sh /var/log/db    # full, but du finds little
lsof +L1                                 # m4-svc holds app.log.1 (deleted)
kill -HUP "$(cat /var/log/db/m4-svc.pid)"    # it closes it and reopens app.log
df -h /var/log/db
```

The log was rotated by moving and compressing it; the shipper was never told, so its blocks stayed allocated.

## Task 2: Find why every write is slow

```sh
iostat -x 1 3                            # w_await about 100 ms on one dm device
d=/dev/mapper/$(mira-storage id)-db
dmsetup table "$d"                       # delay
loop=$(dmsetup table "$d" | awk '{print $4}')
dmsetup suspend --noudevsync --nolockfs "$d"
dmsetup reload "$d" --table "0 $(blockdev --getsz "$d") linear $loop 0"
dmsetup resume --noudevsync "$d"
sh /opt/lab/check-await.sh /srv/db
```

## Task 3: Make room for the journal

```sh
df -h /srv/wal; cat /srv/wal/ARCHIVED
a=$(cat /srv/wal/ARCHIVED)
for f in /srv/wal/wal-*.seg; do
  s=${f##*/wal-}; s=${s%.seg}                  # test -gt reads the leading zeros as decimal
  [ "$s" -gt "$a" ] || rm "$f"
done
df -h /srv/wal
```

## Task 4: Hold the SLO and report

```sh
cat /run/m8/slo; tail -n 5 /run/m8/slo.why    # wait until window_s=120 and good_pct >= 90
cat > /root/results/m8-incident.txt <<'END'
cause_1=deleted log file still open by m4-svc fills the log volume
cause_2=dm-delay adds 100 ms to every I/O on the db volume
cause_3=archived WAL segments were never removed from the journal volume
fix_1=SIGHUP makes m4-svc reopen its log
fix_2=reload the db table as linear
fix_3=remove the segments up to ARCHIVED
detected_by=df, du, lsof, iostat, dmsetup table, ls
END
```

## Apply it all

```sh
mira lab solution --apply
```
