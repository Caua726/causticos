#!/usr/bin/env bash
# test-alpha.sh — a window with alpha is blended over what is behind it, and a
# window without is drawn as it always was.
#
# tests/alphaprobe opens a frameless window that asks for nothing new, every
# pixel 0x80C80000: its top byte must be ignored, the window opaque 0xC80000.
# An `a` typed in it opens a second window that asks for alpha and the scale
# (wmproto HELLO_ALPHA | HELLO_SCALE), maximised, in four upright bands of
# premultiplied red: clear, half, opaque, a quarter. The screen is dumped
# before the second window and after it; every pixel of the second window's
# rectangle must then be its colour plus what was there before times
# (256 - alpha) / 256 — what the compositor computes — the clear band exactly
# what was there, the first window included. The desktop is the flat colour
# (`wallpaper solid`), so nothing moves under it between the two dumps, and
# the scale is 2 (`scale 2`): the second window must be told so, with its
# alpha granted, and the first told nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-alpha.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "alpha: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

PROBE=userspace/build/alphaprobe.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build alphaprobe)"; exit 1; }
printf 'wallpaper solid\nscale 2\nstart alphaprobe.cse\n' > "$WORK/wm.cst"
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" -q \
    --add "$PROBE:/alphaprobe.cse" --add "$WORK/wm.cst:/var/wm/config.cst"
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null
fi
QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18993}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

"$PY" - "$WORK" "${TOUT:-120}" <<'PY'
import json, socket, sys, time
work, tout = sys.argv[1], float(sys.argv[2])
def serial():
    with open(work + '/serial.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')
def lines(prefix): return [l for l in serial().splitlines() if l.startswith(prefix)]
def last(prefix): return int(lines(prefix)[-1][len(prefix):])
def wait_for(prefix, count, seconds, why):
    end = time.time() + seconds
    while time.time() < end:
        if len(lines(prefix)) >= count: return
        time.sleep(.1)
    print(f'FAIL: {why} (no "{prefix}" #{count} within {seconds:.0f}s)')
    print('\n'.join(serial().splitlines()[-25:]))
    sys.exit(1)
def fail(why):
    print('FAIL: ' + why); sys.exit(1)

wait_for('wm: ready', 1, tout, 'the desktop did not come up')
wait_for('alphaprobe: opaque h=', 1, 60, 'the probe never showed its first window')
time.sleep(2)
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
def pointer(x, y):
    qmp('input-send-event', {'events': [
        {'type': 'abs', 'data': {'axis': 'x', 'value': round(x * 32767 / 1280)}},
        {'type': 'abs', 'data': {'axis': 'y', 'value': round(y * 32767 / 720)}}]})
    time.sleep(.15)
def shot(tag):
    path = f'{work}/{tag}.ppm'
    qmp('screendump', {'filename': path})
    data = open(path, 'rb').read()
    parts, pos = [], 0
    while len(parts) < 4:
        while data[pos:pos+1].isspace(): pos += 1
        st = pos
        while not data[pos:pos+1].isspace(): pos += 1
        parts.append(data[st:pos])
    pos += 1
    return int(parts[1]), int(parts[2]), data[pos:]
qmp('qmp_capabilities')

# The launcher the desktop opens with goes; the pointer goes to the bar's
# corner, out of every window and the comparison.
keys('esc'); time.sleep(1.5)
pointer(1279, 719); time.sleep(1.5)
W, H, before = shot('before')
px = lambda d, x, y: tuple(d[(y * W + x) * 3:(y * W + x) * 3 + 3])

ow, oh = last('alphaprobe: opaque w='), last('alphaprobe: opaque h=')
n_opaque = sum(1 for i in range(0, len(before), 3) if before[i:i+3] == b'\xc8\x00\x00')
if n_opaque != ow * oh:
    fail(f'the window without alpha should show {ow}x{oh} pixels of opaque c80000, shows {n_opaque}')
print(f'  ok   a window that did not ask for alpha is opaque: {ow}x{oh} pixels of c80000, its top byte ignored')

shown = len(lines('alphaprobe: alpha h='))
keys('a')
wait_for('alphaprobe: alpha h=', shown + 1, 30, 'the window with alpha never showed')
time.sleep(3)      # its opening tween, the maximise, the focus pulse at the edges: all over
pointer(1279, 719); time.sleep(.5)
_, _, after = shot('after')

if lines('alphaprobe: FAIL'): fail(lines('alphaprobe: FAIL')[0])
if not lines('alphaprobe: output scale='): fail('the window with alpha was never sent MSG_OUTPUT')
if last('alphaprobe: output scale=') != 240: fail(f'scale 2 told as {last("alphaprobe: output scale=")}, not 240')
if last('alphaprobe: output grant=') != 1: fail('its alpha was not granted')
print('  ok   MSG_OUTPUT told it scale 240 (2:1) with OUTPUT_ALPHA; the other window was told nothing')

aw, ah = last('alphaprobe: alpha w='), last('alphaprobe: alpha h=')
# Where it is: the opaque band, exactly ab0000, is its third quarter.
xs = [x for x in range(W) if px(after, x, ah // 2) == (0xab, 0, 0)]
ys = [y for y in range(H) if px(after, xs[0], y) == (0xab, 0, 0)] if xs else []
if not xs or not ys: fail('the opaque band of the window with alpha is not on the screen')
x0, y0 = xs[0] - (2 * aw + 3) // 4, ys[0]
if xs[-1] - xs[0] + 1 != (3 * aw + 3) // 4 - (2 * aw + 3) // 4 or len(ys) != ah:
    fail(f'the opaque band is {xs[-1] - xs[0] + 1}x{len(ys)}, not where a {aw}x{ah} window puts it')
src = [(0, 0), (0x80, 0x80), (0xab, 0xff), (0x20, 0x40)]   # premultiplied red, alpha
bad, n, seen = 0, 0, [0, 0, 0, 0]
for y in range(y0, y0 + ah, 3):
    for x in range(x0, x0 + aw):
        k = (x - x0) * 4 // aw
        r, a = src[k]
        d = px(before, x, y)
        want = (min(255, r + (d[0] * (256 - a) >> 8)), d[1] * (256 - a) >> 8, d[2] * (256 - a) >> 8)
        if a == 255: want = (r, 0, 0)
        got = px(after, x, y)
        n += 1
        if got != want:
            bad += 1
            if bad <= 5: print(f'  pixel {x},{y} (band {k}): {got} != {want}, behind it {d}')
        else:
            seen[k] += 1
if bad: fail(f'{bad} of {n} pixels of the window with alpha are not what was behind it blended with it')
clear_on_opaque = sum(1 for y in range(y0, y0 + ah, 3) for x in range(x0, x0 + aw // 4)
                      if px(before, x, y) == (0xc8, 0, 0))
print(f'  ok   {n} pixels blended: clear {seen[0]}, half {seen[1]}, opaque {seen[2]}, quarter {seen[3]}')
print(f'  ok   through its clear band the window without alpha shows unchanged ({clear_on_opaque} of its pixels there)')
try: qmp('quit')
except Exception: pass
PY
echo "=== alpha: PASS (a window with alpha blends over what is behind it; one without is drawn as before) ==="
