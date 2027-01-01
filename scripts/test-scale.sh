#!/usr/bin/env bash
# test-scale.sh — the scale changed while the desktop runs: every window keeps
# its size, the programs are told, and the desktop's own drawing grows with it.
#
# tests/scaleprobe opens three windows, all asking for the scale: B framed and
# maximised (0xC80000), A framed and floating at 300 x 200 (0x300000), and C,
# a text window over them whose cells are a checkerboard. The desktop starts
# at `scale 1`; a key typed into the probe writes the WM's config with
# lib/wmconf, as a settings program would — `s` for scale 2, then `h` for
# 1.5 — and the WM re-reads it on its own. After each:
#   - each window is sent MSG_OUTPUT with the new scale;
#   - A is resized by new / old (600 x 400, then 450 x 300), and B fitted to
#     the work area the scaled bar and frame leave;
#   - on the screen, B's titlebar and the bar are their scaled heights, the
#     titlebar's text, C's cells and the pointer grow by the scale.
# The desktop is the flat colour (`wallpaper solid`) and every colour asked
# for is red, which the night light leaves alone.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-scale.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "scale: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

PROBE=userspace/build/scaleprobe.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build scaleprobe)"; exit 1; }
printf 'wallpaper solid\nlayout float\nscale 1\nstart scaleprobe.cse\n' > "$WORK/wm.cst"
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" -q \
    --add "$PROBE:/scaleprobe.cse" --add "$WORK/wm.cst:/var/wm/config.cst"
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null
fi
QEMU_ISO="$ISO"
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
wait_for('scaleprobe: c cols=', 1, 60, 'the probe never opened its windows')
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

# The pointer rests on B's content, right of the other two windows at every
# scale; the launcher the desktop opens with goes.
PX, PY = 1000, 400
keys('esc'); time.sleep(1)
pointer(PX, PY); time.sleep(2)

B_RED, A_RED, C_HI, C_LO = (0xc8, 0, 0), (0x30, 0, 0), (0xf0, 0, 0), (0x60, 0, 0)

