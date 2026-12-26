#!/bin/bash
# test-audio.sh — play a tone in the guest and MEASURE what came out.
#
# Every other test in this tree can check its own answer: a checksum matches,
# a certificate verifies, a frame arrives. Audio cannot. A driver that
# programs the wrong sample rate, points the engine at the wrong page, or
# never gets a period interrupt reads back perfectly from every register and
# produces silence, noise, or a tone at twice the pitch — and nothing inside
# the guest can tell the difference, because from in there the samples left
# correctly.
#
# So the check is on the outside. QEMU's `wav` audio backend writes every
# sample the guest's converter consumed into a file on the host, and
# scripts/check-wav.py measures its frequency, its amplitude, its duration and
# whether it has gaps. The guest plays a tone the host generated, so the host
# knows exactly what the answer should be.
#
# That is the whole reason this is worth the trouble: without it, "audio
# works" would mean "it did not crash".
#
#   scripts/test-audio.sh
set -e
cd "$(cd "$(dirname "$0")/.." && pwd)"

source "$(dirname "$0")/portable.sh"

FREQ=1000
SECONDS_OF_TONE=2
WAV=${TMPDIR:-/tmp}/causticos-audio.wav
TONE=build/tone.wav

[ -f build/causticos.iso ] || { echo "build/causticos.iso missing"; exit 1; }
[ -f userspace/build/aplay.cse ] || { echo "aplay not built"; exit 1; }

"$PY" scripts/make-tone-wav.py "$TONE" --freq "$FREQ" \
    --seconds "$SECONDS_OF_TONE" --rate 48000 --channels 2

# Its own image, so this test can run beside the others rather than
# fighting them for build/disk.img.
DISK=build/disk-audio.img
"$PY" scripts/mkroot.py --profile shell --add "$TONE:/tone.wav" --img "$DISK" -q

MON=${TMPDIR:-/tmp}/causticos-audio-mon.$$
LOG=${TMPDIR:-/tmp}/causticos-audio.log
rm -f "$WAV"
QEMU_DISK="$DISK"
QEMU_KVM=1
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18085}"
QEMU_WAV="$WAV"
# The live root inside the ISO outranks an attached disk (prio 100 vs 10), so a
# seeded disk alone is never mounted — the kernel boots the ISO's own desktop
# root and every check here looks at the wrong system. root= on the command line
# is what says "mount THIS one", and it is why the disk is still a disk: the
# host reads results back out of it after the boot, which a volatile RAM root
# cannot offer.
# ROOTED_ISO lets a caller hand us one that is already built: test-userspace.sh
# builds one for every test it runs at once, rather than each of them building
# the same ISO again.
if [ -n "${ROOTED_ISO:-}" ]; then
    QEMU_ISO="$ROOTED_ISO"
else
    QEMU_ISO=build/test-audio.iso
    bash scripts/mkiso.sh --cmdline "root=ahci-p0" --out "$QEMU_ISO" >/dev/null
fi
source scripts/qemu-args.sh

: > "$LOG"
qemu-system-x86_64 "${QEMU_ARGS[@]}" \
    -monitor "unix:$MON,server,nowait" \
    -serial stdio -display none > "$LOG" 2>&1 &
QPID=$!

mon() { printf '%s\n' "$1" | socat - "unix-connect:$MON" >/dev/null 2>&1 || true; }
cleanup() {
    kill -9 $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true
    rm -f "$MON"
}
trap cleanup EXIT

for _ in $(seq 1 400); do
    tr -d '\000' < "$LOG" | grep -q "shell: ready" && break
    tr -d '\000' < "$LOG" | grep -q "shell: netd up" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done

key_of() {
    case "$1" in
        [a-z0-9]) printf '%s' "$1" ;;
        ' ') printf 'spc' ;;
        '-') printf 'minus' ;;
        '/') printf 'slash' ;;
        '.') printf 'dot' ;;
        *)  echo "no key name for '$1'" >&2; exit 1 ;;
    esac
}

