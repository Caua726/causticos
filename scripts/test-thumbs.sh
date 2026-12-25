#!/usr/bin/env bash
# test-thumbs.sh — thumbnails are made by /thumbgen.cse, and reach the window.
#
# files shows a folder of twelve pictures and a broken one as a grid: every
# picture's thumbnail must appear (the pictures are pure magenta; the count of
# magenta on the screen says how many tiles have theirs), with the broken one
# not standing in the way, and all twelve must be kept on the disk. Then, with no
# thumbgen that runs on the image, they must appear all the same (made in the window's own process), and the two grids
# must show the same tiles.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-thumbs.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    rm -f -- "${WORK:?}/worker.img" "${WORK:?}/alone.img" "${WORK:?}/boot.iso"
    echo "thumbs: artifacts kept in $WORK"
}
trap cleanup EXIT
mkdir "$WORK/pics"; echo "not a program" > "$WORK/none.cse"
"$PY" - "$WORK/pics" <<'PY'
import struct, sys, zlib
def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
for i in range(12):
    raw = (b'\0' + b'\xff\x00\xff' * 640) * 480
    open(f'{sys.argv[1]}/p{i:02d}.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 640, 480, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))
open(f'{sys.argv[1]}/a-broken.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + b'not a picture' * 50)
PY
ADDS=(); for f in "$WORK"/pics/*.png; do ADDS+=(--add "$f:/pics/$(basename "$f")"); done
for mode in worker alone; do
    if [[ $mode == alone ]]; then
        # the image as it is, without the worker's program
        "$PY" scripts/mkroot.py --profile desktop --size 128M --img "$WORK/$mode.img" -q "${ADDS[@]}" --add "$WORK/none.cse:/thumbgen.cse"
    else
        "$PY" scripts/mkroot.py --profile desktop --size 128M --img "$WORK/$mode.img" -q "${ADDS[@]}"
    fi
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$WORK/boot.iso" >/dev/null
    QEMU_ISO="$WORK/boot.iso"; QEMU_DISK="$WORK/$mode.img"; QEMU_MEM=256M
    QEMU_SMP="${QEMU_SMP:-1}"; QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"; QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18994}"
    source scripts/qemu-args.sh
    rm -f "$WORK/qmp.sock"
    qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" -serial stdio -display none > "$WORK/$mode.log" 2>&1 &
    QPID=$!
    "$PY" - "$WORK" "$mode" <<'PY'
import json, socket, sys, time
work, mode = sys.argv[1:3]
def serial(): return open(f'{work}/{mode}.log', 'rb').read().replace(b'\0', b'').decode('utf-8', 'replace')
def n(p): return sum(1 for l in serial().splitlines() if l.startswith(p))
def wait(p, c, s):
    e = time.time() + s
    while time.time() < e:
        if n(p) >= c: return
        time.sleep(.1)
    print(f'FAIL: no "{p}" #{c}'); sys.exit(1)
wait('wm: ready', 1, 120); time.sleep(3)
s = socket.socket(socket.AF_UNIX); s.settimeout(30); s.connect(work + '/qmp.sock'); f = s.makefile('rb'); f.readline()
def qmp(c, a=None):
    p = {'execute': c}
    if a is not None: p['arguments'] = a
    s.sendall((json.dumps(p) + '\n').encode())
    while True:
        m = json.loads(f.readline())
        if 'return' in m or 'error' in m: return m
def keys(*c, hold=60):
    qmp('send-key', {'keys': [{'type': 'qcode', 'data': x} for x in c], 'hold-time': hold}); time.sleep(.25)
def typ(t):
    for ch in t: keys({' ': 'spc', '\n': 'ret', '/': 'slash', '-': 'minus', '.': 'dot'}.get(ch, ch), hold=10)
def magenta(name):
    path = f'{work}/{mode}-{name}.ppm'
    qmp('screendump', {'filename': path}); time.sleep(.5)
    b = open(path, 'rb').read(); i = b.index(b'255\n') + 4
    d = b[i:]
    # night light warms the screen: magenta is red and blue well over green
    return sum(1 for k in range(0, len(d), 3) if d[k] > 150 and d[k + 2] > 90 and d[k + 1] < 60)
def settle(name, most):
    last, since, e = -1, time.time(), time.time() + most
    while time.time() < e:
        m = magenta(name)
        if m != last: last, since = m, time.time()
        elif m > 0 and time.time() - since > 6: return m
        time.sleep(1)
    return last
def term():
    r = n('wterm: ready'); keys('meta_l', 'ret'); wait('wterm: ready', r + 1, 60); time.sleep(1)
qmp('qmp_capabilities')
term(); typ('files /pics\n'); time.sleep(6); keys('ctrl', '2')
m = settle('files', 60); print(mode, 'files', m)
keys('meta_l', 'q'); time.sleep(2)
open(f'{work}/{mode}.count', 'w').write(f'{m}\n')
qmp('system_powerdown'); time.sleep(8)
try: qmp('quit')
except (OSError, ValueError): pass     # it powered itself off
PY
    wait "$QPID" 2>/dev/null || true; QPID=''
done
read -r A < "$WORK/worker.count"; read -r B < "$WORK/alone.count"
[[ "$A" -gt 20000 ]] || { echo "=== thumbs: FAIL (with the worker only $A pixels of thumbnail) ==="; exit 1; }
[[ "$A" == "$B" ]] || { echo "=== thumbs: FAIL (worker $A, alone $B) ==="; exit 1; }
K=$("$PY" - "$WORK/worker.img" <<'PY'
import re, sys
print(len(re.findall(rb'qoif\x00\x00\x01\x00\x00\x00\x00\xc0', open(sys.argv[1], 'rb').read())))
PY
)
[[ "$K" -ge 12 ]] || { echo "=== thumbs: FAIL (only $K kept on the disk) ==="; exit 1; }
echo "=== thumbs: PASS (twelve thumbnails beside a broken picture, by the worker and without it: $A px) ==="