def measure(tag):
    W, H, d = shot(tag)
    px = lambda x, y: tuple(d[(y * W + x) * 3:(y * W + x) * 3 + 3])
    m = {}
    # B's content down the column by the right edge (its close button's last
    # cell above, the bar's empty end below): where it starts is its border
    # and titlebar, where it ends the top of its border over the bar.
    col = [y for y in range(H) if px(W - 3, y) == B_RED]
    if not col: fail(f'{tag}: B is not on the screen')
    m['top'], m['bottom'] = col[0], col[-1] + 1
    # The titlebar's text: what in the titlebar is neither its colour nor the
    # border's, left of the buttons.
    tb = px(W // 2, m['top'] - 2)
    xs, ys = [], []
    band = range(2, m['top'] - 2)
    for y in band:
        for x in range(4, 400):
            if px(x, y) != tb:
                xs.append(x); ys.append(y)
    if not xs: fail(f'{tag}: no text in B\'s titlebar')
    m['text_w'], m['text_h'] = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
    # C's cells: the runs of one colour across and down the middle of the
    # checkerboard, the ones at its edges aside (the margin joins the first).
    pts = [(x, y) for y in range(0, H, 2) for x in range(0, W, 2) if px(x, y) in (C_HI, C_LO)]
    if not pts: fail(f'{tag}: C is not on the screen')
    cx0, cx1 = min(p[0] for p in pts), max(p[0] for p in pts)
    cy0, cy1 = min(p[1] for p in pts), max(p[1] for p in pts)
    def runs(seq):
        out, n, prev = [], 0, None
        for v in seq:
            if v == prev: n += 1
            else:
                if prev is not None: out.append((prev, n))
                prev, n = v, 1
        out.append((prev, n))
        return [n for v, n in out if v in (C_HI, C_LO)][1:-1]
    mid_y, mid_x = (cy0 + cy1) // 2, (cx0 + cx1) // 2
    m['cell_w'] = sorted(set(runs([px(x, mid_y) for x in range(cx0, cx1 + 1)])))
    m['cell_h'] = sorted(set(runs([px(mid_x, y) for y in range(cy0, cy1 + 1)])))
    # The pointer: what is not B's colour round where it is.
    cur = [(x, y) for y in range(PY - 60, PY + 60) for x in range(PX - 60, PX + 60) if px(x, y) != B_RED]
    if not cur: fail(f'{tag}: no pointer drawn')
    m['cur_w'] = max(p[0] for p in cur) - min(p[0] for p in cur) + 1
    m['cur_h'] = max(p[1] for p in cur) - min(p[1] for p in cur) + 1
    return m

def sizes(name):
    return last(f'scaleprobe: {name} w='), last(f'scaleprobe: {name} h=')

W_SCR, H_SCR = 1280, 720
# The frame and the bar at a scale, as the WM rounds them; maximised B's size.
def frame(sc):
    border, title, bar = round(1 * sc), round(20 * sc), round(26 * sc)
    return border, title, bar, (W_SCR - 2 * border, H_SCR - bar - title - 2 * border)

def settle(a_want, b_want):
    end = time.time() + 30
    while time.time() < end:
        if lines('scaleprobe: a w=') and lines('scaleprobe: b w=') \
                and sizes('a') == a_want and sizes('b') == b_want: break
        time.sleep(.2)
    time.sleep(2)          # the maximise's tween, the resizes drawn
    pointer(PX, PY); time.sleep(.5)

def check(tag, m, sc, a_want):
    border, title, bar, b_want = frame(sc)
    if m['top'] != border + title:
        fail(f'{tag}: B\'s content starts at {m["top"]}, not under a {border}px border and a {title}px titlebar')
    if H_SCR - m['bottom'] - border != bar:
        fail(f'{tag}: the bar is {H_SCR - m["bottom"] - border}px high, not {bar}')
    cw, ch = int(8 * sc), int(16 * sc)
    if m['cell_w'] != [cw] or m['cell_h'] != [ch]:
        fail(f'{tag}: C\'s cells are {m["cell_w"]} x {m["cell_h"]}, not {cw} x {ch}')
    for k in ('text_w', 'text_h', 'cur_w', 'cur_h'):
        want = one[k] * sc
        if abs(m[k] - want) > sc:
            fail(f'{tag}: {k} is {m[k]}, not about {want:.0f} ({one[k]} at scale 1 times {sc})')
    if sizes('a') != a_want: fail(f'{tag}: A is {sizes("a")}, not {a_want}')
    if sizes('b') != b_want: fail(f'{tag}: maximised B is {sizes("b")}, not {b_want}')
    print(f'  ok   {tag}: titlebar {title}px, bar {bar}px, cells {cw}x{ch}, title text '
          f'{m["text_w"]}x{m["text_h"]}, pointer {m["cur_w"]}x{m["cur_h"]}; A {a_want[0]}x{a_want[1]}, '
          f'B {b_want[0]}x{b_want[1]}')

settle((300, 200), frame(1)[3])
one = measure('one')
check('scale 1', one, 1, (300, 200))

def change(key, s120, tag, sc, a_want):
    n_out = {w: len(lines(f'scaleprobe: {w} output=')) for w in 'abc'}
    n_set = len(lines('scaleprobe: set='))
    keys(key)
    wait_for('scaleprobe: set=', n_set + 1, 10, 'the probe did not write the config')
    for w in 'abc':
        wait_for(f'scaleprobe: {w} output=', n_out[w] + 1, 20, f'window {w.upper()} was not told the new scale')
        if last(f'scaleprobe: {w} output=') != s120:
            fail(f'window {w.upper()} told scale {last(f"scaleprobe: {w} output=")}, not {s120}')
    print(f'  ok   the config written with scale {s120 / 120:g}: MSG_OUTPUT {s120} to all three windows')
    settle(a_want, frame(sc)[3])
    return measure(tag)

check('scale 2', change('s', 240, 'two', 2, (600, 400)), 2, (600, 400))
check('scale 1.5', change('h', 180, 'half', 1.5, (450, 300)), 1.5, (450, 300))
if lines('scaleprobe: FAIL'): fail(lines('scaleprobe: FAIL')[0])
print('PASS: the scale changed twice while running; windows kept their size and the desktop grew with it')
PY
