#!/usr/bin/env bash
# bench-desktop.sh — what the desktop costs, phase by phase.
#
# Needs a build with the compositor's frame profile on (comp_state.cst PROF = 1)
# and, for the background, the backdrop's per-second "bd:" report; without them
# it still runs and says there were no reports. Phases, each held PHASE seconds
# (default 12), through QEMU's keyboard as a person would:
#
#   launcher   the desktop as it boots, the launcher open
#   empty      the launcher closed (Escape): just the living background
#   window     a terminal opened with Super+Enter, at its default size
#   maximised  that terminal maximised (Super+=): the background hidden
#   output     `seq 1 20000` running in it
#
# Per phase it prints the mean per second of the compositor's frames, composed
# kilopixels, compose and present time, full-screen composes, background
# kilopixels, background under opaque windows, and the backdrop's draws and
# drawing time. Artifacts are kept; nothing is deleted.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

PHASE="${PHASE:-12}"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-benchdesk.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then kill -9 "$QPID" 2>/dev/null || true; wait "$QPID" 2>/dev/null || true; fi
    echo "bench-desktop: artifacts kept in $WORK"
}
trap cleanup EXIT

# BENCH_ADD: more mkroot --add arguments (a user config to compare, say:
# BENCH_ADD="--add my.cst:/var/wm/config.cst").
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" ${BENCH_ADD:-} -q
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$WORK/boot.iso" >/dev/null
QEMU_ISO="$WORK/boot.iso"
QEMU_DISK="$WORK/root.img"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18998}"
source scripts/qemu-args.sh
: > "$WORK/serial.log"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/qmp.sock,server,nowait" \
    -serial stdio -display none > "$WORK/serial.log" 2>&1 &
QPID=$!

"$PY" - "$WORK" "$PHASE" <<'PY'
import json, socket, sys, time
work, phase = sys.argv[1], float(sys.argv[2])
def serial():
    with open(work + '/serial.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')
def lines(prefix):
    return [l for l in serial().splitlines() if l.startswith(prefix)]
def wait_for(prefix, count, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if len(lines(prefix)) >= count: return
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
def type_text(text):
    for ch in text: keys({' ': 'spc', '\n': 'ret'}.get(ch, ch), hold=10)
qmp('qmp_capabilities')
marks = []
def mark(name):
    marks.append((name, len(serial().splitlines())))
mark('launcher'); time.sleep(phase)
keys('esc'); time.sleep(1); mark('empty'); time.sleep(phase)
ready = len(lines('wterm: ready')); keys('meta_l', 'ret'); wait_for('wterm: ready', ready + 1, 60)
time.sleep(1); mark('window'); time.sleep(phase)
keys('meta_l', 'equal'); time.sleep(1.5); mark('maximised'); time.sleep(phase)
type_text('seq 1 20000\n'); mark('output'); time.sleep(phase)
mark('end')
try: qmp('quit')
except Exception: pass
json.dump(marks, open(work + '/marks.json', 'w'))
PY

"$PY" - "$WORK" <<'PY'
import json, sys
work = sys.argv[1]
text = open(work + '/serial.log', 'rb').read().replace(b'\0', b'').decode('utf-8', 'replace').splitlines()
marks = json.load(open(work + '/marks.json'))
keys = ['frames', 'kpx', 'compose_us', 'present_us', 'full', 'desk_kpx', 'bghid_kpx']
print(f"{'phase':10s} {'secs':>4s} " + ' '.join(f'{k:>10s}' for k in keys) + f" {'bd_draws':>9s} {'bd_ms':>7s}")
for (name, a), (_, b) in zip(marks, marks[1:]):
    seg = text[a:b]
    rec, cur = [], None
    for l in seg:
        if l.startswith('prof: frames='):
            cur = {'frames': int(l.split('=')[1])}; rec.append(cur)
        elif l.startswith('prof: ') and cur is not None and '=' in l:
            k, v = l[6:].split('=', 1)
            try: cur[k] = int(v)
            except ValueError: pass
    bd = [int(l.split('=')[1]) for l in seg if l.startswith('bd: draws=')]
    bc = [int(l.split('=')[1]) for l in seg if l.startswith('bd: cost_us=')]
    n = max(len(rec), 1)
    mean = {k: sum(r.get(k, 0) for r in rec) / n for k in keys}
    secs = len(rec)
    bdn = sum(bd) / max(secs, 1); bdc = sum(bc) / max(secs, 1) / 1000
    print(f"{name:10s} {secs:4d} " + ' '.join(f'{mean[k]:10.1f}' for k in keys) + f" {bdn:9.1f} {bdc:7.1f}")
PY
