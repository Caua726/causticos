#!/bin/bash
# test-stream.sh — audio from the host machine, played in the guest as it arrives.
#
# This is where the two halves of the project meet. A WAV is served by a real
# HTTP server on this machine; the guest fetches it over TCP through the
# emulated NIC and feeds the samples to the converter WHILE the rest of the
# file is still on the wire. Nothing is downloaded first.
#
# The server pauses after a parsable header, then sends small blocks just
# above the source PCM rate. The player must prime before acquiring a running
# device, and then feed available PCM without reapplying its startup reserve.
# Short stalls are covered by that reserve, not by changing the gain.
#
# The captured waveform checks pitch, amplitude, duration and gaps. The native
# report must also have the exact source-frame count and zero underruns on
# this adequately paced source. The first audible quarter-second is compared
# with steady PCM so startup silence cannot mask a reduced initial level.
#
# It did not pass when it was written, and what it found was not in the audio
# path at all. The network delivered 82 KiB/s against the 94 that 48 kHz mono
# needs, and the packet capture showed why: three stalls of over a second in a
# six-second transfer — retransmission timeouts. Three bugs, in the order they
# had to be fixed:
#
#   netd blocked on a slow client, so the whole daemon stopped while a player
#   was playing. Nothing pumped the NIC, its ring overflowed, and the peer
#   found out by timing out. Fixed by delivering only what a client's channel
#   will take (SYS_CHAN_INFO) and leaving the rest in the TCP receive buffer.
#
#   Which then exposed that a reopening window was being held back by the
#   delayed-ACK timer. A delayed ACK is right for acknowledging data — the
#   peer is sending anyway — and wrong for a window update, where the peer has
#   STOPPED and is waiting on exactly that packet. 200 ms of delay handed the
#   connection to the sender's persist timer, which is measured in seconds.
#
#   And that exposed the last one: with delivery bounded, the EV_CLOSED from a
#   FIN could overtake data still queued behind it, and a client that hears
#   end-of-stream stops reading. Three seconds of audio arrived as two and a
#   half, correctly reported as a truncated body.
#
# 82 KiB/s to 7774. The stalls were never bandwidth.

set -e
cd "$(cd "$(dirname "$0")/.." && pwd)"

source "$(dirname "$0")/portable.sh"

FREQ=1000
SECS=3
PORT=17790
WAV=${TMPDIR:-/tmp}/causticos-stream.wav
LOG=${TMPDIR:-/tmp}/causticos-stream.log
SERVED=build/streamed.wav

[ -f build/causticos.iso ] || { echo "build/causticos.iso missing"; exit 1; }
[ -f userspace/build/aplay.cse ] || { echo "aplay not built"; exit 1; }

# Mono, which aplay widens to stereo on the way in — so the device still plays
# exactly the format it opened with, and the test covers that conversion too.
"$PY" scripts/make-tone-wav.py "$SERVED" --freq "$FREQ" --seconds "$SECS" \
    --rate 48000 --channels 1 --amplitude 0.50

# Its own image, so this test can run beside the others rather than
# fighting them for build/disk.img.
DISK=build/disk-stream.img
"$PY" scripts/mkroot.py --profile shell --img "$DISK" -q

# The server is on THIS machine. SLIRP presents the host as 10.0.2.2, which is
# the only address the guest can reach without a forward — and the point of the
# test is that the audio crosses a real socket, not a pipe.
"$PY" scripts/http-server.py "$PORT" 120 >${TMPDIR:-/tmp}/stream-server.log 2>&1 &
SRV=$!
sleep 0.4

MON=${TMPDIR:-/tmp}/causticos-stream-mon.$$
rm -f "$WAV"
QEMU_DISK="$DISK"
QEMU_KVM=1
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18089}"
QEMU_WAV="$WAV"
QEMU_PCAP="${QEMU_PCAP:-}"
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
    QEMU_ISO=build/test-stream.iso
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
    kill $SRV 2>/dev/null || true; wait $SRV 2>/dev/null || true
    rm -f "$MON"
}
trap cleanup EXIT

for _ in $(seq 1 600); do
    tr -d '\000' < "$LOG" | grep -q "netd: dhcp bound" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
tr -d '\000' < "$LOG" | grep -q "netd: dhcp bound" \
    || { echo "FAIL: the guest never got an address"; tr -d '\000' < "$LOG" | tail -10; exit 1; }

