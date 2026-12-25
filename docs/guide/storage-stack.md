# The storage stack

Eight labs follow one byte from a program down to the disk. When you are lost, ask at which layer the thing you are
looking at lives.

```text
program            write(), read(), fsync()
   |
VFS                names, directories, inodes, open file descriptors      M2  M4
   |
page cache         data in memory, dirty until written back               M6
   |
filesystem (ext4)  blocks, inodes, journal, mounts                        M1  M3  M6
   |
block layer        request queues, the I/O counters                       M5
   |
md / device-mapper devices stacked on devices                             M1  M7
   |
loop device        a file that behaves like a disk                        M1
   |
backing file       a sparse file inside the lab node
```

M8 is an incident that crosses several layers.

## The layers

1. **System calls and VFS.** A program names a path. The VFS resolves it to an inode, and an open file is a file
   descriptor that refers to the inode, not to the name.
2. **Page cache.** A `write()` normally ends here. The page is dirty until writeback puts it on the device.
3. **Filesystem.** ext4 maps files to blocks, counts blocks and inodes separately, and journals its own metadata.
4. **Block layer.** Requests queue here, and the kernel counts them per device.
5. **md and device-mapper.** Virtual block devices built on other block devices: mirrors, straight mappings, and
   targets that change how requests behave.
6. **Loop device.** On this course it is the "disk". Below it is a file in the lab node.

`fsync` and `fdatasync` ask for the data to go all the way down. Opening a file with `O_DIRECT` skips the page cache
for reads and writes, but does not by itself make data durable.

## Which tool reads which layer

| Layer | Tools |
|---|---|
| System calls | `strace` |
| VFS: names, inodes, open files | `ls -li`, `stat`, `readlink`, `realpath`, `find`, `lsof`, `fuser`, `/proc/<pid>/fd` |
| Page cache | `/proc/meminfo` (`Dirty`, `Writeback`) |
| Filesystem | `df -h`, `df -i`, `du`, `findmnt`, `dumpe2fs -h` |
| Block layer | `iostat -x`, `pidstat -d`, `/proc/<pid>/io`, `/proc/pressure/io`, `/sys/block/<dev>/stat` |
| md and device-mapper | `lsblk`, `dmsetup ls --tree`, `dmsetup table`, `/proc/mdstat`, `mdadm --detail` |
| Loop | `losetup -l`, `mira-storage list` |

`iostat`, `lsblk`, `/proc/mdstat` and `/proc/pressure/io` also show other machines on the shared kernel. Only the
devices with this node's prefix (`mira-storage id`) are yours.
