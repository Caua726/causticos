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

# One smoke boot to the end of audio_smoke. The sound card is QEMU_SND_DEVICE and
# whatever arguments are passed here.
smoke_boot() {
    source scripts/qemu-args.sh
    : > "$LOG"
    qemu-system-x86_64 "${QEMU_ARGS[@]}" "$@" -serial stdio -display none > "$LOG" 2>&1 &
    QPID=$!
    trap 'kill -9 $QPID 2>/dev/null || true' EXIT
    for _ in $(seq 1 400); do
        tr -d '\000' < "$LOG" | grep -qE "audio_smoke: (PASS|FAIL|no streams)" && break
        kill -0 $QPID 2>/dev/null || break
        sleep 0.1
    done
    kill -9 $QPID 2>/dev/null || true
    wait $QPID 2>/dev/null || true
    trap - EXIT
    tr -d '\000' < "$LOG" | grep -E "^(hda:|vsnd: virtio|audio: stream|audio_smoke:|  FAIL )" || true
}

want() {
    if ! tr -d '\000' < "$LOG" | grep -q -- "$1"; then
        echo "FAIL: $2 (log: $LOG)"
        exit 1
    fi
}

echo "--- intel-hda alone"
QEMU_SND_DEVICE=hda smoke_boot
want "hda: codec 0 vendor=" "no codec answered"
# A codec that never answers is a deadline and a message, and the boot goes on.
want "bad-address probe .* got no answer" "the verb to an absent codec did not time out"
want "audio_smoke: PASS" "audio_smoke did not pass"

# The tone, measured from outside.
#
# QEMU's hda codec fetches into a buffer of its own (8192 bytes, 2048 frames) ahead
# of the voice, and throws that away when the stream stops. aplay closes once the
# period interrupts say the last frame was fetched, so the end of the tone can be
# in there: up to that much of the tail is not played, and every frame before it
# has to be exact. Measured: 350 to 420 frames missing of 96000.
echo "--- the tone"
QEMU_SND_DEVICE=hda PCM_TAIL_SLACK=2048 bash scripts/test-audio.sh

# audio.cst has room for 4 streams. These boots are virtio-sound with two more
# controllers beside it, so the machine has more of everything than the default.
echo "--- virtio-sound, a controller with a codec, a controller without"
QEMU_SND_DEVICE=virtio smoke_boot \
    -device intel-hda,id=hda0 -device hda-duplex,bus=hda0.0,audiodev=snd0 \
    -device intel-hda,id=hda1
want "no codecs found, no stream" "the empty controller did not say so"
want "audio: stream 3 = " "not all four streams registered"
want "audio_smoke: PASS" "audio_smoke did not pass with three cards"

echo "--- virtio-sound and two controllers with codecs: one stream too many"
QEMU_SND_DEVICE=virtio smoke_boot \
    -device intel-hda,id=hda0 -device hda-duplex,bus=hda0.0,audiodev=snd0 \
    -device intel-hda,id=hda1 -device hda-duplex,bus=hda1.0,audiodev=snd0
want "audio: stream 3 = " "the table did not fill"
want "audio: stream table full (4), no stream for " "the stream past the table went unsaid"
want "audio_smoke: PASS" "audio_smoke did not pass with a full table"

echo "=== hda: PASS ==="
