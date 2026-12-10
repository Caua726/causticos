#!/usr/bin/env bash
# The power button takes the machine down through whoever listens for it.
#
# A process listens by holding an EVENT_POWER queue (SYS_EVENT_SUBSCRIBE); the
# kernel tells it with a record and lets it shut down gracefully, and with
# nobody holding one it cuts the power at once. It used to decide "somebody is
# listening" from who had polled SYS_POWER_PENDING in the last second (bugs.md
# N126). Three machines, each pressed through QEMU's ACPI power button:
#
#   desktop  the compositor listens: the WM closes the windows, then the
#            compositor powers off.
#   shell    the boot shell listens: it saves the command history, then powers
#            off — the line typed before the press is on the disk afterwards.
#   nobody   /init is a program that never listens: the power goes at once.
#
# The kernel says on the serial line which way it went; each machine has to
# switch itself off, never be killed for hanging.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-powerbtn.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "power-button: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

fail() { # $1 tag, $2 why
    KEEP=1
    echo "FAIL ($1): $2"
    tr -d '\000' < "$WORK/$1.log" | grep -a -E '^(power|acpi):|shutdown|no power events|ready' | tail -15
    exit 1
}

# A program that sleeps forever and never subscribes: the "nobody" /init.
caustic -q --target=caustic-x86_64 userspace/tests/sleeper.cst -o "$WORK/sleeper.cse"
"$PY" scripts/mkroot.py --profile desktop --img "$WORK/desktop.img" -q
cp "$WORK/desktop.img" "$WORK/launcher.img"
"$PY" scripts/mkroot.py --profile shell   --img "$WORK/shell.img" -q
"$PY" scripts/mkroot.py --profile shell   --img "$WORK/nobody.img" --add "$WORK/sleeper.cse:/init.cse" -q

# ROOTED_ISO lets a caller hand us one that is already built: test-userspace.sh
# builds one for every test it runs at once. root= makes the kernel mount the
# disk rather than the live root inside the ISO.
ISO="${ROOTED_ISO:-$WORK/boot.iso}"
if [[ -z "${ROOTED_ISO:-}" ]]; then
    bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null
fi

run_case() { # tag, ready marker, text typed before the press ("" for none), "nopress" to let the text do it
    local tag="$1" ready="$2" typed="$3" press="${4:-press}"
    QEMU_ISO="$ISO"
    QEMU_DISK="$WORK/$tag.img"
    QEMU_MEM=256M
    QEMU_SMP=2
    QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
    QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18994}"
    source scripts/qemu-args.sh
    qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/$tag.qmp,server,nowait" \
        -serial stdio -display none > "$WORK/$tag.log" 2>&1 &
    QPID=$!
    local rc=0
    "$PY" - "$WORK/$tag" "$ready" "$typed" "${TOUT:-90}" "$press" <<'PY' || rc=$?
import json, socket, sys, time
base, ready, typed, tout, press = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), sys.argv[5]

def serial():
    with open(base + '.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')

end = time.time() + tout
while ready not in serial():
    if time.time() > end:
        print(f'the guest never printed "{ready}"'); sys.exit(1)
    time.sleep(.1)
time.sleep(2)

s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(15)
s.connect(base + '.qmp')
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

qmp('qmp_capabilities')
QCODE = {' ': 'spc', '\n': 'ret'}
for ch in typed:
    qmp('send-key', {'keys': [{'type': 'qcode', 'data': QCODE.get(ch, ch)}], 'hold-time': 10})
    time.sleep(.04)
if typed:
    time.sleep(1.5)
if press == 'press':
    qmp('system_powerdown')
PY
    [[ "$rc" = 0 ]] || fail "$tag" "the press could not be made"
    # It has to go down by itself, well inside the kernel's own 15 s deadline.
    local deadline=$((SECONDS + 12))
    while kill -0 "$QPID" 2>/dev/null && (( SECONDS < deadline )); do sleep .1; done
    if kill -0 "$QPID" 2>/dev/null; then fail "$tag" "the machine was still on 12 s after the press"; fi
    wait "$QPID" 2>/dev/null || true
    QPID=''
    tr -d '\000' < "$WORK/$tag.log" > "$WORK/$tag.clean"
    grep -q 'acpi: poweroff (S5)' "$WORK/$tag.clean" || fail "$tag" "the machine stopped without powering off"
    if grep -q 'power: a listener did not answer' "$WORK/$tag.clean"; then
        fail "$tag" "the listener never answered; the kernel's deadline took it down"
    fi
}

echo "--- desktop: the compositor listens"
run_case desktop 'wm: ready' ''
grep -q '^power: told the listeners n=1' "$WORK/desktop.clean" || fail desktop "the kernel did not tell the desktop"
grep -q '^comp: shutdown -> poweroff' "$WORK/desktop.clean" || fail desktop "the desktop did not shut down"
echo "  told the desktop, and it switched the machine off itself"

echo "--- launcher: a terminal program opened from it runs (poweroff, confirmed)"
run_case launcher 'wm: ready' $'pow\n\n' nopress
grep -q '^comp: shutdown -> poweroff' "$WORK/launcher.clean" || fail launcher "the launcher's poweroff did not reach the desktop"
echo "  the launcher ran poweroff in a terminal, and the desktop switched off"

echo "--- shell: the boot shell listens"
run_case shell 'shell: ready' $'echo saved before the button\n'
grep -q '^power: told the listeners n=1' "$WORK/shell.clean" || fail shell "the kernel did not tell the shell"
"$PY" - "$WORK/shell.img" <<'PY' || fail shell "the command typed before the press is not in /var/history"
import sys
sys.path.insert(0, 'scripts')
import fat32
f, bpb = fat32.open_image(sys.argv[1])
e = fat32.lookup(f, bpb, '/var/history')
sys.exit(0 if e and b'echo saved before the button' in fat32.read_file(f, bpb, e[0], e[2]) else 1)
PY
echo "  told the shell, and it saved the history before switching off"

echo "--- nobody: /init never listens"
run_case nobody 'launched pid=' ''
grep -q '^power: nobody listens for it; going down now' "$WORK/nobody.clean" || fail nobody "the kernel did not see that nobody listens"
echo "  nobody listening, so the power went at once"

echo '=== power-button: PASS (the desktop and the boot shell shut down gracefully; with nobody listening the power goes at once) ==='
