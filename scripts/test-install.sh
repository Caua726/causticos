#!/usr/bin/env bash
# The installer, end to end: from the live ISO onto an empty disk, then the
# machine started from that disk alone — no CD — by BIOS and by UEFI, with
# what one boot writes to /var there on the next.
#
#   A  live ISO + an empty 256 MiB disk: /init is tests/instalt, which runs
#      `instalar --disk ahci-p0 --yes ...` — the code the installer's window
#      runs — and powers off.
#   (the disk is checked from the host: sgdisk -v, fsck.fat -n, when present)
#   B  the disk alone, BIOS (SeaBIOS → Limine's boot sector and stage 2 →
#      limine.conf → the kernel, root=uuid:): /var/bootcount becomes 1
#   C  the disk alone, UEFI (OVMF → /EFI/BOOT/BOOTX64.EFI): 2
#   D  the disk alone, BIOS again: 3
# The count is the proof that /var persists: each boot reads what the last
# one wrote.
#
# The same tree is installed as on a real machine — the desktop profile — and
# only /init differs, so nothing needs a person at the keyboard. Measured: the
# four boots take about 11 s under KVM, 15 s under TCG.
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK="${WORK:-build/test-install}"
TOUT="${TOUT:-90}"
mkdir -p "$WORK"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null; wait "$QPID" 2>/dev/null; fi
}
trap cleanup EXIT

fail() { # why, log
    echo "  install: FAIL $1"
    [ -n "${2:-}" ] && { echo "    log: $2"; tr -d '\000' < "$2" | grep -aE 'INSTALT|instalar:|root:|panic|EXCEPTION|gpt:|fat32:' | tail -15 | sed 's/^/      /'; }
    exit 1
}

bash scripts/mkiso.sh --init instalt --out "$WORK/install.iso" >/dev/null || fail "mkiso"
# Sparse: the 256 MiB the guest sees cost only what the install writes.
rm -f "$WORK/disk.img"
truncate -s 256M "$WORK/disk.img"

boot() { # tag, iso|none, firmware, want...
    local tag="$1" iso="$2" fw="$3"; shift 3
    local log="$WORK/$tag.log"
    local args
    mapfile -t args < <(
        QEMU_ISO="$iso" QEMU_DISK="$WORK/disk.img" QEMU_MEM=256M QEMU_SMP=2 \
        QEMU_ACCEL="${QEMU_ACCEL:-tcg}" QEMU_FIRMWARE="$fw" QEMU_HTTPD_PORT=18996 \
        bash -c 'source scripts/qemu-args.sh; printf "%s\n" "${QEMU_ARGS[@]}"'
    )
    qemu-system-x86_64 "${args[@]}" -serial stdio -display none > "$log" 2>&1 &
    QPID=$!
    local deadline=$((SECONDS + TOUT))
    # instalt powers the machine off when it is done, and QEMU exits with it.
    while kill -0 "$QPID" 2>/dev/null && (( SECONDS < deadline )); do sleep .2; done
    kill -9 "$QPID" 2>/dev/null; wait "$QPID" 2>/dev/null; QPID=''
    local raw; raw="$(tr -d '\000' < "$log")"
    local hit; hit="$(grep -aE -m1 'INSTALT: FAIL|panic:|EXCEPTION|#GP|#PF|kernel halted' <<< "$raw")"
    [ -z "$hit" ] || fail "$tag: $hit" "$log"
    for w in "$@"; do
        [[ "$raw" == *"$w"* ]] || fail "$tag: missing '$w'" "$log"
    done
    [[ "$raw" == *"INSTALT: powering off"* ]] || fail "$tag: did not finish in ${TOUT}s" "$log"
    echo "  $tag: ok"
}

boot A-install "$WORK/install.iso" bios 'instalar: done ' 'INSTALT: installed'

if command -v sgdisk >/dev/null; then
    sgdisk -v "$WORK/disk.img" 2>&1 | grep -q 'No problems found' || fail "sgdisk -v finds the table wrong: $(sgdisk -v "$WORK/disk.img" 2>&1 | head -3)"
    echo "  table: sgdisk -v finds no problems"
fi
if command -v fsck.fat >/dev/null && command -v sgdisk >/dev/null; then
    read -r first last < <(sgdisk -i 1 "$WORK/disk.img" | awk '/First sector/{f=$3} /Last sector/{l=$3} END{print f, l}')
    dd if="$WORK/disk.img" of="$WORK/p1.img" bs=512 skip="$first" count=$((last - first + 1)) status=none
    out="$(fsck.fat -n "$WORK/p1.img" 2>&1)"; rc=$?
    rm -f "$WORK/p1.img"
    [ $rc -eq 0 ] || fail "fsck.fat -n: $(tail -3 <<< "$out")"
    echo "  root: fsck.fat -n finds no problems ($(tail -1 <<< "$out" | sed 's/^[^ ]* //'))"
fi

boot B-bios none bios 'root: ahci-p0p1 (disk, persistent)' 'INSTALT: disk boot 1 timezone=America/Sao_Paulo'
boot C-uefi none uefi 'root: ahci-p0p1 (disk, persistent)' 'INSTALT: disk boot 2 timezone=America/Sao_Paulo'
boot D-bios none bios 'INSTALT: disk boot 3 timezone=America/Sao_Paulo'
echo "=== install: PASS (installed from the live ISO; the disk alone boots by BIOS and UEFI, and /var persists) ==="
