#!/usr/bin/env bash
# A terminal drains a large burst of program output and stays usable.
#
# The wterm moves a job's output from its channel into the grid in pump_job.
# This runs `seq 1 $N && clear && echo hunter2` in a real terminal (opened with
# Super+Enter, typed through QEMU's keyboard), times how long the screen takes
# to settle, then drags over the word on the first row, copies it, and starts
# tests/cliprobe from the launcher: the focused probe must be handed exactly
# "hunter2". `&&` means clear ran only after seq exited 0, and the job's output
# is drained before the next part of the line runs, so a pass says every byte
# went through the pump and the terminal still answers input afterwards.
#
# Guest -smp 1 by default (QEMU_SMP=...), so a one-CPU host quota does not
# starve the WM's 5 s HELLO deadline. Artifacts are always kept (nothing is
# deleted); the path is printed at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

N="${N:-30000}"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-wtermout.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    echo "wterm-output: artifacts kept in $WORK"
}
trap cleanup EXIT

PROBE=userspace/build/cliprobe.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build cliprobe)"; exit 1; }
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" --add "$PROBE:/cliprobe.cse" -q
ISO="$WORK/boot.iso"
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0 proclog' --out "$ISO" >/dev/null

QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18996}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

rc=0
"$PY" - "$WORK" "${TOUT:-120}" "$N" <<'PY' || rc=$?
import hashlib, json, socket, sys, time
work, tout, n = sys.argv[1], float(sys.argv[2]), int(sys.argv[3])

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

# The first text row of a maximised terminal is y 60..80 (see test-clip-focus:
# row k spans 60+20k .. 80+20k), cells start at x 14 and are 8.4 px wide.
def row0_digest(k):
    path = f'{work}/shot{k}.ppm'
    qmp('screendump', {'filename': path})
    data = open(path, 'rb').read()
    # P6\n<w> <h>\n<max>\n<rgb...>
    parts, pos = [], 0
    while len(parts) < 4:
        while data[pos:pos+1].isspace():
            pos += 1
        if data[pos:pos+1] == b'#':
            while data[pos:pos+1] != b'\n':
                pos += 1
            continue
        start = pos
        while not data[pos:pos+1].isspace():
            pos += 1
        parts.append(data[start:pos])
    pos += 1
    w = int(parts[1])
    h = hashlib.sha256()
    for y in range(62, 78):
        off = pos + (y * w + 10) * 3
        h.update(data[off:off + 300 * 3])
    return h.hexdigest()

qmp('qmp_capabilities')

before = len(lines('proc: created'))
ready_before = len(lines('wterm: ready'))
keys('meta_l', 'ret')
wait_for('proc: created', before + 1, 30, 'Super+Enter did not start a terminal')
wait_for('wterm: ready', ready_before + 1, 30, 'the terminal never showed its grid')
time.sleep(.5)
keys('meta_l', 'equal')
time.sleep(1.5)
pointer(1200, 650)      # out of the way: the pointer shimmer must not touch row 0

type_text(f'seq 1 {n} && clear && echo hunter2')
# Row 0 before Enter still shows the banner; it only changes once the output
# has scrolled the screen. Settled = row 0 no longer the banner AND unchanged
# for >= 2 s; the time is when that final content first appeared.
d0 = row0_digest('pre')
t0 = time.time()
keys('ret')
k, last, since, t_settle = 0, d0, None, None
end = t0 + tout
while time.time() < end:
    d = row0_digest(k); k += 1
    now = time.time()
    if d != last:
        last, since = d, now
    elif d != d0 and since is not None and now - since >= 2.0:
        t_settle = since
        break
    time.sleep(.1)
if t_settle is None:
    print(f'FAIL: the screen never settled within {tout:.0f}s after `seq 1 {n}`')
    sys.exit(1)
print(f'  seq 1 {n}: screen settled {t_settle - t0:.2f}s after Enter ({k} shots)')

pointer(16, 70)
pointer(16, 70, True)
pointer(44, 70)
pointer(74, 70)
pointer(74, 70, False)
time.sleep(1)

keys('meta_l', 'spc')
time.sleep(2)
type_text('cliprobe')
time.sleep(1)
keys('ret')
wait_for('cliprobe: asked with the focus', 1, 30, 'the probe did not start from the launcher')
first = lines('cliprobe: asked with the focus')[0]
try:
    qmp('quit')
except Exception:
    pass
if not first.endswith('7 bytes: hunter2'):
    print(f'FAIL: after the burst the terminal did not hold "hunter2" on row 0: "{first}"')
    sys.exit(1)
print(f'  after the burst, row 0 copies as: {first}')
print(f'WTERM_OUTPUT_SETTLE_S={t_settle - t0:.2f}')
PY
if [[ "$rc" != 0 ]]; then
    exit 1
fi
echo "=== wterm-output: PASS (seq 1 $N drained through the terminal; it still answers input) ==="
