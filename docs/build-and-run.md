# Building and running causticos

Everything goes through `caustic-mk` and the `Causticfile` in the repository
root. There is no separate build script to learn: the manifest declares the
targets and the commands, and `caustic-mk run <name>` runs them.

```sh
caustic-mk run doctor     # is everything this needs installed?
caustic-mk run run        # build kernel + userspace + live ISO, then boot it
caustic-mk run build      # just the build, no boot
```

Arguments after `--` reach the command as its own:

```sh
caustic-mk run run -- --headless --smp 4
caustic-mk run run -- --profile shell
```

**`run` and `libvirt` build before they boot.** Everything downstream of an
edited source file is stale by definition, and a boot that silently shows the
previous build is the most expensive kind of wrong answer — you end up debugging
the symptom of a fix you did not actually run. The build is incremental and costs
about two seconds when nothing changed. `--no-build` boots what is already there,
and `--iso PATH` implies it. `scripts/rebuild.sh` is the one definition both
share.

## Requirements

| Tool | Why | If it is missing |
|---|---|---|
| `caustic`, `caustic-as`, `caustic-ld` | compiler, assembler, linker | install the Caustic toolchain, or add `~/.local/bin` to `PATH` |
| `caustic-mk` | reads the `Causticfile` | `cd ../Caustic && ./caustic-mk build caustic-mk`, then put it on `PATH` |
| `$CAUSTIC_DIR` | the userspace links against its `std/` | defaults to `../Caustic`; set it if yours is elsewhere |
| Limine under `$LIMINE_DIR` | the bootloader | `pacman -S limine`, or set `LIMINE_DIR` |
| `xorriso` | builds the ISO | `pacman -S libisoburn` |
| `qemu-system-x86_64` | runs it | `pacman -S qemu-system-x86` |
| `python3` ≥ 3.8 | the image tooling | — |

`/dev/kvm` is optional. Without it everything still runs under TCG, roughly ten
times slower, and the tools say which one they used rather than leaving you to
infer it from the boot time.

`libvirt` and `virt-viewer` are optional too, and only `caustic-mk run libvirt`
wants them — worth having on a Wayland desktop, where QEMU's own window does not
open and the SPICE console does.

Notably **not** required: `mkfs.fat` and `qemu-img`. `scripts/fat32.py` formats
its own volumes, which is the only way to guarantee the geometry satisfies every
check the kernel makes on mount.

## Commands

### `build`

Kernel, then userspace, then the ISO.

| Flag | Meaning |
|---|---|
| `--profile <name>` | which programs go in the root image (default `desktop`) |
| `--no-live` | build the ISO **without** the root module; it will need a disk to boot |
| `--cmdline "..."` | bake a kernel command line into the ISO |
| `--out PATH` | write the ISO somewhere other than `build/causticos.iso` |

### `run`

Builds kernel, userspace and ISO, then boots it.

| Flag | Meaning |
|---|---|
| `--no-build` | skip the build; boot the ISO that is already there |
| `--profile NAME` | which programs the root image ships (default `desktop`) |
| `--cmdline "..."` | bake a kernel command line into the ISO |
| `--headless` | no window; serial on stdout |
| `--kvm` / `--no-kvm` | override the automatic choice |
| `-m SIZE`, `--smp N` | memory (default `64M`, `128M` with `--uefi`) and cpu count (default 2) |
| `--uefi` | boot through UEFI firmware (OVMF, found by `scripts/ovmf.py`) instead of the BIOS |
| `--persist[=PATH]` | attach a FAT32 disk and boot from **it** instead of the live root; created from the current profile if absent |
| `--iso PATH` | boot a different ISO; implies `--no-build` |
| `--monitor` | headless, with the QEMU monitor on `/tmp/cos-mon` and QMP on `/tmp/cos-qmp` |

The kernel command line does **not** go on a QEMU argument. `-append` only
reaches a kernel loaded with `-kernel`, and this one is loaded by Limine off the
ISO — so it is baked into the ISO at build time, which is what `--cmdline` does.
Passing `-append` with a bootloader in the picture silently does nothing.

UEFI needs 128 MB where the BIOS needs 64, and the difference is the loader's:
Limine sets 64 MiB aside for the firmware before it loads anything, and OVMF is
holding some 45 MB of its own at that point, so below about 120 MB the boot
stops in Limine with `High memory allocator: Out of memory`. None of it is lost
once the kernel runs — it takes the firmware's boot-time memory back — so the
128 MB UEFI machine ends up with more free memory than the 64 MB BIOS one.

### `libvirt`

