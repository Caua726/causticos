#!/usr/bin/env bash
# The clipboard and the primary selection in several formats (wmproto's "the
# selections").
#
# tests/selprobe opens two windows, started with the desktop by a `start` line
# in the user's WM config: one copies — the clipboard as text, a PNG, HTML and
# files, then the primary selection as text — and keeps the data, the other
# pastes each format and the WM hands it what the first answered, byte for
# byte. It also reads the owner's text the old way (MSG_CLIP_GET), sets the
# clipboard the old way (clip_set) and reads it back from the WM, is refused
# the data without the focus, and closes a window owning the primary to see it
# emptied. The probe checks everything itself and says so on the serial line.
#
# The text-only clipboard of the programs that predate this is
# scripts/test-clip-focus.sh, unchanged.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-clipformats.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "clip-formats: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

PROBE=userspace/build/selprobe.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build selprobe)"; exit 1; }
printf 'start selprobe.cse\n' > "$WORK/config.cst"
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" \
    --add "$PROBE:/selprobe.cse" --add "$WORK/config.cst:/var/wm/config.cst" -q
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null
fi

QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP=2
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18996}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

rc=0
"$PY" - "$WORK" "${TOUT:-120}" <<'PY' || rc=$?
import sys, time
work, tout = sys.argv[1], float(sys.argv[2])

def serial():
    with open(work + '/serial.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')

end = time.time() + tout
while time.time() < end:
    if 'selprobe: done' in serial():
        break
    time.sleep(.2)
out = [l for l in serial().splitlines() if l.startswith('selprobe: ') or l.startswith('wm: selection')]
print('\n'.join('  ' + l for l in out))
done = [l for l in out if l.startswith('selprobe: done')]
if not done:
    print('FAIL: the probe did not finish')
    print('\n'.join(serial().splitlines()[-25:]))
    sys.exit(1)
if not done[0].endswith('failed 0') or any(l.startswith('selprobe: FAIL') for l in out):
    sys.exit(1)
if not any(l.startswith('wm: selection: refused - not the focused window') for l in out):
    print('FAIL: the WM did not say it refused the window without the focus')
    sys.exit(1)
PY
if [[ "$rc" != 0 ]]; then
    KEEP=1
    exit 1
fi
echo '=== clip-formats: PASS (every format both ways, the primary apart, the old messages read and set it) ==='
