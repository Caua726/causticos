#!/usr/bin/env bash
# test-snap-desk.sh — a window snapped to half the screen does not stop the
# living background on the other half.
#
# The WM tells the backdrop "covered" (draw nothing) when a window hides the
# whole desktop. It used to go by the maximised flag alone, which a snap to
# half the screen sets too: the background froze, its last frame left on the
# free half. This maximises a terminal (Super+=), drags it by its title bar to
# the left edge (a snap), and takes two screendumps of the right half 1.5 s
# apart: the background is animated, so they must differ. A second terminal
# maximised over everything must, the other way round, stop it (the screen
# then does not change while nothing else does).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-snapdesk.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    echo "snap-desk: artifacts kept in $WORK"
}
trap cleanup EXIT

"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" -q
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$WORK/boot.iso" >/dev/null
QEMU_ISO="$WORK/boot.iso"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18994}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

"$PY" - "$WORK" <<'PY'
import hashlib, json, socket, sys, time
work = sys.argv[1]
def serial():
    with open(work + '/serial.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')
def n(prefix): return sum(1 for l in serial().splitlines() if l.startswith(prefix))
def wait_for(prefix, count, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if n(prefix) >= count: return
        time.sleep(.1)
    print(f'FAIL: no "{prefix}" #{count}'); sys.exit(1)
wait_for('wm: ready', 1, 120)
time.sleep(3)
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(30)
s.connect(work + '/qmp.sock'); f = s.makefile('rb'); json.loads(f.readline())
def qmp(cmd, args=None):
    p = {'execute': cmd}
    if args is not None: p['arguments'] = args
    s.sendall((json.dumps(p) + '\n').encode())
    while True:
        m = json.loads(f.readline())
        if 'error' in m: raise RuntimeError(m['error'])
        if 'return' in m: return m['return']
def keys(*codes, hold=60):
    qmp('send-key', {'keys': [{'type': 'qcode', 'data': c} for c in codes], 'hold-time': hold}); time.sleep(.2)
def pointer(x, y, down=None):
    ev = [{'type': 'abs', 'data': {'axis': 'x', 'value': round(x * 32767 / 1280)}},
          {'type': 'abs', 'data': {'axis': 'y', 'value': round(y * 32767 / 720)}}]
    if down is not None: ev.append({'type': 'btn', 'data': {'down': down, 'button': 'left'}})
    qmp('input-send-event', {'events': ev}); time.sleep(.12)
def region(tag, x0, y0, x1, y1):
    path = f'{work}/{tag}.ppm'
    qmp('screendump', {'filename': path})
    data = open(path, 'rb').read()
    parts, pos = [], 0
    while len(parts) < 4:
        while data[pos:pos+1].isspace(): pos += 1
        st = pos
        while not data[pos:pos+1].isspace(): pos += 1
        parts.append(data[st:pos])
    pos += 1; w = int(parts[1])
    h = hashlib.sha256()
    for y in range(y0, y1):
        h.update(data[pos + (y * w + x0) * 3: pos + (y * w + x1) * 3])
    return h.hexdigest()
qmp('qmp_capabilities')
keys('esc'); time.sleep(1)
r = n('wterm: ready'); keys('meta_l', 'ret'); wait_for('wterm: ready', r + 1, 60); time.sleep(1)
keys('meta_l', 'equal'); time.sleep(1.5)
# Drag by the title bar to the left edge: a snap to the left half.
pointer(640, 14); pointer(640, 14, True)
for x in (560, 420, 260, 120, 40, 4):
    pointer(x, 300)
pointer(4, 300, False); time.sleep(2)
pointer(640, 700)          # off the right half
a = region('right1', 700, 120, 1240, 600); time.sleep(1.5)
b = region('right2', 700, 120, 1240, 600)
if a == b:
    print('FAIL: the right half did not change in 1.5 s with a window snapped to the left — the background stopped')
    sys.exit(1)
print('  ok   snapped to the left half: the background on the right keeps moving')
# A second terminal maximised over everything: nothing of the desktop shows,
# and the backdrop is told so (it draws nothing).
r = n('wterm: ready'); keys('meta_l', 'ret'); wait_for('wterm: ready', r + 1, 60); time.sleep(1)
keys('meta_l', 'equal'); time.sleep(2)
pointer(640, 700)
c = region('full1', 700, 120, 1240, 600); time.sleep(1.5)
d = region('full2', 700, 120, 1240, 600)
if c != d:
    print('FAIL: a maximised window covers the desktop, yet the screen under it kept changing')
    sys.exit(1)
print('  ok   a maximised window over everything: the screen holds still')
try: qmp('quit')
except Exception: pass
PY
echo "=== snap-desk: PASS (a snapped window leaves the background alive; a maximised one stops it) ==="