key_of() {
    case "$1" in
        [a-z0-9]) printf '%s' "$1" ;;
        ' ') printf 'spc' ;; '-') printf 'minus' ;;
        '/') printf 'slash' ;; '.') printf 'dot' ;;
        ':') printf 'shift-semicolon' ;;
        *) echo "no key name for '$1'" >&2; exit 1 ;;
    esac
}
type_line() {
    echo "typing: $1"
    local i K
    for (( i=0; i<${#1}; i++ )); do K=$(key_of "${1:$i:1}"); mon "sendkey $K"; done
    mon "sendkey ret"
}

type_line "hw audio aplay --direct http://10.0.2.2:$PORT/${STREAM_SRC:-stream-paced.wav}"

DONE=0
for _ in $(seq 1 900); do
    # Match the OUTCOMES, not "any line beginning with aplay:". The pattern
    # was (streamed|.*), which matches everything — including the "streaming"
    # line printed at the START — so the wait ended the moment playback began.
    if tr -d '\000' < "$LOG" | grep -qE "^aplay: (streamed|played) |^aplay: [a-z].*(failed|cannot|not |no )"; then
        DONE=1; break
    fi
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
echo "guest said:"
tr -d '\000' < "$LOG" | grep "^aplay:" | sed 's/^/  /'
tr -d '\000' < "$LOG" | grep -q "^aplay: streamed" \
    || { echo "FAIL: the stream did not play (log: $LOG)"
         tr -d '\000' < "$LOG" | tail -12; exit 1; }

# Widening mono preserves frames; DMA-period tail silence is not source PCM.
"$PY" - "$SERVED" "$LOG" <<'PY'
import re
import sys
import wave
with wave.open(sys.argv[1], "rb") as source:
    wanted = source.getnframes()
with open(sys.argv[2], "rb") as report:
    text = report.read().replace(b"\0", b"")
match = re.search(rb"^aplay: streamed ([0-9]+) frames", text, re.MULTILINE)
if match is None:
    sys.exit("FAIL: no completed source-frame counter")
got = int(match.group(1))
if got != wanted:
    sys.exit(f"FAIL: reported {got} source frames, WAV contains {wanted}")
xruns = sum(map(int, re.findall(rb"^aplay: ([0-9]+) underruns", text, re.MULTILINE)))
if xruns:
    sys.exit(f"FAIL: a sufficiently fast paced source incurred {xruns} underruns")
print(f"  ok   reported source frames match WAV: {got}")
PY

sleep 0.5
mon "quit"
for _ in $(seq 1 50); do kill -0 $QPID 2>/dev/null || break; sleep 0.1; done
kill -9 $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true

[ -f "$WAV" ] || { echo "FAIL: qemu wrote no wav"; exit 1; }

# The gap tolerance is the whole point. 30 ms is under three periods: a stall
# anywhere between the server's socket and the converter shows up here, and a
# guest that fetched the file first and played it afterwards would still have
# to have played it without holes.
"$PY" scripts/check-wav.py "$WAV" \
    --freq "$FREQ" --seconds "$SECS" --rate 48000 \
    --tolerance-hz 20 --min-amplitude 0.35 --max-gap-ms 30

# The first audible quarter-second must have the same level as steady PCM.
"$PY" - "$WAV" <<'PY'
import math
import runpy
import sys
parser = runpy.run_path("scripts/check-wav.py")
rate, _channels, _bits, signals = parser["read_wav"](sys.argv[1])
for channel, signal in enumerate(signals):
    onset = next((i for i, value in enumerate(signal) if value != 0), None)
    if onset is None:
        sys.exit(f"FAIL: channel {channel} is silent")
    first = signal[onset:onset + rate // 4]
    steady = signal[onset + rate // 2:onset + rate]
    rms_first = math.sqrt(sum(value * value for value in first) / len(first))
    rms_steady = math.sqrt(sum(value * value for value in steady) / len(steady))
    ratio = rms_first / rms_steady if rms_steady else 0
    if ratio < 0.95:
        sys.exit(f"FAIL: channel {channel} startup/steady RMS ratio {ratio:.3f}")
    print(f"  ok   channel {channel} startup/steady RMS ratio {ratio:.3f}")
PY

echo "=== stream: PASS ==="
