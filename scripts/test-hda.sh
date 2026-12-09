#!/bin/bash
# test-hda.sh — Intel HD Audio, on the device QEMU emulates.
#
# The default machine boots virtio-sound, so nothing else in the tree ever
# reaches kernel/drivers/hda.cst. This boots the same kernel with `intel-hda`
# instead, under the smoke command line.
#
#   scripts/test-hda.sh
set -e
cd "$(cd "$(dirname "$0")/.." && pwd)"

source "$(dirname "$0")/portable.sh"

[ -f build/causticos.iso ] || { echo "build/causticos.iso missing"; exit 1; }

LOG=/tmp/causticos-hda.log
QEMU_ISO=build/test-hda.iso
bash scripts/mkiso.sh --profile desktop --cmdline smoke --out "$QEMU_ISO" >/dev/null

QEMU_KVM=1
QEMU_SMP=2
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18086}"
QEMU_SND_DEVICE=hda
source scripts/qemu-args.sh

qemu-system-x86_64 "${QEMU_ARGS[@]}" -serial stdio -display none > "$LOG" 2>&1 &
QPID=$!
cleanup() { kill -9 $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true; }
trap cleanup EXIT

for _ in $(seq 1 300); do
    tr -d '\000' < "$LOG" | grep -qE "driver: phase 2 done|audio_smoke: (PASS|FAIL)" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
cleanup
trap - EXIT

tr -d '\000' < "$LOG" | grep -E "^(hda|spec: on_bind)" || true
if ! tr -d '\000' < "$LOG" | grep -q "hda: codec 0 vendor="; then
    echo "FAIL: no codec answered (log: $LOG)"
    exit 1
fi

# A codec that never answers is a deadline and a message, and the boot goes on.
if ! tr -d '\000' < "$LOG" | grep -q "bad-address probe .* got no answer"; then
    echo "FAIL: the verb to an absent codec did not time out (log: $LOG)"
    exit 1
fi

echo "=== hda: PASS ==="
