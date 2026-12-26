# M4 solution

Run these on the node (`docker exec -it clab-mira-storage-m4-deleted-open-file-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Find where the space went

```sh
df -h /var/log/app
du -sh /var/log/app
lsof +L1
p=$(cat /var/log/app/m4-svc.pid)
ls -l /proc/$p/fd    # one link ends in "app.log.1 (deleted)"; its number differs from start to start
```

The path reads `app.log.1` because the file was renamed before `gzip` removed that name. Take the descriptor number
from `ls` (or the `FD` column of `lsof`, without the trailing letter) and the size from `SIZE/OFF`.

```sh
fd=$(ls -l /proc/$p/fd | awk '/app.log.1 \(deleted\)/ {print $9}')
printf 'pid=%s\nfd=%s\nsize_mib=%s\n' "$p" "$fd" $(($(stat -L -c %s /proc/$p/fd/$fd) / 1048576)) \
  > /root/results/m4-space.txt
```

## Task 2: Free the space, keep the service

```sh
m4-svc --help
kill -HUP "$(cat /var/log/app/m4-svc.pid)"
df -h /var/log/app
ls -l /proc/$(cat /var/log/app/m4-svc.pid)/fd
```

## Task 3: Fix the rotation

In `/usr/local/bin/m4-rotate`, signal the service after the `mv`:

```sh
mv "$1/app.log" "$1/app.log.1" && kill -HUP "$(cat "$1/m4-svc.pid")"
gzip -f "$1/app.log.1"
```

Copy and truncate also works:

```sh
cp "$1/app.log" "$1/app.log.1" && : > "$1/app.log"
gzip -f "$1/app.log.1"
```

Then rotate the real log with the fixed script:

```sh
mv /var/log/app/app.log.1.gz /root/    # the script does not overwrite an earlier rotation
sh /usr/local/bin/m4-rotate /var/log/app
ls -l /var/log/app /proc/$(cat /var/log/app/m4-svc.pid)/fd
```

## Apply it all

```sh
mira lab solution --apply
```
