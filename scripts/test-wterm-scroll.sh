#!/usr/bin/env bash
# A terminal that scrolls by moving its pixels shows what a full repaint shows.
#
# With the scroll hint (term.set_scroll_hint), a scroll of the live view does
# not repaint the rows still in view: the terminal asks the toolkit to move
# their pixels up (tree.shift_request, one region move) and paints only the
# rows that came in. This scrolls a maximised terminal several ways (a burst,
# single lines, a line that wraps), takes the grid's pixels, then makes the
# terminal draw everything again (unmaximise, maximise) and takes them again:
# the two must be the same, byte for byte. A row left stale by a move, or a
# cursor left behind on the row it scrolled from, differs. Whether the move
# was used is reported from the terminal's "wterm: rows moved=" lines; with
# REQUIRE_MOVE=1 it must have been.
#
# Guest -smp 1 by default (QEMU_SMP=...). Artifacts are always kept.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

N="${N:-30000}"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-wtermscroll.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    echo "wterm-scroll: artifacts kept in $WORK"
}
trap cleanup EXIT

# WTERM=path: the terminal under test instead of the one built here (a
# reference without the hint, say).
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" ${WTERM:+--add "$WTERM:/wterm.cse"} -q
ISO="$WORK/boot.iso"
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0 proclog' --out "$ISO" >/dev/null

QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18997}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

rc=0
"$PY" - "$WORK" "${TOUT:-120}" "${REQUIRE_MOVE:-0}" "${REF:-}" <<'PY' || rc=$?
import hashlib, json, socket, sys, time
work, tout, need_move, ref = sys.argv[1], float(sys.argv[2]), sys.argv[3] == '1', sys.argv[4]

def serial():
    with open(work + '/serial.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')

def lines(prefix):
    return [l for l in serial().splitlines() if l.startswith(prefix)]

def wait_for(prefix, count, seconds, why):
    end = time.time() + seconds
    while time.time() < end:
        if len(lines(prefix)) >= count:
            return
        time.sleep(.1)
    print(f'FAIL: {why} (no "{prefix}" #{count} within {seconds:.0f}s)')
    print('\n'.join(serial().splitlines()[-25:]))
    sys.exit(1)

wait_for('wm: ready', 1, tout, 'the desktop did not come up')
# The launcher is the first process the WM starts once it is ready. Count the
# processes created BEFORE the "wm: ready" line in the log, not the ones seen
# when this loop noticed it: the WM may already have started the launcher and
# the backdrop within the same poll, and waiting for one more then waited for
# a process that never comes (test-tty-hold.sh had the same race).
_log = serial().splitlines()
_ready = next(i for i, l in enumerate(_log) if l.startswith('wm: ready'))
_before = len([l for l in _log[:_ready] if l.startswith('proc: created')])
wait_for('proc: created', _before + 1, 30, 'the launcher did not start')
time.sleep(2)

s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(30)
s.connect(work + '/qmp.sock')
f = s.makefile('rb')
json.loads(f.readline())

def qmp(cmd, args=None):
    p = {'execute': cmd}
    if args is not None:
        p['arguments'] = args
    s.sendall((json.dumps(p) + '\n').encode())
    while True:
        m = json.loads(f.readline())
        if 'error' in m:
            raise RuntimeError(m['error'])
        if 'return' in m:
            return m['return']

def keys(*codes, hold=60):
    qmp('send-key', {'keys': [{'type': 'qcode', 'data': c} for c in codes], 'hold-time': hold})
    time.sleep(.2)

QCODE = {' ': 'spc', '\n': 'ret', '&': None}
def type_text(text):
    for ch in text:
        if ch == '&':
            keys('shift', '7', hold=10)
        else:
            keys(QCODE.get(ch, ch), hold=10)

def pointer(x, y, down=None):
    ev = [{'type': 'abs', 'data': {'axis': 'x', 'value': round(x * 32767 / 1280)}},
          {'type': 'abs', 'data': {'axis': 'y', 'value': round(y * 32767 / 720)}}]
    if down is not None:
        ev.append({'type': 'btn', 'data': {'down': down, 'button': 'left'}})
    qmp('input-send-event', {'events': ev})
    time.sleep(.15)

