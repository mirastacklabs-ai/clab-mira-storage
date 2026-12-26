# M2: Inodes and links

Level: L1. A deploy moved some directories and a restore copied a file back. Now the app cannot read its config, and
the report that reads `/srv/app/shared/ledger` shows stale data.

```sh
mira lab start storage/m2
# macOS: add --context colima-mira-lab after docker
docker exec -it clab-mira-storage-m2-inodes-links-node bash
```

## Background

### A name is not a file

A file is an **inode**: a numbered record on one filesystem that holds the type, owner, size and where the data is.
A **directory** is a table that maps names to inode numbers. `ls -li` shows the number, and `stat -c '%i %h' FILE`
prints the number and the **link count**, the number of names that point at it.

A **hard link** (`ln A B`) is a second name for the same inode. Neither name is the original: both see the same data,
and the data is freed only when the last name is gone. Hard links cannot cross filesystems, because inode numbers only
mean something inside one. A copy made with `cp` is never the source's inode: a new name gets a new one, and an
existing name keeps its own and has its data overwritten. `sed -i` and many editors write a new file and put it in place
of the old name, which silently breaks a hard link.

### Symbolic links

A **symbolic link** (`ln -s TARGET LINK`) is a small file of its own that holds a path. The path is followed each time
the link is used, so it may point across filesystems, or at nothing: a **dangling** link. A relative target is
resolved from the directory that holds the link, not from your current directory. `readlink` prints the stored path,
`realpath` follows it to the end, and `find DIR -xtype l` lists the links that do not resolve.

### The app

`/srv/app` is this lab's own disk. It holds release directories under `releases/`, files that all releases share under
`shared/`, and `current`, which should lead to the newest release. The app `m2-app` runs from
`/srv/app/current`: every second it reads its config, adds a line to the ledger and writes a log line under
`/srv/app/logs`. Its state is in `/run/m2/status` (`ok=`, `beat=`, and `err=`, the first path it could not use).

If the app is not running, start it with `setsid -f m2-app </dev/null >>/var/log/m2-service.log 2>&1`. Do not kill
the `ms-hold` processes: they keep the lab's disk alive.

## Task 1: Find the broken links

Find the links that were broken at lab start: every symlink under `/srv/app` that does not resolve. Do this before you
repair anything. The release numbers
and the broken links differ from one lab start to the next.

Save `/root/results/m2-broken.txt`: one absolute path per line, in any order.

```text
/srv/app/<path of a broken link>
/srv/app/<path of another broken link>
```

## Task 2: Repair the links

Make every link resolve so that the app reports `ok=1`. Keep them as symlinks: fix a link's target, or create what it
should point at. Do not replace a link with a copied file or directory, and do not rename the release directories.

## Task 3: Make the ledger one file again

`/srv/app/shared/ledger` and `data/ledger` in the newest release (the highest version under `/srv/app/releases`)
were once one file. Make them one inode again, keeping the newer content. The app must be working (Task 2).

Note `ls -li` of both files before you link them: inode number, link count and size. If you lose the newer file,
start over with `mira lab reset`.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| ext4, inodes, directory entries, hard and symbolic links, path resolution | The disk is a sparse file inside the node |
| `ls`, `stat`, `readlink`, `realpath`, `find`, `ln` | The deploy and the restore are scripted; the app is a small shell loop |
