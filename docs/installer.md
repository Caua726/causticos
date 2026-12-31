# The installer

`instalar` puts the running live system on a disk. Afterwards the machine starts
from that disk alone, by BIOS or by UEFI, and `/var` keeps what is written to it.

It is in the launcher, in the desktop and full profiles. The same code also runs
from a terminal:

```sh
instalar --list                                    # the disks, and whether each can take it
hw block instalar --disk ahci-p0 --yes [--timezone Area/City] [--keymap NAME]
```

Writing to a disk takes a key to the disks. The launcher hands the installer
one, but a command typed in a terminal holds none until `hw block` gives it.
Listing the disks needs no key.

## The window

The window is an assistant with five steps.

1. **Disk.** Every disk with its model and size. Some disks are left off the
   list:
   - the one the running system lives on;
   - volatile devices such as `ram0`;
   - single partitions.

   A disk under 128 MiB, or one with a volume mounted, is shown but cannot be
   picked, and its reason is printed under it.
2. **Erase.** Says the whole disk is erased, and will not move on until the box
   is ticked.
3. **Time zone and keyboard.** Filled in from the session, from `/var/timezone`
   and `/var/keymap`. The time zone must exist under `/etc/zoneinfo`.
4. **Installing.** Shows a progress bar and the current step. Back and Cancel
   are disabled until the install ends. On an error the page says which step
   failed and why.
5. **Done.** The Restart button reboots the machine.

The window runs `/instalar.cse` as a child with a hardware key narrowed to
`DEV_BLOCK`, and reads its progress lines. The terminal mode prints those same
lines.

## What goes on the disk

| | |
|---|---|
| Protective MBR | Limine's BIOS boot sector in the code area (bytes 0–439). The sector also holds the stage 2 location (offset `0x1A4`) and the protective partition entry. |
| GPT | The primary header and entries at LBA 1, the backup at the end of the disk. CRCs are computed, and the disk GUID is random. |
| Partition 1 | From 1 MiB to the end of the disk, in whole MiB. It is the **EFI system partition** and also the **root**: FAT32, labelled `CAUSTICOS`, with a random partition GUID. FAT32 caps it near 2 TiB; past that, the rest of the disk is left free. |
| Partition 2 | The gap before 1 MiB: a **BIOS boot partition** holding Limine's stage 2. Limine refuses to install its BIOS stages on GPT without one. |

Partition 1 holds:

- the live tree, copied file by file in the kernel (`FILE_COPY`);
- `/EFI/BOOT/BOOTX64.EFI`, for the UEFI firmware;
- `/boot/kernel.elf` and `/boot/kernel.sym`;
- `/boot/limine/limine-bios.sys` and `/boot/limine/limine.conf`. The config
  matches the live ISO's except for two things: it has no module, and the
  command line names the root as `root=uuid:<partition GUID>`.

`/var` keeps its directories but none of the live session's files: window
layouts, thumbnails, settings chosen while trying the system. Those belong to
a trial session, not to the installed system, which starts clean with only the
time zone and keyboard layout picked in step 3.

The boot chain, by firmware:

- **BIOS:** the MBR's boot sector loads stage 2 from the BIOS boot partition.
  Stage 2 reads `limine.conf` and the kernel from partition 1.
- **UEFI:** the firmware loads `/EFI/BOOT/BOOTX64.EFI` from the ESP, which is
  partition 1.
- **Both:** the kernel then finds `/` by the partition's GUID, not by port
  number, so moving the disk to another port or adding a second disk does not
  change the root.

### Limine's BIOS bytes

`limine bios-install` is a host program, and causticos does not have it. At
build time, `scripts/limine-hdd.py` runs the host's `limine bios-install` on two
small scratch GPT images and extracts the boot sector and stage 2. It cross-
checks the stage 2 location Limine recorded. `mkiso.sh` then puts the result in
the live root as `/boot/limine/limine-bios-hdd.bin`. The installer copies the
boot sector into the MBR and patches it the way `limine bios-install` does:

- the timestamp bytes and the partition table are kept;
- the stage 2 location is written at `0x1A4`;
- `55 AA` goes at the end of the sector.

## The kernel side

- **Block devices.** Disks and partitions are a device class, `DEV_BLOCK`,
  opened with `DEV_OPEN`. `DEV_INFO` with `DEV_INFO_EXT` describes each one:
  - size and sector size;
  - model;
  - mounted, root, volatile and writer flags;
  - for a partition: the disk it is on, its number and its GUIDs.

  A device takes one writer at a time. While a volume on a disk is mounted, raw
  writes to that disk or its partitions are refused with `E_BUSY`.
- **GPT.** The kernel reads the table at boot and checks the protective MBR,
  the header CRC and the entries CRC. If the primary is bad it falls back to
  the backup. Each partition becomes its own device (`ahci-p0p1`) that can
  reach only its own sectors. When a key that wrote a whole disk is closed,
  the kernel reads the table again: partitions that changed go away and new
  ones appear.
- **`root=uuid:`.** A disk with a GPT is never chosen as root by priority. The
  command line names the root partition by its GUID.
- **`MOUNT` / `UNMOUNT`.** Volumes are mounted and unmounted at run time.
  `UNMOUNT` writes back everything pending and flushes the disk's cache. It is
  refused while anything is still open on the volume.

The calls are documented in `docs/syscall-abi.md` and `kernel/abi.cst`.

## The proof

`scripts/test-install.sh` is the `install` gate of `caustic-mk run verify`
(`--install-only` runs it alone). It boots the live ISO with an empty 256 MiB
disk. Its `/init` is `tests/instalt`, which runs
`instalar --disk ahci-p0 --yes …` and powers off.

From the host, the gate then checks the disk with `sgdisk -v` and `fsck.fat -n`.

Then it starts the machine from the disk alone, with no CD, three times:

- BIOS;
- UEFI (OVMF);
- BIOS again.

Each boot increments `/var/bootcount`. The gate requires the counts 1, 2 and 3,
and the time zone chosen at install. It takes about 15 s under TCG.

## Not done

- **NVMe.** The kernel has no NVMe driver, so a machine whose only disk is
  NVMe has nothing to install to.
- **Encryption.**
- **A/B updates.**
- **Keeping another system.** The installer takes the whole disk and does not
  resize or keep existing partitions.
- **4Kn disks are untested.** A 4K-logical-sector disk (4Kn) is handled
  throughout: the GPT layout, the FAT32 geometry, and the AHCI driver reading
  the sector size from IDENTIFY. QEMU cannot present a 4Kn SATA disk, so that
  path has not run. 512e disks (4 KiB physical, 512 logical) have been
  installed and booted.
