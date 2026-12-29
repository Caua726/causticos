#!/usr/bin/env bash
# bench-desktop-vs-linux.sh — boot to desktop and key to screen, causticos
# against Linux on the same virtual machine.
#
#   boot   from the moment the VM starts running to the first frame of a window
#          started with the desktop being on the screen. causticos: the desktop
#          profile from its disk, the WM starting keylat.cse (`start` in
#          /var/wm/config.cst). Linux: this machine's kernel and weston
#          (desktop-shell, DRM on bochs, pixman), started by a minimal /init
#          from an initramfs (bench/linux/desktop), autolaunching keylat.
#   key    from a key pressed through QEMU's PS/2 keyboard (QMP send-key) to
#          the frame that answers it being on the screen: keylat changes colour
#          and says "keylat: shown" when told the frame was presented
#          (causticos MSG_FRAME, Wayland wp_presentation).
#
# The serial line is a socket QEMU waits on before it starts the guest, so the
# clock starts with the guest, and every line is timed as it arrives, not by
# polling a file. Keys are spaced by a random 40..90 ms so they do not ride one
# phase of either compositor's frame clock.
#
#   RUNS=3 KEYS=40 QEMU_SMP=1 WM_EXTRA='wallpaper solid' scripts/bench-desktop-vs-linux.sh
#
# Losing on either number is a bug (future.md §4.7). Artifacts are kept.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

RUNS="${RUNS:-3}"
KEYS="${KEYS:-40}"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-deskvl.XXXXXX")
trap 'echo "bench-desktop-vs-linux: artifacts kept in $WORK"' EXIT

(cd userspace && caustic-mk build keylat >/dev/null)
# WM_EXTRA: more /var/wm/config.cst lines ("wallpaper solid", say).
printf 'start keylat.cse\n%b\n' "${WM_EXTRA:-}" > "$WORK/wm.cst"
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/root.img" -q \
    --add userspace/build/keylat.cse:/keylat.cse --add "$WORK/wm.cst:/var/wm/config.cst"
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$WORK/boot.iso" >/dev/null
bash bench/linux/desktop/build.sh "$WORK/linux.cpio" >/dev/null 2>&1

QEMU_ISO="$WORK/boot.iso"
QEMU_DISK="$WORK/root.img"
QEMU_MEM="${QEMU_MEM:-512M}"
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18997}"
source scripts/qemu-args.sh
# Linux gets the same machine without the CD (it boots from -kernel).
LINUX_ARGS=()
skip=0
for a in "${QEMU_ARGS[@]}"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$a" in -cdrom) skip=1; continue ;; -boot) skip=1; continue ;; esac
    LINUX_ARGS+=("$a")
done
LINUX_ARGS+=(-kernel "/usr/lib/modules/$(uname -r)/vmlinuz" -initrd "$WORK/linux.cpio"
             -append "console=ttyS0 quiet loglevel=3 rdinit=/init")

{ printf '%s\0' "${QEMU_ARGS[@]}"; } > "$WORK/cos.args"
{ printf '%s\0' "${LINUX_ARGS[@]}"; } > "$WORK/linux.args"

"$PY" - "$WORK" "$RUNS" "$KEYS" <<'PY'
import json, os, random, select, socket, statistics, subprocess, sys, time
work, runs, keys = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])

def connect(path, seconds=10):
    end = time.monotonic() + seconds
    while True:
        try:
            s = socket.socket(socket.AF_UNIX); s.connect(path); return s
        except OSError:
            if time.monotonic() > end: raise
            time.sleep(.002)

class Serial:
    def __init__(self, sock, log):
        self.s, self.buf, self.lines, self.log = sock, b'', [], log
    def pump(self, timeout):
        r, _, _ = select.select([self.s], [], [], max(timeout, 0))
        if not r: return
        d = self.s.recv(65536)
        now = time.monotonic()
        if not d: raise EOFError('serial closed')
        self.log.write(d)
        self.buf += d.replace(b'\0', b'')
        while b'\n' in self.buf:
            l, self.buf = self.buf.split(b'\n', 1)
            self.lines.append((now, l.decode('utf-8', 'replace').rstrip('\r')))
    def wait(self, text, seconds, after=0):
        """The time the first line containing `text` past index `after` came."""
        end = time.monotonic() + seconds
        while True:
            for i in range(after, len(self.lines)):
                if text in self.lines[i][1]: return self.lines[i][0], i + 1
            left = end - time.monotonic()
            if left <= 0: return None, after
            self.pump(left)

