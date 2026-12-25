# M2 teacher notes

## Learning goals

- Say that a name is a directory entry pointing at an inode, and read inode number and link count.
- Tell a hard link from a symbolic link, and say which can dangle or cross filesystems.
- Resolve a relative symlink from the link's own directory.
- Explain why a copy or `sed -i` breaks a hard link, and repair it in the right direction.

## Concepts by task

- t1: symlinks as stored paths, dangling links, `find -xtype l`, `readlink`.
- t2: relative and absolute targets, resolution at use time, `ln -sfn`.
- t3: inodes, hard links, link count, `cp` makes a new inode, `ln -f` direction.

## Checks

### t1-broken

The saved paths, as a set, must be the three dangling links, each still a symlink on the lab disk. `previous` and
`conf/db.conf` resolve, so listing them fails. Measured on arm64: `broken_ok=0` before, `broken_ok=1` after.
Ask: "What does a symlink hold, and when is it followed?"

### t2-links

No link under `/srv/app` may dangle; the three repaired paths are still symlinks; `current` leads to
`releases/v1.4.2` and `secrets.conf` to `shared/secrets.conf`, on the lab disk. A copy in place of a target, a tmpfs
or a deleted link fails. Measured on arm64: `links_ok=0` before, `links_ok=1` after.
Ask: "From which directory is `../shared/secrets.conf` read?"

### t2-app

Over 2.2 seconds the running, unchanged `m2-app` reports `ok=1` and its beat, ledger and log all grow. Measured on arm64: `app_ok=0` before, `app_ok=1` after.
Ask: "What does the app say it cannot use?"

### t3-ledger

Both names are the same inode with link count 2 or more, it is the file that had the newer lines (not the copy, and
not a new one), it has at least 60 lines, the app's `current/data/ledger` is that inode, and new lines appear under
`shared/ledger`. It passes only when t2 is done. Measured on arm64: `ledger_ok=0` before, `ledger_ok=1` after.
Ask: "If two names are one file, where does a line written through one of them show up?"

## Sim pitfalls

- `readlink` prints the stored path; `realpath` follows it. A dangling link has the first but fails `realpath -e`.
- `find -L` follows links, so `-type l` then means something else; `-xtype l` without `-L` finds dangling ones.
- `ln -sf target current` without `-n` creates a link inside the directory `current` leads to.
- The app's line number restarts from whatever ledger it reads, so after a wrong-direction `ln -f` the numbers look
  plausible while lines are gone. That loses the newer inode: `mira lab reset`.
- A learner who saves the t1 list after repairing gets an empty list: the three paths can still be written by hand.

## If stuck

- "Which path does the app complain about, and which part of it is a link?"
- "Read the stored path aloud, starting in the link's directory. Where do you end up?"
- "How can you tell whether two names are one file?"

## Tutor commands

`show` cannot run `ls`, `find` or `stat` on `/srv/app`, and `mira-storage snapshot` does not list symlinks: ask the
learner to paste `ls -l` or `ls -li` output.

- `ps -eo pid,comm`
- `cat /proc/<pid>/status` (the pid of `m2-app` from `ps`)
- `ls -la /root/results`
- `cat /root/results/m2-broken.txt`
