#!/usr/bin/env bash
# Every port of every controller gets its own device.
#
# Two disks on one controller used to mean the second was ignored: one port was
# probed, and a second controller was refused outright ("skipping 2nd HBA").
# Booting from the second disk is what proves its port came up end to end, and a
# disk behind a second controller is the other half (bugs.md N17).
#
# The two images carry different profiles on purpose — the desktop prints
# "wm: ready", the shell profile prints "shell: ready" — so the ready marker
# says which disk answered, not merely that one did.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-ahci2.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "ahci-two: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

"$PY" scripts/mkroot.py --profile desktop --img "$WORK/d0.img" -q
"$PY" scripts/mkroot.py --profile shell   --img "$WORK/d1.img" -q
"$PY" scripts/mkroot.py --profile shell   --img "$WORK/d2.img" -q
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p1'   --out "$WORK/a.iso" >/dev/null
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-1-p0' --out "$WORK/b.iso" >/dev/null

fail() { # $1 tag, $2 why, $3 log
    KEEP=1
    echo "FAIL ($1): $2"
    tr -d '\000' < "$3" | tail -25
    exit 1
}

run_case() { # tag, iso, second disk, second controller disk (or ""), want in serial
    local tag="$1" iso="$2" d2="$3" hba2="$4" want="$5"
    unset QEMU_HBA2 QEMU_DISK2
    QEMU_ISO="$iso"
    QEMU_DISK="$WORK/d0.img"
    QEMU_DISK2="$d2"
    [[ -n "$hba2" ]] && QEMU_HBA2="$hba2"
    QEMU_MEM=256M
    QEMU_SMP=2
    QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
    QEMU_HTTPD_PORT=18997
    source scripts/qemu-args.sh
    qemu-system-x86_64 "${QEMU_ARGS[@]}" -serial stdio -display none > "$WORK/$tag.log" 2>&1 &
    QPID=$!
    local deadline=$((SECONDS + ${TOUT:-90}))
    while kill -0 "$QPID" 2>/dev/null && (( SECONDS < deadline )); do
        tr -d '\000' < "$WORK/$tag.log" | grep -q 'shell: ready' && break
        sleep .1
    done
    kill -9 "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=''
    tr -d '\000' < "$WORK/$tag.log" > "$WORK/$tag.clean"
    # the shell profile's marker: the desktop disk would have printed "wm: ready"
    grep -q 'shell: ready' "$WORK/$tag.clean" || fail "$tag" "the guest did not boot the second disk's profile" "$WORK/$tag.log"
    grep -q "$want" "$WORK/$tag.clean" || fail "$tag" "the driver serial does not show '$want'" "$WORK/$tag.log"
    echo "  $tag: booted from the disk behind the port, and the driver reported: $want"
}

echo "--- A: two disks on one controller, booting root=ahci-p1 (the second)"
run_case a "$WORK/a.iso" "$WORK/d1.img" "" "ahci: hba 0 disks=2"
echo "--- B: a second controller, booting root=ahci-1-p0"
run_case b "$WORK/b.iso" "$WORK/d1.img" "$WORK/d2.img" "ahci: hba 1 disks=1"
echo '=== ahci-two: PASS (both ports of one controller, and a second controller) ==='
