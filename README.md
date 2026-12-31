# causticos

An x86_64 operating system written in [Caustic](https://github.com/Caua726/Caustic),
a from-scratch systems language with its own compiler, assembler and linker. It
boots under Limine, runs its own ring-3 programs, and compiles itself.

**The ISO boots the whole system with no disk.** About 10 MB: a kernel, a
compositor, a window manager, a terminal, and 81 programs — including a TCP/IP
stack with TLS, and audio. Write it to a USB stick and a real machine comes up
into a desktop.

```sh
caustic-mk run doctor     # is everything installed?
caustic-mk run run        # build the kernel, the userspace and the ISO, then boot it
caustic-mk run build      # just the build, no boot
```

That is the whole loop, and it is the same on Linux, WSL and Windows. **`run`
builds first**, so an edited source file is on the screen one command later and
a boot never quietly shows you the previous build. A full build is about two
seconds; the machine it boots needs 64 MB of RAM (128 MB under UEFI, where the
bootloader sets 64 MiB aside for the firmware) and no hardware virtualisation.

- **[docs/INSTALL.md](docs/INSTALL.md)** — what to install, per operating system
- **[docs/WRITING-APPS.md](docs/WRITING-APPS.md)** — writing a program: terminal, window, network, audio
- **[docs/build-and-run.md](docs/build-and-run.md)** — every command and flag, profiles, how the live ISO works

---

causticos has its own syscall ABI and its own executable format, CSE — the
*Caustic Standard Executable*. You build a program for the `caustic` target and
get a `.cse` the kernel loads and runs in ring 3.

A `.cse` is polyglot. The toolchain welds a causticos, a Linux and a Windows
image into one file (macOS planned), so the same binary runs natively on each —
every image calls its own OS's syscalls, APE/Cosmopolitan-style. On causticos,
the kernel pulls out the causticos image and runs it.

For the friendly version of how that works, see
[docs/executables.md](docs/executables.md); the exact byte layout and syscall
contract live in [docs/CSE_FORMAT.md](docs/CSE_FORMAT.md).

About 98k lines of Caustic in 300 source files — 43k in the kernel, 55k in the
userspace (`git ls-files '*.cst' | xargs cat | wc -l`). x86_64 only.

## What works

- **Boot** — Limine, long mode, higher-half kernel at `0xFFFFFFFF80000000`. The ISO carries its own root volume, so it boots a complete desktop with no disk attached.
- **SMP** — AP bring-up, per-CPU state, ticket locks. Validated at `-smp 1/2/4`.
- **Memory** — buddy physical allocator, binned heap, 4-level paging, a single kernel-VA mapper, strict reserve+commit (no demand paging), per-address-space VMA and file-descriptor tables.
- **Scheduler** — EEVDF across QoS bands plus a deadline class (EDF + CBS), preemptive, backed by red-black trees.
- **Time** — PIT, LAPIC timer (calibrated against the HPET), HPET nanosecond clock, RTC wall clock. ACPI discovery (RSDP/XSDT/MADT/MCFG/HPET) and IOAPIC routing.
- **Drivers** — a declarative framework where devices are described in `.cdvrspec` files, over PCI, with shared-IRQ chaining. PS/2 keyboard and mouse, virtio-tablet, e1000, virtio-net and virtio-sound.
- **Storage** — AHCI (SATA) and a RAM-backed live root, behind one block-device registry; a FAT32 implementation (read, write, create, unlink, rename, mkdir) and a POSIX-shaped VFS on top.
- **Network** — e1000 and virtio-net drivers under a `DEV_NET` class that hands userspace raw ethernet frames, and `netd`: ARP, IPv4, ICMP, UDP, TCP, DHCP, DNS, HTTP/1.1 and TLS 1.3 with certificate verification, all in ring 3. `wget https://…` works.
- **Sound** — a `DEV_AUDIO_OUT` / `DEV_AUDIO_IN` class: a DMA ring of PCM and a control page, mapped into the holder, or fed with `write()`. Mixing is in userspace (`soundd`), not the kernel, with a master volume and mute the taskbar's speaker and the volume keys control: `aplay` uses it by default, reports a missing mixer channel, and takes exclusive hardware control only with `--direct`. virtio-sound drives it; Intel HDA (the one real machines have) is still to come.
- **Userspace** — ring 3 via `iretq`, `SYSCALL`/`SYSRET`, process spawn with fd handoff, channels, shared segments, eventfds, surfaces. The desktop image carries 81 programs (`caustic-mk run profiles` lists them): a shell, 41 coreutils, monitors (`ps`, `top`, `btop`, `htop`, `df`, `free`), editors (`vic`, `pager`, `hexedit`), and the network and audio tools (`ping`, `wget`, `nslookup`, `nc`, `httpd`, `aplay`, `arecord`).
- **Spawning names the image, never carries it** — a path, or an fd you hold (a file, or a segment for an image that was never on disk). The kernel reads it once into frames that every later spawn of the same program maps instead of copying, so a second terminal costs its data and not its code. Changing a file a process is running from is `E_TXTBSY`.
- **Desktop** — a compositor that owns the framebuffer and input, a window manager with tags, layouts and a config file, a terminal emulator, a launcher, a file manager and an image viewer — the last three on [caustic-media](https://github.com/Caua726/caustic-media)'s toolkit. The launcher's first page holds the window programs and a Terminal folder the rest; only visible icons are decoded. One palette, dark or light (`look`), colours all of it.
- **Installer** — `instalar` (a window, or a command) puts the live system on a disk: GPT, one FAT32 partition that is both the EFI system partition and the root, Limine for BIOS and UEFI. The disk then boots alone, its root found by partition GUID. Disks and partitions are a device class (`DEV_BLOCK`), and volumes mount at run time.
- **Self-hosting** — the Caustic compiler compiles itself *on* causticos, four rounds, byte-identical.

## What's not there yet

- Audio has no mixer in the kernel: one program holds the stream at a time (the grab stack makes that a takeover rather than a refusal). `soundd` is what makes two programs audible at once.
- Intel HDA — the audio device real machines actually have — is not written yet; virtio-sound covers the VM.
- The installer (`instalar`, [docs/installer.md](docs/installer.md)) takes a whole SATA disk: no NVMe, no encryption, no A/B updates, and nothing kept of what was on the disk.
- FAT32 is the only filesystem. Volumes mount and unmount at run time, but every FAT32 operation still goes through one filesystem lock.
- No ASLR, no KPTI (single-trust for now). x86_64 only.

## Running it

The only thing that has to be installed is the
[Caustic toolchain](https://github.com/Caua726/Caustic). One library is a
declared dependency —
[`caustic-crypto`](https://github.com/Caua726/caustic-crypto), for the TLS stack
and X.509 verification — and `caustic-mk` clones it into `.caustic/deps` at its
pinned tag on the first build. There is nothing to fetch by hand and nothing
that has to sit in a particular directory.

The three commands at the top are the whole loop, and the flags worth knowing:

```sh
caustic-mk run run -- --headless          # serial only, no window
caustic-mk run run -- --smp 4 -m 256M     # more cpus, more memory
caustic-mk run run -- --kvm               # use the host accelerator (default is TCG)
caustic-mk run run -- --profile shell     # a shell instead of the desktop
caustic-mk run run -- --persist           # attach a disk and boot from that instead
caustic-mk run run -- --no-build          # boot the ISO that is already there
caustic-mk run profiles                   # what a profile actually ships
caustic-mk run verify                     # the regression sweep, both gates, ~15s
caustic-mk run libvirt                    # build, then boot it as a libvirt domain
```

`run` boots **with no disk attached** — the root travels inside the ISO as a
sparse container the kernel expands into RAM. Write to it freely; it is
volatile, and the boot says so.

`caustic-mk run libvirt` does the same build and boots the same machine as a
libvirt domain instead, on `qemu:///session` and with no root. Worth it on a
Wayland desktop, where QEMU's own window does not open and the SPICE console
does — and the VM outlives the shell that started it.

Writing the ISO to a USB stick gives the same system on real hardware, BIOS or
UEFI, with nothing else installed:

```sh
caustic-mk run usb -- /dev/sdX
```

Installing the prerequisites is [docs/INSTALL.md](docs/INSTALL.md), per OS.
Every command and flag, the profile format and the ISO's layout are in
[docs/build-and-run.md](docs/build-and-run.md).

## Layout

```
kernel/
  main, limine, gdt, idt, port, serial, util, ksym, fb   boot, traps, I/O, console
  pmm, heap, vmm, vma                                     physical / heap / virtual memory
  sched, rbtree, smp, lock, lapic, timer, hpet           scheduling, SMP, clocks
  acpi, ioapic                                           ACPI tables, interrupt routing
  driver, spec, specparse, pci, io, platform_bus         declarative driver framework
  ahci, storage, fat32, vfs                              SATA, block layer, FAT32, VFS
  pcitest                                                e1000 NIC driver
  syscall, syscall_entry.s, syshandlers, abi             syscall entry, dispatch, ABI
  userspace, elf, cse, process, kbd                      ring-3 entry, ELF/CSE loaders
font/font8x8.cst                                         8x8 bitmap font
  ramvol, cmdline                                        live root, kernel command line
scripts/                                                 build helpers (FAT32, CSVI, ISO, QEMU)
profiles/                                                what each root image ships
docs/                                                    overview, executables, CSE_FORMAT spec
```

The hand-written assembly (`kernel/smp_asm.s`, `kernel/syscall_entry.s`) holds the raw entry points. Anything that runs before a stack frame exists — the syscall trampoline, the SMP primitives — can't be a Caustic function, because the compiler's prologue would run on the wrong stack.

## Caustic quirks

The assembler ignores instructions it doesn't recognize instead of erroring, so the kernel drops to raw bytes more than usual:

| Instruction | Encoded as |
|---|---|
| `cli` / `sti` / `hlt` | `.byte 0xFA` / `0xFB` / `0xF4` |
| `in` / `out` | `.byte 0xEC` / `0xEE` |
| `iretq` / `sysretq` | `.byte 0x48,0xCF` / `0x48,0x0F,0x07` |
| `mov ds/es/fs/gs, ax` | `.byte 0x8E, ...` |
| `mov cr0/cr3, r` | `.byte 0x0F,0x22, ...` |
| `lgdt` / `lidt` / `invlpg` / `fxsave` | `.byte` sequences |
| `wrmsr` / `rdmsr` / `lock xadd` | `.byte` (see `kernel/smp_asm.s`) |
| `gs:[off]` segment override | `.byte 0x65, ...` |

Two structural ones worth knowing: a function used as a raw CPU entry point (LSTAR, IDT vectors) has to be hand-assembly, not a Caustic `fn`, or its prologue corrupts the incoming stack; and the compiler crashes on cyclic module imports, so module composition is pushed up to `main`.

## License

MIT — see [LICENSE](LICENSE).
