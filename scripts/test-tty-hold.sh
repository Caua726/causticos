#!/usr/bin/env bash
# A program that stops reading its terminal does not stop the terminal.
#
# The terminal used to write into a job's stdin and its KEY_TTY channel with
# writes that wait for room, so once a program that read neither had a full
# channel, the terminal waited inside that write for good: no key reached
# anything after it, Ctrl+C and Ctrl+\ included, and the window took no more
# input (bugs.md N142). tests/ttyhold asks for Ctrl+C as an event and for mouse
# reports and then reads nothing; this presses Ctrl+C more times than its
# terminal channel holds and clicks more than its stdin holds, through QEMU's
# keyboard and absolute pointer. The probe reports, on the serial line, how
# much of its stdin filled up meanwhile, what the terminal had sent it, and the
# size its terminal answers; then Ctrl+\ has to end it and the prompt has to run
# a command.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-ttyhold.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "tty-hold: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

PROBE=userspace/build/ttyhold.cse
[[ -f "$PROBE" ]] || { echo "FAIL: $PROBE is not built (cd userspace && caustic-mk build ttyhold)"; exit 1; }
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" --add "$PROBE:/ttyhold.cse" -q
# ROOTED_ISO lets a caller hand us one that is already built: test-userspace.sh
# builds one for every test it runs at once.
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0 proclog' --out "$ISO" >/dev/null
fi

QEMU_ISO="$ISO"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP=2
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18996}"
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
            return lines(prefix)[count - 1]
        time.sleep(.1)
    print(f'FAIL: {why} (no "{prefix}" #{count} within {seconds:.0f}s)')
    print('\n'.join(serial().splitlines()[-25:]))
    sys.exit(1)

wait_for('wm: ready', 1, tout, 'the desktop did not come up')
# The launcher is the first process the WM starts once it is ready. Count the
# processes created BEFORE the "wm: ready" line in the log, not the ones seen
# when this loop noticed it: the WM may already have started the launcher and
# the backdrop within the same poll, and waiting for one more then waited for
# a process that never comes.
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

def keys(*codes, hold=60, gap=.2):
    qmp('send-key', {'keys': [{'type': 'qcode', 'data': c} for c in codes], 'hold-time': hold})
    time.sleep(gap)

QCODE = {' ': 'spc', '\n': 'ret'}
def type_text(text):
    for ch in text:
        keys(QCODE.get(ch, ch), hold=10)

# The screen is 1280x720; the tablet's axes run 0..32767 over it.
def button(x, y, down):
    qmp('input-send-event', {'events': [
        {'type': 'abs', 'data': {'axis': 'x', 'value': round(x * 32767 / 1280)}},
        {'type': 'abs', 'data': {'axis': 'y', 'value': round(y * 32767 / 720)}},
        {'type': 'btn', 'data': {'down': down, 'button': 'left'}}]})

qmp('qmp_capabilities')

before = len(lines('proc: created'))
keys('meta_l', 'ret')
wait_for('proc: created', before + 1, 30, 'Super+Enter did not start a terminal')
time.sleep(2.5)
keys('meta_l', 'equal')
time.sleep(1.5)
type_text('ttyhold\n')
wait_for('ttyhold: holding', 1, 30, 'the probe did not start')
time.sleep(1)

# 300 events of 32 bytes: more than the 8 KiB the terminal channel holds.
for _ in range(300):
    keys('ctrl', 'c', hold=5, gap=.02)
# 900 clicks, two reports of about 11 bytes each: twice what the stdin holds.
for _ in range(900):
    button(640, 400, True); time.sleep(.004)
    button(640, 400, False); time.sleep(.004)

got = wait_for('ttyhold: stdin ', 1, 150, 'the probe never said how much of its stdin filled')
n = int(got.split()[2])
# Full: a report goes whole or not at all, so up to one report short of 8 KiB.
if n < 8192 - 32 or n > 8192:
    print(f'FAIL: the clicks did not fill its stdin ({n} of 8192 bytes unread) — the terminal stopped forwarding while the program left its terminal channel full')
    sys.exit(1)
print(f'  its stdin filled while its terminal channel was full: {got}')

ev = wait_for('ttyhold: events ', 1, 30, 'the probe did not finish reading its terminal channel')
parts = ev.split()
if int(parts[2]) < 1 or (int(parts[4]) & 1) == 0:
    print(f'FAIL: no Ctrl+C reached the program as an event: "{ev}"')
    sys.exit(1)
print(f'  the events it was sent, kept ones included:       {ev}')

size = wait_for('ttyhold: size', 1, 30, 'the probe asked its size and got no answer')
if 'failed' in size or 'x' not in size:
    print(f'FAIL: the terminal did not answer the size: "{size}"')
    sys.exit(1)
print(f'  then it asked its size, and had an answer:        {size}')

# Ctrl+\ ends it, and the prompt runs the next command.
keys('ctrl', 'backslash')
time.sleep(2)
type_text('ttyhold ping\n')
wait_for('ttyhold: ping', 1, 30, 'after Ctrl+\\ the prompt did not run a command')
print('  Ctrl+\\ ended it, and the prompt ran a command')

try:
    qmp('quit')
except Exception:
    pass
PY
if [[ "$rc" != 0 ]]; then
    KEEP=1
    exit 1
fi
echo '=== tty-hold: PASS (a program that reads neither its stdin nor its terminal does not stop the terminal) ==='