The same build and the same machine, hosted by libvirtd instead of a bare QEMU
process — a domain you drive from virt-manager, `virsh`, or the viewer this opens
for you.

```sh
caustic-mk run libvirt                    # build, define, start, open the viewer
caustic-mk run libvirt -- --console       # serial on this terminal instead
caustic-mk run libvirt -- --persist       # with a disk on SATA port 0
caustic-mk run libvirt -- --stop          # destroy the running domain
```

Two things it buys over `run`, and they are the whole reason it exists:

- **SPICE.** QEMU's own GTK window does not open under native Wayland; the
  virt-viewer console does, and the guest's absolute pointer (virtio-tablet)
  needs no grab there — so the window manager is usable with a mouse.
- **A VM that outlives the shell.** Close the terminal and the guest keeps
  running. Reattach with virt-manager whenever.

| Flag | Meaning |
|---|---|
| `--no-build` | skip the build; boot the ISO that is already there |
| `--profile NAME` | which programs the root image ships (default `desktop`) |
| `--cmdline "..."` | bake a kernel command line into the ISO |
| `--persist[=PATH]` | attach a FAT32 disk on SATA port 0 (default `build/disk.img`, created from the current profile if absent) |
| `--reseed` | rebuild that disk from the current profile even if it exists |
| `-m SIZE`, `--smp N` | memory (default `64M`) and cpu count (default 2) |
| `--kvm` / `--no-kvm` | domain type `kvm` instead of `qemu`/TCG |
| `--iso PATH` | boot a different ISO; implies `--no-build` |
| `--name NAME` | domain name (default `causticos`) |
| `--console` | serial on this terminal (`virsh console`) instead of a window |
| `--no-viewer` | start it and return; attach later |
| `--define-only` | build and define the domain, do not start it |
| `--stop` | destroy the running domain and exit (builds nothing) |

The order is load-bearing: **build, stop, define, start.** Build first because a
failed build must leave the VM you are looking at alone rather than killing it
for nothing. Stop before touching `build/disk.img`, because a running domain
holds a write lock on it and `--reseed` underneath one would either fail or hand
the guest a volume that changed while it was mounted.

The connection is `qemu:///session`, not `qemu:///system`: the session daemon
runs as you and reads `build/` with no permission or AppArmor argument, and needs
no root. Override with `LIBVIRT_DEFAULT_URI`. If it cannot connect, the fix is
almost always `systemctl --user start virtqemud.socket`.

**The domain is redefined on every invocation, and a running one is stopped
first.** A running domain pins the ISO *file* it was started with, so a fresh
build alone would not reach it — the boot would cheerfully show you the previous
one. It also means anything you change by hand in virt-manager is overwritten the
next time you run it: change `causticos.libvirt.xml` instead.

`causticos.libvirt.xml` in the repository root is a **template**, not a domain
you can define by hand: the script substitutes the paths, memory, cpu count and
accelerator into it and writes `build/causticos.libvirt.xml`, which is what
libvirt actually gets. Absolute paths are the reason — libvirt resolves nothing
relative to a working directory, so a checked-in XML with a `$HOME` baked into it
boots on exactly one machine.

Its device set mirrors `scripts/qemu-args.sh` down to the MAC addresses: the same
e1000 and virtio-net, virtio-tablet, virtio-sound, PS/2 keyboard, stdvga, q35.

The two independent SLIRP backends use non-overlapping IPv4 subnets in both
launch paths:

| NIC | Driver | Subnet | DHCP lease | Gateway |
|---|---|---|---|---|
| 0 | e1000 | 10.0.2.0/24 | 10.0.2.15 | 10.0.2.2 |
| 1 | virtio-net | 10.0.3.0/24 | 10.0.3.15 | 10.0.3.2 |

The guest learns these addresses and routes through DHCP; they are not driver
defaults. The boot smoke's ARP probes target the gateway on each fixture's link.

When you add a device to one, add it to the other — a driver that enumerates
under `run` and is missing under virt-manager is a bug found at the worst
possible moment. The one deliberate difference: `qemu-args.sh`'s `hostfwd` for
`httpd` has no libvirt equivalent on the SLIRP backend, so a test that dials
*into* the guest belongs under `run`.

### `verify`

Five gates, all against the same kernel binary the ISO ships.

| Gate | What it boots | What it proves |
|---|---|---|
| `live` | the ISO alone, no disk on the bus | the root travels inside the image |
| `persist` | a scratch disk, `--no-live` ISO, `selftest` command line | the AHCI driver and the FAT32 write path work |
| `smoke` | the ISO with the `smoke` command line | the in-kernel gauntlet: memory, devices, the VFS, ring 3 |
| `uefi` | the live ISO through OVMF, at 128M | the UEFI loader path, and the firmware's memory taken back |
| `nohpet` | the `smoke` boot on a machine with no HPET (`QEMU_HPET=off`) | the clock that replaces the HPET (the ACPI PM timer) runs at the real rate: the audio smoke measures it |

