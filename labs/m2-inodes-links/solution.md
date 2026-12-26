# M2 solution

Run these on the node (`docker exec -it clab-mira-storage-m2-inodes-links-node bash`;
on macOS add `--context colima-mira-lab` after `docker`). The release numbers and one of the broken links change per start.

## Task 1: Find the broken links

```sh
find /srv/app -xtype l
find /srv/app -xtype l | sort > /root/results/m2-broken.txt
```

Three links dangle: `current`, `logs` and one of `db.conf`, `secrets.conf` or `mail.conf` in the newest release's
`conf/`. `previous` and the other two `conf/` links are fine.

## Task 2: Repair the links

```sh
cd /srv/app
v=$(ls releases | sort -V | tail -n1)                 # the newest release
ls -l current logs releases releases/$v/conf
ln -sfn releases/$v current                           # current names a release that does not exist
ln -sfn ../../../shared/NAME.conf releases/$v/conf/NAME.conf    # NAME: the conf link that find listed
mkdir -p /var/log/m2-app                              # the logs link is right, its directory is missing
cat /run/m2/status                                    # ok=1
```

`-n` makes `ln` replace the link `current` itself instead of writing inside the directory it leads to.

## Task 3: Make the ledger one file again

```sh
cd /srv/app
v=$(ls releases | sort -V | tail -n1)
ls -li shared/ledger releases/$v/data/ledger          # two inode numbers, link count 1 each
wc -l shared/ledger releases/$v/data/ledger           # the release's file is longer
ln -f releases/$v/data/ledger shared/ledger
ls -li shared/ledger releases/$v/data/ledger          # one number, link count 2
tail -n 1 shared/ledger; sleep 2; tail -n 1 shared/ledger
```

## Apply it all

```sh
mira lab solution --apply
```
