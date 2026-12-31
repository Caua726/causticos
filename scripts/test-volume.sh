#!/bin/bash
# test-volume.sh — the master volume and mute change what the converter plays.
#
# soundd multiplies every voice by the master volume when it mixes, so the
# claim can only be checked where the samples end up: QEMU's `wav` backend
# records what the guest's converter consumed, and this measures it.
#
# mastert (userspace/tests/mastert.cst) is a client that sets the volume the
# way the taskbar does — SREQ_MASTER, confirmed by the subscription's
# SEV_MASTER — and plays one tone per setting through the mixer, each at 0.30
# of full scale and each at its own frequency, so every setting has a bin of
# its own in the recording:
#
#   1000 Hz  volume 100            0.30      (100% changes no sample)
#   1500 Hz  volume  50            0.0375    (the cubic curve: 0.5^3)
#   2000 Hz  volume  75            0.1266    (0.75^3)
#   2500 Hz  volume  75, muted     silence   (mute, with the volume kept)
#   3000 Hz  volume 100            0.30      (unmuted, back to full)
#   3500 Hz  volume   0            silence   (turned all the way down)
#
# And the file: the disk starts with /var/sound saying "volume=42, muted", so
# soundd must start from it (not from /etc/sound) and mastert, which puts back
# what it found, leaves soundd writing it out again — read back from the disk
# after the guest is gone.
set -e
cd "$(cd "$(dirname "$0")/.." && pwd)"

source "$(dirname "$0")/portable.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-volume.XXXXXX")
WAV=$WORK/rec.wav
LOG=$WORK/serial.log
MON=$WORK/mon.sock
QPID=''
cleanup() {
    if [ -n "$QPID" ]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    rm -f "$MON"
    echo "volume: artifacts kept in $WORK"
}
trap cleanup EXIT

[ -f build/causticos.iso ] || { echo "build/causticos.iso missing"; exit 1; }
[ -f userspace/build/mastert.cse ] || { echo "mastert not built"; exit 1; }

ADD=(--add userspace/build/mastert.cse)
for f in 1000 1500 2000 2500 3000 3500; do
    "$PY" scripts/make-tone-wav.py "$WORK/t$f.wav" --freq "$f" --seconds 1 \
        --rate 48000 --channels 2 --amplitude 0.30 >/dev/null
    ADD+=(--add "$WORK/t$f.wav:/t$f.wav")
done
printf 'volume=42\nmute=1\n' > "$WORK/sound"
ADD+=(--add "$WORK/sound:/var/sound")

DISK=$WORK/root.img
"$PY" scripts/mkroot.py --profile shell --img "$DISK" -q "${ADD[@]}"

QEMU_DISK="$DISK"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18089}"
QEMU_WAV="$WAV"
# The live root outranks a disk; root= is what mounts this one (test-soundd.sh
# says why it has to be a disk: the host reads the result back out of it).
if [ -n "${ROOTED_ISO:-}" ]; then
    QEMU_ISO="$ROOTED_ISO"
else
    QEMU_ISO=$WORK/boot.iso
    bash scripts/mkiso.sh --cmdline "root=ahci-p0" --out "$QEMU_ISO" >/dev/null
fi
source scripts/qemu-args.sh

: > "$LOG"
qemu-system-x86_64 "${QEMU_ARGS[@]}" \
    -monitor "unix:$MON,server,nowait" \
    -serial stdio -display none > "$LOG" 2>&1 &
QPID=$!
mon() { qemu_hmp "$MON" "$1"; }
serial() { tr -d '\000' < "$LOG"; }

for _ in $(seq 1 600); do
    serial | grep -qE "shell: (soundd up|no soundd)" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
serial | grep -q "shell: soundd up" \
    || { echo "FAIL: the shell did not bring soundd up"; serial | grep -E "soundd|shell:" | tail -15; exit 1; }
serial | grep -q "soundd: volume 42, muted (from /var/sound)" \
    || { echo "FAIL: soundd did not start from /var/sound"; serial | grep "soundd:" | head -8; exit 1; }
echo "  ok   soundd started from /var/sound: volume 42, muted"