After the gates, two more checks run once each: `interaction` (the shell typed
at through QEMU's keyboard) and `install` (`scripts/test-install.sh`, see
[installer.md](installer.md)): the live ISO installs onto an empty disk with
`instalar`, and the disk alone then boots by BIOS, UEFI and BIOS again, each
boot counting itself in `/var`. `--install-only` runs just that one.

Every gate also requires the kernel to have taken the bootloader's memory back,
which it does only once every cpu has left the stack it booted on. The `uefi`
gate needs UEFI firmware on the host; without it the gate is skipped, and the
sweep says so.

```sh
caustic-mk run verify                              # 1,2,4 cpus x 1 boot x 5 gates
caustic-mk run verify -- --smp 2 --runs 5          # hunting an intermittent
caustic-mk run verify -- --live-only --keep-logs
caustic-mk run verify -- --uefi-only
caustic-mk run verify -- --install-only
```

Everything it touches lives under `build/verify/` and is created per run, so it
is safe to run while a VM holds `build/disk.img` open. A failure names the
markers that were missing and keeps the serial log.

`scripts/test-userspace.sh` runs the ring-3 self-tests and host-driven VM checks.
The guest runner waits for each test with the std's `wait`, which returns once
the child has exited, and only reports an exit code after successful
collection; other wait errors are failures.
`scripts/test-runall.sh` isolates that contract with a child that exits 23 after
six seconds: the runner must report 23 and exit 1, never a false success.

### `profiles`, `root`, `clean`, `distclean`, `usb`

```sh
caustic-mk run profiles                 # resolve a profile and print what ships
caustic-mk run profiles -- --profile dev
caustic-mk run root                     # just the volume: build/rootfs.{img,csvi}
caustic-mk run clean                    # build artifacts
caustic-mk run distclean                # also generated .cst.s / .s.o
caustic-mk run usb -- /dev/sdX          # write the ISO to a stick (asks first)
```

## Profiles: what ships

Two declarations, no overlap:

- **`userspace/Causticfile`** — what *can* be built. Every program with its
  source path, 75 of them. This is the only place a program's source is written
  down.
- **`profiles/<name>.profile`** — what *ships*. Which of those programs go in an
  image, plus the config files and directories around them.

| Profile | Contents |
|---|---|
| `base` | the ~55 tools, and nothing that decides what `/init` is |
| `desktop` *(default)* | `base` + compositor as `/init`, window manager, terminal, launcher, `/etc/wm.cst` |
| `shell` | `base` + the shell as `/init` |
| `dev` | `desktop` + the self-hosted compiler and its source tree (all optional) |
| `verify` | `desktop` + the fixtures the kernel's FAT32 self-test reads |

Directives:

| Directive | Meaning |
|---|---|
| `include <profile>` | splice another profile in here |
| `bin <target> [as <guestpath>]` | ship `userspace/build/<target>.cse` |
| `init <target>` | ship it as `/init.cse` — what the kernel launches — and name the first process with `<target>` in `ps` (the ISO build carries the name on the command line as `initname=`) |
| `file <hostpath> <guestpath>` | copy a host file |
| `text <guestpath> <content>` | literal content (`\n`, `\t` honoured) |
| `dir <guestpath>` | an empty directory |
| `mirror <hostdir> <guestdir> [--only <glob>]` | recursive copy |
| `icons <catalog>` | generate original RGBA/QOI CSIF icons into `/icons` |
| `size <bytes\|48M>` | volume size for this profile |
| `opt <directive>` | skip silently when the source is missing |

Later writes win, so a profile can override something it included. Quote a path
that contains spaces — `text "/long name.txt" hello` — because FAT32 allows them
and the kernel's own self-test depends on one.

The base image's `/hello.txt` sample ends with a newline, as a complete text
line should.

`base` includes `icons assets/apps.tsv`, so shell, desktop, dev and verify
images all carry the icons. Each TSV row contains the executable basename,
icon family, short badge and description. The icons are vector drawings, one
per family, in `assets/icons/*.svg`: a rounded tile in the family's colours
with its pictogram in white. `scripts/make_icons.py` draws each at 56×56 with
`scripts/svgicon.py` — a rasteriser of the part of SVG they use, antialiased
4×4, in Python's standard library alone — and encodes it with the CSIF encoder.
Drawn families are cached in `build/icon-cache` by the drawing's and the
rasteriser's hash. No icon pack is downloaded and no binary is checked in.

