# Learn with your own AI tutor

`mira mcp` is a tutor server built into `mira`. Your AI assistant connects to it over stdio and gets your lab's state,
checks, hints, teaching notes and a fixed set of read-only views. The course ships no AI, and `mira mcp` needs no API
key: your assistant brings the model.

## Set up

Two settings decide whether the tutor sees the same labs as your shell:

- **Docker context.** On macOS `mira` picks `colima-mira-lab` if it exists, else `colima-mira`. If your labs run on
  another one, set `MIRA_DOCKER_CONTEXT` for the server too.
- **`MIRA_LAB_HOME`.** Courses and progress live in `~/.mira-lab`. If you use another directory, set it for the server
  too (absolute, and under `$HOME` on macOS).

`--course storage` makes the server serve this course when no lab is active.

### Claude Code

```sh
claude mcp add mira -- mira mcp
```

To set the variables for the server, put them after the server name with `-e`:

```sh
claude mcp add mira -e MIRA_DOCKER_CONTEXT=colima-mira-lab -e MIRA_LAB_HOME="$HOME/labs" \
  -- mira mcp --course storage
```

Then start `claude` in the same directory and ask it to start the storage course.

Claude Code truncates an MCP server's instructions at about 4 KB. The course therefore carries its session rules at the
top of each lab's `teacher.md`, which the tutor reads for that lab. opencode is not affected.

### opencode

Put this in `opencode.json` in an empty directory and run `opencode` there:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "mira": {
      "type": "local",
      "command": ["mira", "mcp", "--course", "storage"],
      "enabled": true
    }
  }
}
```

If you need either setting, export it in the same shell before you start `opencode`:

```sh
export MIRA_DOCKER_CONTEXT=colima-mira-lab MIRA_LAB_HOME="$HOME/labs"
opencode
```

opencode by default runs MCP tools without asking, including those that change your lab. This setup has not yet been
tested with this course.

## What the tutor can read

It can show your position, run your checks, reveal hints, start, reset and stop labs, and demonstrate a step when you
ask. Its `show` tool runs only what this course allows:

| Allowed | Examples |
|---|---|
| `iostat`, `pidstat`, `vmstat` | `iostat -x 1 3`, `pidstat -d 1 3`, `vmstat 1 3` |
| `ps`, `pstree`, `top` (batch) | `top -b -n1` |
| `free`, `uptime` | `free -m` |
| `ls` | only under `/root/results` |
| `cat` of `/proc` and cgroup files | `/proc/pressure/io`, `/proc/<pid>/io`, `/root/results/<file>` |

No pipes or shell syntax.

## What it cannot read, and the snapshot

The tutor cannot run `df`, `du`, `lsblk`, `lsof`, `findmnt`, `blkid`, `stat`, `find`, `dmsetup` or `mdadm`, and it
cannot read `/proc/mdstat`. `mira` has no storage commands in its read-only list yet
([core issue #11](https://github.com/mirastacklabs-ai/mira-lab-core/issues/11)).

So when it needs them, run this **in the node**:

```sh
mira-storage snapshot
```

It writes `/root/results/snapshot.txt` with `df -h`, `df -i`, `lsblk`, `findmnt`, your devices, `dmsetup status` and
`table`, `/proc/mdstat`, `mdadm --detail`, `losetup -l` and `lsof +L1`. The tutor reads that file. It is a copy of one
moment: take a new one after each change. It holds no directory listings or link targets; paste those yourself. No
check reads the file.

## Approvals and marks

`show` only reads. `apply` and `demo_fix` run commands as root in the privileged lab node; approve each one. A task
solved that way is recorded as assisted, not as your own work.

The tutor can be wrong. The checks are the ground truth.

## The panel next to it

`mira lab panel` shows the same tasks, checks and hints in your browser at `http://127.0.0.1:13100`, and the hint
counter is shared with the tutor and the CLI:

- the course page lists the eight labs with their summaries;
- the lab page shows each task's text, each check with its result and the reason it failed, and a Hint button;
- the topology pane says that telemetry is off: this course has no dashboards in v0.1.0.

## Privacy

`mira mcp` talks only to your assistant. The assistant's provider sees the conversation and whatever the tools
return, including command output from your lab and anything you paste.
