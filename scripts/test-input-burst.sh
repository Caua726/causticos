#!/usr/bin/env bash
# test-input-burst.sh — lines typed at full speed while jobs start and end all
# arrive, whole. (Audit G28.) Twelve lines go in through QMP's input-send-event,
# 4 ms an event, each starting a short job; every line leaves a marker and
# appends to one file, so a lost or garbled one shows on the disk. Not through
# `sendkey`: QEMU's own queue for it drops keys under this load.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh
[ -f userspace/build/shell.cse ] || { echo "userspace not built"; exit 1; }
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-burst.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    echo "input-burst: artifacts kept in $WORK"
}
trap cleanup EXIT
"$PY" scripts/mkroot.py --profile shell --img "$WORK/disk.img" -q
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$WORK/boot.iso" >/dev/null
QEMU_ISO="$WORK/boot.iso"
QEMU_DISK="$WORK/disk.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18996}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!
"$PY" - "$WORK" <<'PY'
import json, re, socket, subprocess, sys, time
work = sys.argv[1]
end = time.time() + 60
while not re.search(rb'shell: (netd up|no netd)', open(work + '/serial.log', 'rb').read().replace(b'\0', b'')):
    if time.time() > end: sys.exit('FAIL: no shell')
    time.sleep(.2)
time.sleep(1)
s = socket.socket(socket.AF_UNIX); s.settimeout(15); s.connect(work + '/qmp.sock')
f = s.makefile('rb'); json.loads(f.readline())
def qmp(cmd, args=None):
    p = {'execute': cmd}
    if args is not None: p['arguments'] = args
    s.sendall((json.dumps(p) + '\n').encode())
    while True:
        m = json.loads(f.readline())
        if 'error' in m: sys.exit('FAIL: ' + str(m['error']))
        if 'return' in m: return
NAMES = {' ': 'spc', '/': 'slash', '.': 'dot', '\n': 'ret'}
SHIFT = {'>': 'dot', '&': '7'}
def key(code, down):
    qmp('input-send-event', {'events': [{'type': 'key', 'data': {'down': down, 'key': {'type': 'qcode', 'data': code}}}]})
    time.sleep(.004)
def put(c):
    if c in SHIFT:
        key('shift', True); key(SHIFT[c], True); key(SHIFT[c], False); key('shift', False)
    else:
        k = NAMES.get(c, c); key(k, True); key(k, False)
qmp('qmp_capabilities')
for i in range(12):
    for c in f'seq 1 300 >> /out.txt && touch /g{i}\n': put(c)
def get(name):
    r = subprocess.run([sys.executable, 'scripts/fat32.py', work + '/disk.img', 'get', name, work + '/got'], capture_output=True)
    return open(work + '/got', 'rb').read() if r.returncode == 0 else None
end = time.time() + 40
while time.time() < end and get('g11') is None: time.sleep(.5)
time.sleep(1)
marks = sum(get(f'g{i}') is not None for i in range(12))
out = get('out.txt') or b''
want = ''.join(f'{n}\n' for n in range(1, 301)).encode() * 12
print(f'markers {marks}/12, lines {out.count(10)}/3600, bytes as expected: {out == want}')
sys.exit(0 if marks == 12 and out == want else 1)
PY
echo "=== input-burst: PASS (every line typed in a burst arrived, whole) ==="