The base profile also installs the same catalogue at `/etc/apps.tsv`. The
launcher (`userspace/apps/launcher`, on caustic-media's toolkit) shows on its
first page the programs that open a window of their own, and keeps the ones
that run in a terminal in the Terminal folder — the CSE header's window bit says
which, so there is no list to keep. Typing searches every program, names that
start with the text first, then names holding it, then descriptions; the line
under the grid says what the selected program does. Icons are decoded the
first time their tile is drawn.

### Colours

`/etc/look` holds a dark and a light palette and says which is in use;
`/var/look` overrides it key by key. `look` says which is in use, and
`look dark`, `look light` and `look toggle` choose: the window manager, the
launcher and the toolkit's programs watch both files and turn at once
(`userspace/lib/look`).

### Time zone

The RTC and every file time on disk are UTC; the zone the clocks show is a
userspace choice. `timezone` reports the zone in use, `timezone list [TEXT]`
lists IANA's zones with their current offset, `timezone set America/Sao_Paulo`
chooses one (any capitalisation; kept in `/var/timezone`), and
`timezone reset` returns to the image default in `/etc/timezone` (UTC). The
launcher lists it as "timezone".

The taskbar clock shows `HH:MM:SS` and the zone's abbreviation (`UTC`, `-03`,
`BST`) and follows a change as soon as it is made; the compositor's night light
follows the same local hour. `date` prints local time with the abbreviation,
`date -u` prints UTC, and `+FORMAT` adds `%z` and `%Z`; `%s` stays the instant.
`ls -l` shows write times in the chosen zone. Clicking the clock opens a
calendar of the current month with today marked, the zone and its offset;
its "Change time zone" row opens `timezone` in a terminal. A click elsewhere
or Esc closes it.

The database is IANA tzdata, compiled to TZif by `scripts/update-tzdata.sh`
into `userspace/lib/tz/zoneinfo` and shipped as `/etc/zoneinfo`; daylight
saving rules apply automatically, including the POSIX rule every zone carries
for dates past its last listed transition. After refreshing it, run
`scripts/gen-tzt.py` so the `tzt` self-test checks the new data against
CPython's `zoneinfo`.

### Volume

The speaker left of the clock shows soundd's master volume: three waves, two,
one, or a cross for muted (or all the way down); grey with a question mark when
no mixer is running. Clicking it opens the volume above it: the percentage, a
slider (press anywhere on it and drag; it follows until the button comes up)
and a Mute / Unmute button. A click elsewhere or Esc closes it; while it is
open the arrows move it by 5 and M mutes. The wheel over the speaker or the
popup moves it 5 a notch, and a middle click on the speaker mutes or unmutes.
A keyboard's Volume Up, Volume Down and Mute keys work wherever the focus is.
The volume is kept in `/var/sound`, so it survives a reboot on a persistent
root, and any program that changes it (a settings window) moves the speaker
too.

### Desktop keyboard shortcuts

| Shortcut | Action |
|---|---|
| `Super+Enter` | Open a terminal. |
| `Super+Space` | Open the application launcher. |
| `Super+Q` | Close the focused window. |
| `Alt+Tab` / `Alt+Shift+Tab` | Show the window list while cycling to the next / previous window; release Alt to commit. |
| `Super+T` | Cycle the current tag's layout: Float → Tile → Monocle → Float. |
| `Super+F` | Toggle the focused window between floating and arranged. |
| `Super+Z` | Promote the focused window to master. |
| `Super+grave` | Toggle the scratchpad terminal; start it if absent. |
| `Super+Shift+grave` | Send the focused window to the scratchpad, replacing its previous window. |
| `Super+I` / `Super+D` | Increase / decrease the master-window count (1–8). |
| `Super+H` / `Super+L` | Decrease / increase the master area by 5 percentage points (20–85%). |
| `Super+J` / `Super+K` | Focus the next / previous window. |
| `Super+-` / `Super+=` | Minimize / maximize or restore the focused window. |
| `Super+0` | Show all nine tags. |
| `Super+1`…`9` | View tag 1–9. |
| `Super+Shift+1`…`9` | Move the focused window to tag 1–9. |
| `Super+Ctrl+1`…`9` | Toggle tag 1–9 in the current view. |
| `Super+Shift+Q` | Power off after pressing the chord twice within four seconds. |
| Volume Up / Volume Down / Mute | Change the master volume by 5, or mute and unmute it. |

