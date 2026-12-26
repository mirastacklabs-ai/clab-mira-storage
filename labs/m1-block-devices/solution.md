# M1 solution

Run these on the node (`docker exec -it clab-mira-storage-m1-block-devices-node bash`;
on macOS add `--context colima-mira-lab` after `docker`).

## Task 1: Find the new disk

```sh
mira-storage id
lsblk -o NAME,MAJ:MIN,SIZE,TYPE,FSTYPE
d=/dev/mapper/$(mira-storage id)-data
blkid "$d"    # prints nothing: no filesystem
printf 'device=%s\nmajmin=%s\nfstype=none\n' "$d" "$(lsblk -dno MAJ:MIN "$d" | tr -d ' ')" > /root/results/m1-disk.txt
```

The other new device, `…-spare`, is 128 MiB. The 256 MiB loop device under `…-data` is the file it is made of.

## Task 2: Format and mount the disk

```sh
mkfs.ext4 -L appdata "$d"
mount "$d" /srv/data
touch /srv/data/ready
findmnt /srv/data
```

## Task 3: Make the mount survive a remount

```sh
echo "UUID=$(blkid -s UUID -o value "$d") /srv/data ext4 defaults 0 2" >> /etc/fstab
umount /srv/data && mount /srv/data && ls /srv/data
```

## Apply it all

```sh
mira lab solution --apply
```
