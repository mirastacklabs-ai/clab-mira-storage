# M7 solution

Run these on the node (`docker exec -it clab-mira-storage-m7-raid-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Find the failed disk

```sh
id=$(mira-storage id)
ls -l /dev/md/                              # the link with this node's id points to the array
md=$(readlink -f /dev/md/$id-r1)
cat /proc/mdstat                            # [2/1] [U_], the member marked (F)
mdadm --detail "$md"                        # State: degraded, one faulty member
# which disk fails is picked at each start: take the member that mdadm reports as faulty
bad=$(mdadm --detail "$md" | awk '/faulty/ {print $NF}')
printf 'array=%s\nfailed=%s\nstate=degraded\n' "$md" "$bad" > /root/results/m7-raid.txt
```

## Task 2: Replace the disk and rebuild

```sh
mdadm "$md" --remove "$bad"
new=$(mira-storage disk new leg2 128)
mdadm "$md" --add "$new"
cat /proc/mdstat                            # repeat until [2/2] [UU] and no recovery line
```

## Task 3: Make the next rebuild fast

```sh
mdadm --grow "$md" --bitmap=internal
cat /sys/block/${md##*/}/md/bitmap/location
```

## Apply it all

```sh
mira lab solution --apply
```