The taskbar's layout badge spells out `FLOAT`, `TILE`, or `MONOCLE`; click it
to cycle. Back in `FLOAT`, windows that tile or monocle arranged return to the
position and size they had before; a window moved or resized by hand keeps
where it was put.
At the prompt, terminal windows are labelled `term#<pid>`; while a foreground
command runs, its name replaces that label.

Windowed terminals drain queued WM messages in batches of up to 64 reads,
preserving message order and partial frames. Each batch yields to job output,
exit events, and pending commits; idle terminals still block in `poll`.

Foreground output that leaves the cursor mid-line is separated from the next
shell prompt; output that already ends in a newline does not gain a blank line.

The `cd` builtin includes the requested path in failures and distinguishes
missing paths from non-directories.

After `cd /d`, a program started from the shell resolves the relative names it
is given in `/d`: `touch x` creates `/d/x`, `vic n.txt` saves `/d/n.txt`, `ls`
and `du` with no argument and `find` list `/d`, in every stage of a pipeline.
The shell hands each program its directory as a directory key (`KEY_DIR`): a
later `cd` does not move a program already running, and renaming the directory
(or one above it) does not lose it — `vic n.txt` started in `/d` still saves
into it after `/d` became `/e`. A program in a directory that was removed opens
nothing by a relative name. Programs that start others — `run`, `find -exec` —
hand on their own key.

A program that takes hardware itself — `ping`, `netsnoop`, `aplay --direct`,
`arecord`, a fullscreen program — needs the person at the prompt to grant it:
`hw net ping 10.0.2.2`, `hw audio aplay --direct x.wav`, `hw net,audio cmd`. The
classes are `net`, `audio` (`audio-out`, `audio-in`), `screen`, `keyboard`,
`mouse` and `tablet`, and a shell can only give what it holds: a desktop terminal
holds the network and the sound, the boot shell everything. Without `hw` the
program is refused the device and says how to ask for it. `ifconfig` needs no
grant: it asks netd, which holds the ports.

`mkdir` reports the requested path and the kernel's reason for failure, such
as `already exists`.

`rm` reports missing files as `no such file or directory` and reserves `-r`
advice for directories.

`cat` rejects a directory with an `is a directory` diagnostic instead of
silently treating it as an empty file.

`head -N` accepts a classic decimal line count as its first argument, including
zero; later `-n` or `-c` options take precedence. File and piped input use the
same streaming path as `head -n N`.

`tail -N` and `tail +N` take GNU's classic form: one first argument
`[-+][N][b|c|l][f]` (the last N, or from the Nth on; in lines, bytes or
512-byte blocks; `f` follows), with at most one file after it. Next to another
option or a second file, the digits are an option out of place, and `tail`
refuses them, as GNU does.

`wc` leaves a single selected stdin count unpadded (`echo pipe | wc -c` prints
`5`). Multiple selected pipe counts retain aligned columns.

