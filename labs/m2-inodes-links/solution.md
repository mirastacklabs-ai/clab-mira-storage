# M2 solution

Run these on the node (`mira lab shell node`).

## Task 1: Find the broken links

```sh
find /srv/app -xtype l
find /srv/app -xtype l | sort > /root/results/m2-broken.txt
```

Three links dangle: `current`, `logs` and `releases/v1.4.2/conf/secrets.conf`. `previous` and `conf/db.conf` are fine.

## Task 2: Repair the links

```sh
cd /srv/app
ls -l current logs releases releases/v1.4.2/conf
ln -sfn releases/v1.4.2 current                      # the deploy renamed v1.4.3 to v1.4.2
ln -sfn ../../../shared/secrets.conf releases/v1.4.2/conf/secrets.conf
mkdir -p /var/log/m2-app                             # the logs link is right, its directory is missing
cat /run/m2/status                                   # ok=1
```

`-n` makes `ln` replace the link `current` itself instead of writing inside the directory it leads to.

## Task 3: Make the ledger one file again

```sh
cd /srv/app
ls -li shared/ledger releases/v1.4.2/data/ledger     # two inode numbers
wc -l shared/ledger releases/v1.4.2/data/ledger      # the release's file is longer
ln -f releases/v1.4.2/data/ledger shared/ledger
ls -li shared/ledger releases/v1.4.2/data/ledger     # one number, link count 2
tail -n 1 shared/ledger; sleep 2; tail -n 1 shared/ledger
```

## Apply it all

```sh
mira lab solution --apply
```
