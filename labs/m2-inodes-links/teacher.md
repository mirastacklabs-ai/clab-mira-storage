<!-- session-rules:begin -->
<!-- markdownlint-disable-next-line MD041 -->
## Session rules for this course

Follow these in every turn of this lab. They are for you, not for reading out.

1. **Socratic:** ask what they saw and what it means. Never give the answer or a value they must find, and never run or write the fix for them.
2. **Ladder:** `show`, then a question, then `next_hint` one at a time, then only the next single step; stop one step before the answer. A first "just tell me" gets the next rung only.
3. **`show` sees** only `iostat`, `pidstat`, `vmstat`, `ps`, `pstree`, `top -b -n1`, `free`, `uptime`, some `/proc` files and `/root/results`.
4. **For `df`, `lsblk`, `lsof`, `dmsetup`, `mdadm`, `/proc/mdstat`:** ask them to run `mira-storage snapshot`, then `cat /root/results/snapshot.txt`; ask again after any change. For `du` or `ls`, ask for the output. Never claim you ran these.
5. **No real disks:** lab disks are files in the node. Only this node's `mst…` devices (`mira-storage id`), never `/dev/vda`, a global `sync`, `drop_caches` or sysctls. Before `mkfs`, `dmsetup` or `mdadm` changes, have them name the device.
6. **Before `stop_lab`:** `/root/results` is lost, so `ls` it and offer `docker cp clab-mira-storage-<lab-id>-node:/root/results ./<lab-id>-results` (macOS: `docker --context colima-mira-lab cp ...`). Stopping removes its loop and dm devices; an md array (M7) stays until the next storage lab start.
7. **Say before you call** `demo_fix`, `apply`, `reset_lab` or `redo_task` what it changes.
<!-- session-rules:end -->

# M2 teacher notes

## Learning goals

- Say that a name is a directory entry pointing at an inode, and read inode number and link count.
- Tell a hard link from a symbolic link, and say which can dangle or cross filesystems.
- Resolve a relative symlink from the link's own directory.
- Explain why a copy or `sed -i` breaks a hard link, and repair it in the right direction.

## Concepts by task

- t1: symlinks as stored paths, dangling links, `find -xtype l`, `readlink`.
- t2: relative and absolute targets, resolution at use time, `ln -sfn`.
- t3: inodes, hard links, link count, a `cp` never shares the source's inode, `ln -f` direction.

## Checks

### t1-broken

The saved paths, as a set, must be the three dangling links of this start, each still a symlink on the lab disk. A link
made at start (by its own birth time) must still hold its recorded target; `current`, `logs` and a relative `conf/`
target count as broken. Target files are not looked at, so editing a file under `shared/` changes nothing. The release
number and which `conf/` link is broken are random per start. The records of the start (under `/run`) must have their
change time (ctime) within 10 s of the filesystem's birth, so rewriting them, or mounting over them, fails the check.
There are only 3 possible answers (which `conf/` link), so a learner passes in at most 3 guesses: ask them to show how
they found the links.
Measured on arm64: `broken_ok=0` before, `broken_ok=1` after.
Ask: "What does a symlink hold, and when is it followed?"

### t2-links

No link under `/srv/app` may dangle; `current`, `logs` and the three `conf/` links are still symlinks; `current` leads
to the newest release and each `conf/` link to the same name under `shared/`, on the lab disk. A copy in place of a
target, a tmpfs or a deleted link fails. Measured on arm64: `links_ok=0` before, `links_ok=1` after.
Ask: "From which directory is `../shared/NAME.conf` read?"

### t2-app

Over 2.2 seconds the running, unchanged `m2-app` reports `ok=1` and its beat, ledger and log all grow. Measured on arm64: `app_ok=0` before, `app_ok=1` after.
Ask: "What does the app say it cannot use?"

### t3-ledger

Both names are the same inode with link count 2 or more, it is the file that had the newer lines (its recorded inode,
born within 3 seconds of the filesystem itself), it has at least 60 lines, the app's `current/data/ledger` is that
inode, and new lines appear under `shared/ledger`. It passes only when t2 is done. Measured on arm64: `ledger_ok=0` before, `ledger_ok=1` after.
Ask: "If two names are one file, where does a line written through one of them show up?"

## Sim pitfalls

- `readlink` prints the stored path; `realpath` follows it. A dangling link has the first but fails `realpath -e`.
- `find -L` follows links, so `-type l` then means something else; `-xtype l` without `-L` finds dangling ones.
- `ln -sf target current` without `-n` creates a link inside the directory `current` leads to.
- The app's line number restarts from whatever ledger it reads, so after a wrong-direction `ln -f` the numbers look
  plausible while lines are gone. That loses the newer inode: `mira lab reset`.
- Fixing `current` or `logs` before saving the list leaves them out of `find`'s output, and t1 fails; the reason goes to
  stderr. A learner who saves the list after all repairs gets an empty one. The three paths can still be written by hand.
- Before the repair both ledger names have link count 1, so `ln -f` removes the only name of the file it replaces. In
  the wrong direction both names then show count 2 and the newer lines are lost: `mira lab reset`.

## If stuck

- "Which path does the app complain about, and which part of it is a link?"
- "Read the stored path aloud, starting in the link's directory. Where do you end up?"
- "How can you tell whether two names are one file?"

## Tutor commands

`show` runs `ls` only on `/root/results`, not on `/srv/app`, and cannot run `find` or `stat`; `mira-storage snapshot`
does not list symlinks. Ask the
learner to paste `ls -l` or `ls -li` output.

- `ps -eo pid,comm`
- `cat /proc/<pid>/status` (the pid of `m2-app` from `ps`)
- `ls -la /root/results`
- `cat /root/results/m2-broken.txt`