`ps`, `htop`, and `btop` represent the kernel once, as PID 0, with the kernel's
own threads; each user thread is counted on its process's row only. The first
actual user program is PID 1, with its own threads and resident memory; there is no
empty synthetic `init` process. The first process is labelled with the name the
boot command line carries (`initname=`, which the ISO build takes from the
profile's `init` line: `compositor` on the desktop, `shell` in the shell profile),
or `init` when boot does not say. Children whose parent exits are adopted by the
kernel root (PPID 0), and the orphan reaper collects them after they exit.
The fullscreen shell starts boot services only when it is PID 1. Other shells,
including orphans with PPID 0, use inherited service channels when available
instead of starting a second network stack or mixer.
Process labels are the basename of the supplied `argv[0]`, without `.cse`, so
launching a program through the launcher or a shell uses the same label.
The 15-byte display limit never splits a UTF-8 character; arguments themselves
are unchanged, and labels do not grant authority.

The `htop` shortcut footer separates each key from its label (`t tree`,
`q quit`) in both windowed and maximized terminals.
`btop` right-aligns compact resident-memory values in the process table;
its memory and CPU percentage headers match the data columns.

`free` declares its selected units in the table header: KiB by default or with
`-k`, bytes with `-b`, and MiB with `-m`. In `-h` output, `K` and `M` mean KiB
and MiB, not decimal multiples. The declaration also applies to `committed`.
`committed` aligns with the `total` column in every unit mode; human-readable
unit suffixes occupy the same numeric field.

`pager` requests SGR mouse tracking for its alternate screen. In `wterm`, the
wheel scrolls three file lines per notch, clamped to the first and last line.
Mouse and size reports are parsed independently of search text; ordinary
clicks and release reports do not scroll or become commands. Exiting disables
tracking, and the terminal restores its own modes after `Ctrl+C`.
The `pagert` self-test covers wheel direction and bounds, fragmented reports,
search preservation, size reports and keyboard navigation.
`q` or a standalone `Esc` closes the viewer. While entering a search, `Esc`
cancels that search first; the next `Esc` closes the viewer. Escape prefixes
inside terminal reports remain navigation, mouse or size reports, not quit keys.

`hexedit` shows `Saved N bytes` only after all bytes were written and the file
closed successfully. Further edits restore the modified marker and remove the
old save confirmation.
A failed save displays the kernel's error in red and retains the buffer and
modified marker; `s` retries without losing the edits.

Program diagnostics go to stderr and use the shell's red only while stderr
reaches a terminal. Redirected errors stay plain text, without ANSI escapes.

`help` lists shell builtins, `exit`, and installed root-level `.cse` programs
without the suffix and shell syntax. `help exit` explains the shell-specific
behavior.

In the fullscreen `shell` profile, `exit` saves command history and powers off,
because `/init` cannot terminate. In a desktop `wterm`, it closes that window.

Background job output is rendered on separate lines with the prompt restored;
while a foreground command owns the terminal, background output is drained
without drawing over that program.

`Ctrl+C` prints `^C` after an unhandled foreground job's terminal mode is
restored; programs that catch tty interrupts handle the event themselves.

The text caret appears only in the focused terminal window.

The taskbar marks an occupied tag with `*`, even when its windows are hidden by
the current view.

The focused taskbar button starts with `>` in the configured focus-border color.

When the focused window closes, the WM chooses the most recently used visible
application; the launcher is not an automatic fallback. If none remains,
keyboard focus clears until you choose a window. `Apps` and Super+Space can
still focus or open the launcher.

The shipped bindings are in `/etc/wm.cst`. Create or edit `/var/wm/config.cst`
for personal bindings: it is loaded afterward, and a binding for the same
modifier/key chord replaces the shipped one. `unbind <mods> <key>` removes a
binding. For example, `bind alt+shift p spawn_term` adds a terminal shortcut;
`unbind super space` removes the launcher shortcut. Both files are reloaded
automatically as soon as either is written. Modifier names are
`super`, `alt`, `shift`, and `ctrl`; join combinations with `+`. Key names use
physical key positions, independent of the active keymap.
Invalid bind lines and invalid colour values also appear as a taskbar notice;
the serial log keeps the diagnostic.

Super+Space opens the application launcher. If one already exists, the WM
moves it to the current view, restores it if minimized, and focuses it instead
of starting a duplicate.
The taskbar's `Apps` button also opens it when the launcher is closed.
If the launcher's screen surface cannot be allocated, the taskbar reports
that there is not enough memory.

Right-clicking the desktop or a non-window taskbar area opens `Open Apps` and
`New terminal`. A window titlebar/frame or its taskbar button offers focus or
restore, minimize or restore, maximize or restore, and close. Escape dismisses
the menu; Up/Down and Enter operate it. Right-clicks in application content
continue to go to that application.

The launcher retains complete directory filenames in growable storage, with no
application-count or label-width cutoff. Labels that do not fit have an ellipsis;
the description panel identifies the selected name. Opening a program transfers
the filename through a segment, not the 16-byte title field or a shell command.
Console programs run in a terminal using that literal image path, so spaces,
apostrophes and dollar signs do not select a different program. Directory and
allocation errors are shown rather than silently presenting a complete list.

Typing filters application names and registered descriptions without regard to
case. Backspace removes the last character. Escape clears a nonempty query; with
an empty query, Escape closes the launcher.

The highlighted tile is the keyboard selection. Arrow keys move through the
grid; PageUp/PageDown move one page, Home/End choose the first/last app, and
Enter opens the selection. The launcher closes after it successfully sends the
spawn request; a send error leaves it open. Clicking a tile follows the same
rule. The same navigation works in filtered results, and the description panel
follows the selection.

The scrollbar thumb can be dragged; clicking its track moves one page. The
scrollbar is inset from the window's resize edge.

Moving the pointer over a tile lightens its background; this is separate from
the keyboard-selection outline.

Pixel-based windows keep the arrow cursor; text-grid terminal windows use the
I-beam cursor.

`netd`, `soundd` and `httpd` are services, not one-click applications, and are
omitted from the launcher. Their executables remain installed for explicit
startup with the required channels and configuration. In particular, opening
the application grid cannot start a second `netd` or repeat DHCP.

The development-only `wmpat` checkerboard fixture is also omitted from the
application grid; its image remains available to development profiles.

For a standalone export:

```sh
python3 scripts/make_icons.py /tmp/causticos-icons
```


## How the ISO boots without a disk

```
build/causticos.iso
  /boot/kernel.elf              the kernel
  /boot/rootfs.csvi             the root volume, sparse
  /boot/limine/limine.conf      generated by scripts/mkiso.sh
  /boot/limine/*.sys,*.bin      the bootloader
  /EFI/BOOT/BOOTX64.EFI         the UEFI half
```

At boot:

1. Limine loads the kernel and the `rootfs.csvi` **module**, and reports where it
   put the module (a higher-half address in the direct map).
2. `ramvol.init()` finds the module by its `CSVI` magic and validates the header.
   If flag bit 1 is set, it inflates the raw-DEFLATE records into a bounded
   buffer using the kernel heap, checks their decoded checksum, then blits them
   into a zeroed `kvmap` window.
3. It registers the result as a `StorageDevice` named `ram0`, with
   `boot_prio = PRIO_LIVE_ROOT`.
4. `fat32.mount_thread` asks `storage.root_pick()` which device should back `/`.
   The live root outranks any disk, so a machine with an installed system does
   not accidentally boot from it.
5. The existing FAT32 driver mounts `ram0`. Nothing below this point knows the
   volume is RAM.

The volume is fully writable and **volatile**. The boot says so:

```
ramvol: module /boot/rootfs.csvi 3742504B
storage: registered ram0 (67584 sectors x 512B, prio 100)
ramvol: live root ready (ram0, 67584 sectors x 512B, volatile)
root: ram0 (live, volatile)
vfs: mounted /
boot: /init.cse launched pid=2
```

### Why the root volume is 33 MiB and 93% empty

Because FAT32 requires at least 65525 clusters to be FAT32 at all — the kernel
checks on mount, and is right to — the smallest legal root volume is 66581
sectors, about **32.5 MiB**, whatever it holds. Bigger clusters make a bigger
volume, not a smaller one, so there is no such thing as a small FAT32. The
default is 33 MiB: one megabyte over the floor.

The desktop profile's payload is about 2.2 MB, so 30 of those 33 MiB are empty.
That empty space costs nothing on the ISO — the CSVI container stores only
non-zero sectors — but it is **guest RAM at boot**, because the kernel expands
the volume into memory. It is the single largest allocation of the boot.

This is measured, not guessed. The default used to be 45 MiB, and on the
documented 64 MB machine the desktop came up with **684 KB free**: it booted,
looked right, and could not spawn anything bigger than that. `cat` worked and
`ls` did not, failing in the CSE loader with `cse: seg map fail i=3` — which
reads like a loader bug and is a machine out of memory. At 33 MiB the same
machine reports **12992 KB free** and runs everything on the image.

If the kernel cannot open, validate or start `/init.cse`, it replaces the logo
with a boot-error screen; the serial console retains the detailed cause.
When the live-root allocation fails, the screen says
`Not enough memory. Boot with more memory.`; serial retains the requested and
available byte counts.

If you want a genuinely small RAM footprint, the volume size is not the lever —
the filesystem is. The live root is FAT32 only because FAT32 is the filesystem
this kernel speaks, and it speaks it for real disks and USB sticks. A RAM root
in a format of its own would not owe FAT32's 32 MiB entry fee.

## The kernel command line

Baked into `limine.conf` at ISO build time. It replaced a compile-time switch,
which mattered because with a switch the kernel that ran the regression suite was
a *different binary* from the one that shipped.

| Word | Effect |
|---|---|
| *(nothing)* | mount the root, launch `/init.cse` |
| `smoke` | run the in-kernel smoke gauntlet + VFS self-test **instead of** `/init` |
| `selftest` | also run the FAT32 read/write gauntlet against the root. It writes, so it is opt-in |
| `root=<name>` | mount that named device (`ram0`, `ahci-p0`) rather than letting priority decide |
| `mount=<dev>:<path>` | also mount that device at that absolute path (`mount=ahci-p0:/d2`), after the root. A device that is missing after 5 s, not FAT32, or the root itself gets a `fat32: mount=...` line on serial and the boot goes on without it. `df` keeps describing the root |
| `initname=<name>` | the label `ps` gives the first process. `mkiso.sh` fills it from the profile's `init` line; without it, `init` |

## CSVI — the sparse container, v2

A 33 MiB root holding ~2.2 MiB of programs is 93% zeros, and ISO 9660 does not
compress. CSVI stores only sectors that carry data, as runs (extents) of them;
the record stream may also be raw-DEFLATE compressed. The desktop profile's
uncompressed container is about 2.3 MiB.

All fields little-endian.

**Header — 64 bytes at offset 0**

| Off | Size | Field | Notes |
|---:|---:|---|---|
| 0 | 4 | `magic` | `"CSVI"`, u32 `0x49565343` |
| 4 | 4 | `version` | 2 |
| 8 | 8 | `volume_bytes` | of the **expanded** volume; `== volume_sectors * sector_size` |
| 16 | 8 | `volume_sectors` | |
| 24 | 4 | `sector_size` | 512; v2 accepts nothing else |
| 28 | 4 | `flags` | bit 0 = payload is FAT32; bit 1 = raw-DEFLATE records; bits 2–31 reserved |
| 32 | 8 | `record_count` | sectors of data |
| 40 | 8 | `records_offset` | must be 64 in v2 |
| 48 | 4 | `checksum` | FNV-1a 32 over decoded (uncompressed) records |
| 52 | 4 | `extent_count` | runs of sectors |
| 56 | 8 | `reserved1` | 0 |

**Records — the decoded stream is the extents and then the data**

| Size | Content |
|---:|---|
| `extent_count * 16` | the extents: first `lba` (u64, 0-based in the expanded volume), `sectors` (u64) |
| `record_count * 512` | the sectors the extents name, in their order |

**Invariants**, checked by both the packer and the kernel:

- the decoded size is `extent_count * 16 + record_count * 512`: without bit 1 the
  file is `records_offset` plus that exactly; with it, raw DEFLATE consumes the
  rest of the module and expands to exactly that
- extents ascending, none overlapping, none empty, all inside the volume
- their sectors add up to `record_count`
- any sector no extent names is zero in the expanded volume — guaranteed by
  `kvmap(KV_DATA)` zeroing what it hands back, so the expander never clears

v1 tagged every sector with its LBA. Stored plain that costs 1.6%, but under
DEFLATE eight odd bytes every 512 break matches up: on the desktop image (36,000
sectors in 286 runs) 172 KB of a 7.2 MB module. It matters because a 128 MB
machine's bootloader, under UEFI, has room for a module of about 7.3 MB.

FNV-1a 32 rather than a cryptographic hash: four lines of Caustic, and it catches
the two things that actually happen to a file read off boot media — truncation
and garbling. Limine's `#blake2b` suffix on `module_path` is the answer if Secure
Boot ever matters.

```sh
python3 scripts/csvi.py info build/rootfs.csvi --runs   # verify every invariant
python3 scripts/csvi.py expand build/rootfs.csvi out.img
python3 scripts/csvi.py pack build/rootfs.img build/rootfs.csvi --compress
python3 scripts/mkroot.py --profile desktop --csvi build/rootfs.csvi --compress
bash scripts/mkiso.sh --compress --out build/causticos-compressed.iso
python3 scripts/fat32.py out.img ls
```

## Host tooling

| Script | Role |
|---|---|
| `scripts/fat32.py` | read, write and **format** FAT32; also a CLI (`ls`, `get`, `extract`, `info`) |
| `scripts/csvi.py` | pack, expand and validate CSVI containers |
| `scripts/mkroot.py` | resolve a profile into a volume image and a container |
| `scripts/mkiso.sh` | assemble the ISO, generate `limine.conf` |
| `scripts/qemu.sh` | build it and boot it |
| `scripts/libvirt.sh` | build it and boot it as a libvirt domain, from `causticos.libvirt.xml` |
| `scripts/rebuild.sh` | the build-before-boot policy both of those share |
| `scripts/verify.sh` | the regression sweep |
| `scripts/doctor.sh` | prerequisites |
| `scripts/usb.sh` | write to a removable device |

## Troubleshooting

**`fat32: no root volume after 5s (N storage devices, live root=0)`** — the
kernel found no candidate. `live root=0` means the CSVI module was not accepted;
the `ramvol:` or `csvi:` line just above says why.

**`csvi: checksum mismatch`** — the container is damaged. Rebuild the ISO; verify
the file on its own with `python3 scripts/csvi.py info`.

**`ramvol: kvmap failed for N bytes; free RAM is M bytes`** — the guest is too
small for the root volume. Boot with more memory or build a smaller profile.

**Boot stops after `boot: open /init.cse`** — the root mounted but `/init.cse` is
not on it. `caustic-mk run profiles` shows what the profile actually resolved to;
a profile with no `init` is rejected at build time.

**Serial output looks shredded under `--smp 2`** — a message composed from several
`serial.print` calls can interleave with another cpu's. The lock makes each
*call* atomic, not each *message*. Messages that matter use `serial.begin()` /
`serial.endln()` to hold the lock across the whole line; anything still built
from separate calls can still interleave.