type_line() {
    echo "typing: $1"
    local i K
    for (( i=0; i<${#1}; i++ )); do
        K=$(key_of "${1:$i:1}")
        mon "sendkey $K"
    done
    mon "sendkey ret"
}

# Typed at the real prompt, like a person would. That also covers the shell
# handing a fresh device fd to a child, which no in-guest self-test reaches —
# and granting it the converter, which takes `hw` (bugs.md N127).
type_line "hw audio aplay --direct /tone.wav"

DONE=0
for _ in $(seq 1 400); do
    # The outcomes, not any line at all: (played|.*) matches everything.
    if tr -d '\000' < "$LOG" | grep -qE "^aplay: played |^aplay: [a-z].*(failed|cannot|not |no )"; then
        DONE=1; break
    fi
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done

APLAY_LINE=$(tr -d '\000' < "$LOG" | grep -E "^aplay:" | head -2 || true)
echo "guest said: ${APLAY_LINE:-<nothing>}"
if [ "$DONE" != 1 ]; then
    echo "FAIL: aplay never reported finishing (log: $LOG)"
    tr -d '\000' < "$LOG" | tail -25
    exit 1
fi
if ! echo "$APLAY_LINE" | grep -q "played"; then
    echo "FAIL: aplay refused to play the file"
    exit 1
fi

# Quit through the monitor rather than killing qemu: the wav backend patches
# the RIFF length field on a clean exit, and while check-wav.py copes with a
# zero there, a file written properly is one less thing to explain.
mon "quit"
for _ in $(seq 1 50); do
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
kill -9 $QPID 2>/dev/null || true
wait $QPID 2>/dev/null || true

[ -f "$WAV" ] || { echo "FAIL: qemu wrote no wav file"; exit 1; }
echo "recorded: $(stat -c%s "$WAV") bytes"

# The tolerance on frequency is tight — 20 Hz on 1000 — because every way this
# can go wrong moves the pitch by a factor, not by a percent.
"$PY" scripts/check-wav.py "$WAV" \
    --freq "$FREQ" --seconds "$SECONDS_OF_TONE" --rate 48000 \
    --tolerance-hz 20 --min-amplitude 0.2 --max-gap-ms 30

# Direct PCM must reach the DAC in full, including the first in-flight-period
# boundary. Pitch/length tolerances alone hid a silently discarded period.
#
# PCM_TAIL_SLACK frames may be missing from the very end, and none from anywhere
# else. It is for a device that fetches ahead of its converter and drops what it
# fetched when stopped: test-hda.sh says why that is QEMU's intel-hda.
"$PY" - "$TONE" "$WAV" "${PCM_TAIL_SLACK:-0}" <<'PY'
import runpy
import sys
read_wav = runpy.run_path("scripts/check-wav.py")["read_wav"]
source_rate, source_channels, source_bits, expected = read_wav(sys.argv[1])
rate, channels, bits, recorded = read_wav(sys.argv[2])
slack = int(sys.argv[3])
if (rate, channels, bits) != (source_rate, source_channels, source_bits):
    sys.exit("FAIL: direct PCM format changed")
for channel, source in enumerate(expected):
    source_first = next(i for i, value in enumerate(source) if value != 0)
    captured = recorded[channel]
    heard_first = next((i for i, value in enumerate(captured) if value != 0), None)
    if heard_first is None or heard_first < source_first:
        sys.exit(f"FAIL: channel {channel} has no complete source onset")
    start = heard_first - source_first
    heard = captured[start:start + len(source)]
    mismatch = next((i for i, (a, b) in enumerate(zip(heard, source)) if a != b),
                    min(len(heard), len(source)))
    if mismatch < len(source) - slack:
        sys.exit(f"FAIL: channel {channel} PCM differs at source frame {mismatch}")
    print(f"  ok   channel {channel} the first {mismatch} of {len(source)} source frames "
          f"reached the DAC exactly")
PY

echo "=== audio: PASS ==="