def qmp(path):
    s = connect(path)
    f = s.makefile('rw')
    f.readline()
    f.write(json.dumps({'execute': 'qmp_capabilities'}) + '\n'); f.flush(); f.readline()
    return s, f

# input-send-event, not send-key: send-key queues the press and a timed
# release in QEMU's input queue, and a press can wait there behind the last
# key's release; this one goes to the PS/2 keyboard as it is sent.
def key(qf, down):
    qf.write(json.dumps({'execute': 'input-send-event', 'arguments': {'events': [
        {'type': 'key', 'data': {'down': down, 'key': {'type': 'qcode', 'data': 'a'}}}]}}) + '\n')
    qf.flush()

def one(side, run):
    tag = f'{side}{run}'
    args = open(f'{work}/{side}.args', 'rb').read().split(b'\0')[:-1]
    ser_p, qmp_p = f'{work}/{tag}.ser', f'{work}/{tag}.qmp'
    for p in (ser_p, qmp_p):
        if os.path.exists(p): os.unlink(p)
    q = subprocess.Popen(['qemu-system-x86_64', *[a.decode() for a in args],
                          '-display', 'none', '-serial', f'unix:{ser_p},server=on,wait=on',
                          '-qmp', f'unix:{qmp_p},server=on,wait=off'],
                         stdout=open(f'{work}/{tag}.qemu', 'wb'), stderr=subprocess.STDOUT)
    log = open(f'{work}/{tag}.serial', 'wb')
    try:
        ser = Serial(connect(ser_p), log)
        t0 = time.monotonic()            # the guest starts once the line is connected
        t, idx = ser.wait('keylat: ready', 90)
        if t is None: return None, [], 'no "keylat: ready" in 90 s'
        boot = (t - t0) * 1000
        # Let the boot's tail settle (the launcher, the first frames).
        end = time.monotonic() + 2
        while time.monotonic() < end: ser.pump(end - time.monotonic())
        idx = len(ser.lines)
        qs, qf = qmp(qmp_p)
        lat, missed, inner = [], 0, []
        for k in range(keys):
            time.sleep(random.uniform(.040, .090))
            while True:                   # drain what came meanwhile
                r, _, _ = select.select([ser.s], [], [], 0)
                if not r: break
                ser.pump(0)
            idx = len(ser.lines)
            ts = time.monotonic()
            key(qf, True)
            t, idx = ser.wait('keylat: shown', 1.0, idx)
            key(qf, False)
            if t is None: missed += 1; continue
            lat.append((t - ts) * 1000)
            l = ser.lines[idx - 1][1]           # causticos says its own part: key in hand to frame shown
            if 'us=' in l: inner.append(int(l.split('us=')[1]) / 1000)
        qs.close()
        why = f'{missed} keys never shown' if missed else ''
        if inner: why += f'  (in the window: key to shown median {statistics.median(inner):.2f} ms)'
        return boot, lat, why
    finally:
        q.kill(); q.wait(); log.close()

res = {'cos': ([], []), 'linux': ([], [])}
for run in range(runs):
    for side in ('cos', 'linux'):
        boot, lat, why = one(side, run)
        b = f'{boot:7.0f} ms' if boot is not None else '      -'
        m = f'median {statistics.median(lat):6.2f} ms' if lat else 'no keys'
        print(f'{side:5} run {run}: boot {b}  key {m}  {why}', flush=True)
        if boot is not None: res[side][0].append(boot)
        res[side][1].extend(lat)

def pct(v, p):
    v = sorted(v); return v[min(len(v) - 1, int(p * len(v)))]
print()
print(f'{"":10}{"causticos":>14}{"linux":>14}')
cb, lb = res['cos'][0], res['linux'][0]
if cb and lb:
    print(f'{"boot med":10}{statistics.median(cb):11.0f} ms{statistics.median(lb):11.0f} ms')
for name, p in (('key p50', .5), ('key p90', .9), ('key p99', .99)):
    cl, ll = res['cos'][1], res['linux'][1]
    if cl and ll: print(f'{name:10}{pct(cl, p):11.2f} ms{pct(ll, p):11.2f} ms')
PY
