#!/usr/bin/env bash
source "$(dirname "$0")/portable.sh"
# mkiso.sh — assemble build/causticos.iso: kernel + bootloader + the live root.
#
# The ISO is self-contained. It carries the root volume as a Limine module (a
# CSVI sparse container), so booting it needs no disk at all — which is the
# whole point of the reform this belongs to. Passing --no-live leaves the module
# out, which is how the disk-boot path stays regression-tested.
#
# Invoked from the Causticfile:  caustic-mk run iso -- [--profile P] [--no-live] [--compress]
set -euo pipefail

cd "$(dirname "$0")/.."

PROFILE="${COS_PROFILE:-desktop}"
LIVE=1
LIMINE_DIR="${LIMINE_DIR:-/usr/share/limine}"
OUT="build/causticos.iso"
CMDLINE=""
ROOT_ARGS=()
INIT_OVERRIDE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --profile) PROFILE="$2"; shift 2 ;;
        --profile=*) PROFILE="${1#*=}"; shift ;;
        --no-live) LIVE=0; shift ;;
        --out) OUT="$2"; shift 2 ;;
        --cmdline) CMDLINE="$2"; shift 2 ;;
        --resolution) RESOLUTION="$2"; shift 2 ;;
        # Passed straight to mkroot: "this profile, but /init is that, and these
        # files are on it". A test harness wants a whole system with itself as
        # init, which is one ISO rather than a disk to attach — and since the
        # live root outranks a disk, attaching one would not even be read.
        # The live root may use raw DEFLATE; mkroot owns the CSVI packing path.
        --init) ROOT_ARGS+=(--init "$2"); INIT_OVERRIDE="$2"; shift 2 ;;
        --add) ROOT_ARGS+=(--add "$2"); shift 2 ;;
        --size) ROOT_ARGS+=(--size "$2"); shift 2 ;;
        --compress) ROOT_ARGS+=(--compress); shift ;;
        *) echo "mkiso: unknown option '$1'" >&2; exit 1 ;;
    esac
done

[ -f build/kernel.elf ] || { echo "mkiso: build/kernel.elf missing — run 'caustic-mk build kernel'" >&2; exit 1; }

# The label ps gives the first process (bugs.md N131). It travels on the boot
# command line, which is where every other boot-time parameter lives, instead of
# a file on the root: the kernel does not read userspace configuration. The name
# is the profile's own `init` line, resolved through its includes — the same
# resolution the root build does, so the two cannot drift.
INIT_PRINT=(--profile "$PROFILE" --print-init)
if [ -n "$INIT_OVERRIDE" ]; then INIT_PRINT+=(--init "$INIT_OVERRIDE"); fi
INITNAME="$("$PY" scripts/mkroot.py "${INIT_PRINT[@]}")"
if [ -n "$INITNAME" ]; then
    CMDLINE="${CMDLINE:+$CMDLINE }initname=$INITNAME"
fi
# The symbol table comes from the map the same link wrote. One older than the
# kernel describes a different kernel; the kernel would refuse it at boot, but a
# build that ships it has already gone wrong, so say so here.
[ -f build/kernel.elf.map ] || { echo "mkiso: build/kernel.elf.map missing — run 'caustic-mk build kernel'" >&2; exit 1; }
if [ "$(( $(stat -c %Y build/kernel.elf) - $(stat -c %Y build/kernel.elf.map) ))" -gt 5 ]; then
    echo "mkiso: build/kernel.elf.map is older than build/kernel.elf — run 'caustic-mk build kernel --force'" >&2
    exit 1
fi

for f in limine-bios.sys limine-bios-cd.bin limine-uefi-cd.bin BOOTX64.EFI; do
    [ -f "$LIMINE_DIR/$f" ] || { echo "mkiso: $LIMINE_DIR/$f missing — install limine, or set LIMINE_DIR" >&2; exit 1; }
done

# Staged in a directory of its own rather than a fixed build/iso: several ISOs
# are built at once (test scripts, hand runs), and with one shared directory a
# build deleted the other's files under xorriso.
STAGE=$(mktemp -d build/iso.XXXXXX)
trap 'rm -rf "$STAGE" "$STAGE.err"' EXIT
mkdir -p "$STAGE/boot/limine" "$STAGE/EFI/BOOT" "$(dirname "$OUT")"
cp build/kernel.elf "$STAGE/boot/"
# Every function's name, for the panic path's backtrace (scripts/mksym.py).
"$PY" scripts/mksym.py build/kernel.elf.map "$STAGE/boot/kernel.sym"
cp "$LIMINE_DIR/limine-bios.sys"     "$STAGE/boot/limine/"
cp "$LIMINE_DIR/limine-bios-cd.bin"  "$STAGE/boot/limine/"
cp "$LIMINE_DIR/limine-uefi-cd.bin"  "$STAGE/boot/limine/"
cp "$LIMINE_DIR/BOOTX64.EFI"         "$STAGE/EFI/BOOT/"