key_of() {
    case "$1" in
        [a-z0-9]) printf '%s' "$1" ;;
        ' ') printf 'spc' ;; '/') printf 'slash' ;; '.') printf 'dot' ;;
        *) echo "no key name for '$1'" >&2; exit 1 ;;
    esac
}
type_line() {
    local i K
    for (( i=0; i<${#1}; i++ )); do K=$(key_of "${1:$i:1}"); mon "sendkey $K"; done
    mon "sendkey ret"
}
type_line "mastert 100 0 /t1000.wav 50 0 /t1500.wav 75 0 /t2000.wav 75 1 /t2500.wav 100 0 /t3000.wav 0 0 /t3500.wav"

for _ in $(seq 1 300); do
    serial | grep -qE "^mastert: (ok|FAIL)" && break
    kill -0 $QPID 2>/dev/null || break
    sleep 0.1
done
serial | grep "^mastert:" | sed 's/^/  guest: /'
serial | grep -q "^mastert: ok" || { echo "FAIL: mastert did not finish"; exit 1; }
# mastert put back 42/muted; soundd writes the file once the value holds still.
for _ in $(seq 1 50); do
    serial | grep -q "soundd: kept volume 42, muted in /var/sound" && break
    sleep 0.1
done
mon "quit"
for _ in $(seq 1 50); do kill -0 $QPID 2>/dev/null || break; sleep 0.1; done
kill -9 $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true
QPID=''

"$PY" scripts/fat32.py "$DISK" get /var/sound "$WORK/sound.out" >/dev/null
if [ "$(cat "$WORK/sound.out")" != "$(printf 'volume=42\nmute=1')" ]; then
    echo "FAIL: /var/sound after the run is:"; cat "$WORK/sound.out"; exit 1
fi
echo "  ok   soundd wrote /var/sound back: $(tr '\n' ' ' < "$WORK/sound.out")"
[ -f "$WAV" ] || { echo "FAIL: qemu wrote no wav"; exit 1; }

"$PY" - "$WAV" <<'PY'
import math, struct, sys
d = open(sys.argv[1], 'rb').read()
rate = struct.unpack_from('<I', d, 24)[0]
ch = struct.unpack_from('<H', d, 22)[0]
body = d[44:]
n = len(body) // (2 * ch)
x = [struct.unpack_from('<h', body, i * 2 * ch)[0] / 32768.0 for i in range(n)]

def goertzel(seg, freq):
    N = len(seg)
    k = int(0.5 + N * freq / rate)
    w = 2.0 * math.pi * k / N
    coeff = 2.0 * math.cos(w)
    s1 = s2 = 0.0
    for v in seg:
        s0 = v + coeff * s1 - s2
        s2, s1 = s1, s0
    return math.sqrt(max(s1 * s1 + s2 * s2 - coeff * s1 * s2, 0.0)) / (N / 2.0)

# Only where something played: the rest of the file is the guest booting.
first = next((i for i, v in enumerate(x) if abs(v) >= 0.01), None)
if first is None:
    print("FAIL: the recording is silence"); sys.exit(1)
x = x[first:]
WIN = int(rate * 0.2)
def best(freq):
    return max(goertzel(x[i:i + WIN], freq) for i in range(0, len(x) - WIN, WIN // 4))

want = [(1000, 0.30, "volume 100"), (1500, 0.30 * 0.125, "volume 50"),
        (2000, 0.30 * 0.421875, "volume 75"), (2500, 0.0, "volume 75, muted"),
        (3000, 0.30, "volume 100 again"), (3500, 0.0, "volume 0")]
fails = 0
for f, w, what in want:
    got = best(f)
    if w == 0.0:
        ok = got < 0.004
        exp = "silence"
    else:
        ok = abs(got - w) <= 0.12 * w
        exp = f"{w:.4f}"
    print(f"  {'ok  ' if ok else 'FAIL'} {f:4d} Hz, {what:17s}: {got:.4f} (want {exp})")
    fails += 0 if ok else 1
sys.exit(1 if fails else 0)
PY

echo "=== volume: PASS ==="