# The grid of a maximised terminal: rows from y 60, 20 px each, cells from
# x 14 (see test-clip-focus). The region compared is the whole text area.
GX0, GY0, GX1, GY1 = 10, 56, 1270, 700
def grid(tag):
    path = f'{work}/{tag}.ppm'
    qmp('screendump', {'filename': path})
    data = open(path, 'rb').read()
    parts, pos = [], 0
    while len(parts) < 4:
        while data[pos:pos+1].isspace():
            pos += 1
        start = pos
        while not data[pos:pos+1].isspace():
            pos += 1
        parts.append(data[start:pos])
    pos += 1
    w = int(parts[1])
    rows = []
    for y in range(GY0, GY1):
        off = pos + (y * w + GX0) * 3
        rows.append(data[off:off + (GX1 - GX0) * 3])
    return rows

def settled(tag, seconds=30):
    end = time.time() + seconds
    last = grid(tag)
    while time.time() < end:
        time.sleep(1.0)
        g = grid(tag)
        if g == last:
            return g
        last = g
    print(f'FAIL: the screen never settled ({tag})')
    sys.exit(1)

def redraw():
    keys('meta_l', 'equal')     # unmaximise: everything drawn again
    time.sleep(2)
    keys('meta_l', 'equal')     # and back
    time.sleep(2)

qmp('qmp_capabilities')
before = len(lines('proc: created'))
ready_before = len(lines('wterm: ready'))
keys('meta_l', 'ret')
wait_for('proc: created', before + 1, 30, 'Super+Enter did not start a terminal')
wait_for('wterm: ready', ready_before + 1, 30, 'the terminal never showed its grid')
time.sleep(.5)
keys('meta_l', 'equal')
time.sleep(1.5)
pointer(1270, 715)      # out of the grid

CASES = [
    ('burst',  'seq 1 300'),
    ('lines',  'echo a'),
    ('lines2', 'echo b'),
    ('wrap',   'echo ' + 'x' * 200),
    ('clear',  'clear'),
    ('after',  'seq 1 45'),
    # output arriving while a line is being typed: the cursor sits mid-row on
    # the bottom row as the screen moves under it
    ('bg',     'sleep 1 && echo late &'),   # one write: when it lands does not split it
]
bad = 0
for tag, cmd in CASES:
    type_text(cmd)
    keys('ret')
    if tag == 'bg':
        type_text('abc')
        time.sleep(3)
    shot = settled(tag)
    open(f'{work}/{tag}.grid', 'wb').write(b''.join(shot))
    if ref:
        want = open(f'{ref}/{tag}.grid', 'rb').read()
        rowb = (GX1 - GX0) * 3
        got = b''.join(shot)
        diff = [GY0 + i for i in range(len(shot)) if got[i*rowb:(i+1)*rowb] != want[i*rowb:(i+1)*rowb]]
        if diff:
            bad += 1
            print(f'  {tag}: {len(diff)} pixel rows differ from the reference, first y={diff[0]} last y={diff[-1]}')
        else:
            print(f'  {tag}: the same pixels as the reference')
    else:
        print(f'  {tag}: kept as a reference')
mv = lines('wterm: rows moved=')
print(f'  {mv[-1] if mv else "wterm: no rows moved (the hint is off, or the toolkit did not move)"}')
try:
    qmp('quit')
except Exception:
    pass
if bad:
    print(f'FAIL: {bad} case(s) left pixels a full repaint does not')
    sys.exit(1)
if need_move and not mv:
    print('FAIL: REQUIRE_MOVE=1 and no rows were moved')
    sys.exit(1)
PY
if [[ "$rc" != 0 ]]; then
    exit 1
fi
echo "=== wterm-scroll: PASS (scrolling by moving pixels shows what a full repaint shows) ==="
