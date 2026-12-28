#!/usr/bin/env bash
# The clipboard goes to the focused window only.
#
# Any window could ask the WM for the clipboard at any time, so a password
# copied in a terminal was readable by whatever ran in the background (bugs.md
# N128). This copies a word the way a person does — dragging over it in a
# terminal —, starts tests/cliprobe from the launcher by typing its name, and
# moves the focus away from it and back with Alt+Tab, all through QEMU's
# keyboard and absolute pointer. The probe asks for the clipboard every time its
# focus changes and prints what it got: the word with the focus, nothing
# without it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-clipfocus.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "clip-focus: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

PROBE=userspace/build/cliprobe.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build cliprobe)"; exit 1; }
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" --add "$PROBE:/cliprobe.cse" -q
# ROOTED_ISO lets a caller hand us one that is already built: test-userspace.sh
# builds one for every test it runs at once. root= makes the kernel mount this
# disk rather than the live root inside the ISO.
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0 proclog' --out "$ISO" >/dev/null
fi

QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP=2
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18995}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

rc=0
"$PY" - "$WORK" "${TOUT:-90}" <<'PY' || rc=$?
import json, socket, sys, time
work, tout = sys.argv[1], float(sys.argv[2])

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
# The launcher the desktop opens at start is the first process after it.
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
s.settimeout(15)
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

QCODE = {' ': 'spc', '\n': 'ret'}
def type_text(text):
    for ch in text:
        keys(QCODE.get(ch, ch), hold=10)

# The screen is 1280x720; the tablet's axes run 0..32767 over it.
def pointer(x, y, down=None):
    ev = [{'type': 'abs', 'data': {'axis': 'x', 'value': round(x * 32767 / 1280)}},
          {'type': 'abs', 'data': {'axis': 'y', 'value': round(y * 32767 / 720)}}]
    if down is not None:
        ev.append({'type': 'btn', 'data': {'down': down, 'button': 'left'}})
    qmp('input-send-event', {'events': ev})
    time.sleep(.15)

qmp('qmp_capabilities')

# A terminal, maximised so the word lands at a known place: the sixth text row
# (the four-line banner, then the command), from the left edge. The terminal
# draws its own 46 px title bar (caustic-media's toolkit, shaped by apps/look),
# and its grid starts 12 px inside what is under it plus half of what the whole
# cells leave over — 2 px each way on a maximised 1280 x 720 screen —, in cells
# of 8.4 x 20 px (Noto Sans Mono at 14 px): the sixth row is y 160..180, the
# first cell starts at x 14 and the seventh ends at x 72.8.
before = len(lines('proc: created'))
ready_before = len(lines('wterm: ready'))
keys('meta_l', 'ret')
wait_for('proc: created', before + 1, 30, 'Super+Enter did not start a terminal')
# The terminal says when its grid first shows; how long that takes depends on
# how loaded the machine is (ten of these run at once in test-userspace).
wait_for('wterm: ready', ready_before + 1, 30, 'the terminal never showed its grid')
time.sleep(.5)
keys('meta_l', 'equal')
time.sleep(1.5)
type_text('echo hunter2\n')
time.sleep(2)
# Dragging over the seven cells selects them, and letting go copies them. The
# end of a selection is the cell boundary nearest the pointer, so the drag ends
# just past the seventh cell, not inside it.
pointer(16, 170)
pointer(16, 170, True)
pointer(44, 170)
pointer(74, 170)
pointer(74, 170, False)
time.sleep(1)

keys('meta_l', 'spc')
time.sleep(2)
type_text('cliprobe')
time.sleep(1)
keys('ret')
wait_for('cliprobe: asked with the focus', 1, 30, 'the probe did not start from the launcher')
first = lines('cliprobe: asked with the focus')[0]
if not first.endswith('7 bytes: hunter2'):
    print(f'FAIL: the focused probe was not given the copied word — the copy or the paste path is broken: "{first}"')
    sys.exit(1)
print(f'  focused, it is given the text:   {first}')

keys('alt', 'tab')
wait_for('cliprobe: asked without the focus', 1, 20, 'Alt+Tab did not take the focus from the probe')
keys('alt', 'tab')
wait_for('cliprobe: asked with the focus', 2, 20, 'Alt+Tab did not give the focus back to the probe')

try:
    qmp('quit')
except Exception:
    pass

bad = 0
for l in lines('cliprobe: asked without the focus'):
    if l.endswith(' 0 bytes'):
        print(f'  in the background, it is not:    {l}')
    else:
        print(f'FAIL: a window in the background read the clipboard: "{l}"')
        bad = 1
if not lines('wm: clipboard: refused - not the focused window'):
    print('FAIL: the WM did not say it refused the background window')
    bad = 1
again = lines('cliprobe: asked with the focus')[1]
if not again.endswith('7 bytes: hunter2'):
    print(f'FAIL: focused again, the probe was not given the text: "{again}"')
    bad = 1
else:
    print(f'  focused again, it is given it:   {again}')
sys.exit(bad)
PY
if [[ "$rc" != 0 ]]; then
    KEEP=1
    exit 1
fi
echo '=== clip-focus: PASS (the focused window reads the clipboard; one in the background is refused) ==='