# The live root. Built fresh here rather than reused: the ISO and the root it
# carries have to describe the same system, and a stale container is the kind of
# mismatch that costs an hour to notice.
# What the installer (userspace/apps/instalar) puts on a disk besides the tree
# itself: the kernel, its symbols, Limine's EFI and BIOS loaders, and Limine's
# BIOS boot code for a hard disk (scripts/limine-hdd.py: packaged Limine keeps
# it inside the `limine` program, which causticos does not have). And the disk's
# limine.conf: this one's, without the live root and with the root named by the
# partition GUID the installer gives it, which it writes over @ROOT_UUID@.
INSTALL_DIR="$STAGE.install"
mkdir -p "$INSTALL_DIR"
trap 'rm -rf "$STAGE" "$STAGE.err" "$INSTALL_DIR"' EXIT
"$PY" scripts/limine-hdd.py "$INSTALL_DIR/limine-bios-hdd.bin"
DISK_CMDLINE="${CMDLINE:+$CMDLINE }root=uuid:@ROOT_UUID@"
{
    echo "# Written by the causticos installer, from scripts/mkiso.sh."
    echo "timeout: 0"
    echo "quiet: yes"
    echo ""
    echo "/causticos"
    echo "    protocol: limine"
    echo "    kernel_path: boot():/boot/kernel.elf"
    echo "    # Function names for the panic screen's backtrace (scripts/mksym.py)."
    echo "    module_path: boot():/boot/kernel.sym"
    echo "    # The root: the partition this file is on, by its GUID."
    echo "    cmdline: $DISK_CMDLINE"
    echo "    resolution: ${RESOLUTION:-1280x720x32}"
} > "$INSTALL_DIR/limine.conf.disk"

MODULE_LINE=""
if [ "$LIVE" = 1 ]; then
    "$PY" scripts/mkroot.py --profile "$PROFILE" \
        ${ROOT_ARGS[@]+"${ROOT_ARGS[@]}"} \
        --add "build/kernel.elf:/boot/kernel.elf" \
        --add "$STAGE/boot/kernel.sym:/boot/kernel.sym" \
        --add "$LIMINE_DIR/limine-bios.sys:/boot/limine/limine-bios.sys" \
        --add "$LIMINE_DIR/BOOTX64.EFI:/boot/limine/BOOTX64.EFI" \
        --add "$INSTALL_DIR/limine-bios-hdd.bin:/boot/limine/limine-bios-hdd.bin" \
        --add "$INSTALL_DIR/limine.conf.disk:/boot/limine/limine.conf.disk" \
        --csvi "$STAGE/boot/rootfs.csvi" -q
    MODULE_LINE="    module_path: boot():/boot/rootfs.csvi"
fi

# limine.conf is generated, because whether the module line is present is a
# build-time choice (--no-live) and a checked-in file cannot express both.
{
    echo "# Generated by scripts/mkiso.sh — edit that, not this."
    echo "timeout: 0"
    echo "quiet: yes"
    echo ""
    echo "/causticos"
    echo "    protocol: limine"
    echo "    kernel_path: boot():/boot/kernel.elf"
    echo "    # Function names for the panic screen's backtrace (scripts/mksym.py)."
    echo "    module_path: boot():/boot/kernel.sym"
    if [ -n "$CMDLINE" ]; then
        # The kernel command line comes from HERE, not from QEMU's -append:
        # -append only reaches a kernel loaded with -kernel, and this one is
        # loaded by Limine off the ISO. Passing -append with a bootloader in the
        # picture silently does nothing, which is a bad way to find out.
        echo "    cmdline: $CMDLINE"
    fi
    if [ "$LIVE" = 1 ]; then
        echo "    # The live root: a CSVI sparse container the kernel expands into a"
        echo "    # RAM-backed FAT32 volume and mounts as \"/\". This is why the ISO"
        echo "    # boots the whole system with no disk attached."
        echo "$MODULE_LINE"
    fi
    # The resolution is a preference — fb.cst reads width/height/pitch/bpp back
    # from whatever Limine actually got.
    echo "    resolution: ${RESOLUTION:-1280x720x32}"
} > "$STAGE/boot/limine/limine.conf"

# Both tools talk on stderr on every run, so it is kept aside and shown only
# when one of them fails: thrown away, a full /tmp or a vanished file came out
# as an exit code (32) and nothing else.
if ! xorriso -as mkisofs \
    -b boot/limine/limine-bios-cd.bin -no-emul-boot \
    -boot-load-size 4 -boot-info-table \
    --efi-boot boot/limine/limine-uefi-cd.bin \
    -efi-boot-part --efi-boot-image --protective-msdos-label \
    "$STAGE" -o "$OUT" 2>"$STAGE.err"; then
    echo "mkiso: xorriso could not write $OUT:" >&2
    grep -E 'FAILURE|SORRY|FATAL|ABORT' "$STAGE.err" >&2 || tail -5 "$STAGE.err" >&2
    exit 1
fi

if ! limine bios-install "$OUT" 2>"$STAGE.err"; then
    echo "mkiso: limine bios-install failed on $OUT:" >&2
    tail -5 "$STAGE.err" >&2
    exit 1
fi

ISO_BYTES=$(stat -c%s "$OUT")
if [ "$LIVE" = 1 ]; then
    ROOT_BYTES=$(stat -c%s "$STAGE/boot/rootfs.csvi")
    LC_ALL=C printf 'iso: %s  %s bytes (%.1f MiB) — live, profile %s (root %s bytes)%s\n' \
        "$OUT" "$ISO_BYTES" "$(echo "$ISO_BYTES/1048576" | bc -l)" "$PROFILE" "$ROOT_BYTES" "${CMDLINE:+, cmdline \"$CMDLINE\"}"
else
    LC_ALL=C printf 'iso: %s  %s bytes (%.1f MiB) — NO live root (--no-live): needs a disk to boot%s\n' \
        "$OUT" "$ISO_BYTES" "$(echo "$ISO_BYTES/1048576" | bc -l)" "${CMDLINE:+, cmdline \"$CMDLINE\"}"
fi
