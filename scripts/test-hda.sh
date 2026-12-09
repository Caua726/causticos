#!/bin/bash
# test-hda.sh — Intel HD Audio, on the device QEMU emulates.
#
# The default machine boots virtio-sound, so nothing else in the tree ever
# reaches kernel/drivers/hda.cst. This boots the same kernel with `intel-hda`
# instead, twice:
#
#   - under the smoke command line, for the kernel's own audio_smoke: the clock
#     of each stream against the stopwatch, the grab handover, capture;
#   - through scripts/test-audio.sh, which plays a tone at the prompt and measures
#     what QEMU's wav backend recorded. The test is that script, on this device.
#
# This says what QEMU's codec does, and QEMU's codec is an easy one: every amp
# starts open, no snoop, no FIFO errors. See the plan in docs/superpowers/plans.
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

for _ in $(seq 1 400); do
    tr -d '\000' < "$LOG" | grep -qE "audio_smoke: (PASS|FAIL|no streams)" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
cleanup
trap - EXIT

tr -d '\000' < "$LOG" | grep -E "^(hda:|audio: stream|audio_smoke:|  FAIL )" || true
if ! tr -d '\000' < "$LOG" | grep -q "hda: codec 0 vendor="; then
    echo "FAIL: no codec answered (log: $LOG)"
    exit 1
fi

# A codec that never answers is a deadline and a message, and the boot goes on.
if ! tr -d '\000' < "$LOG" | grep -q "bad-address probe .* got no answer"; then
    echo "FAIL: the verb to an absent codec did not time out (log: $LOG)"
    exit 1
fi

if ! tr -d '\000' < "$LOG" | grep -q "audio_smoke: PASS"; then
    echo "FAIL: audio_smoke did not pass (log: $LOG)"
    exit 1
fi

# QEMU's hda codec fetches into a buffer of its own (8192 bytes, 2048 frames) ahead
# of the voice, and throws that away when the stream stops. aplay closes once the
# period interrupts say the last frame was fetched, so the end of the tone can be
# in there: up to that much of the tail is not played, and every frame before it
# has to be exact. Measured: 350 to 420 frames missing of 96000.
QEMU_SND_DEVICE=hda PCM_TAIL_SLACK=2048 bash scripts/test-audio.sh

echo "=== hda: PASS ==="
