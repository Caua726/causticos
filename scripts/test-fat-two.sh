#!/usr/bin/env bash
# Two FAT32 volumes mounted at once keep to themselves (bugs.md N134).
#
# One boot with a second disk mounted at /d2 and the `selftest` word, then a
# power-off and a look at both images from the host:
#
#   - the kernel's own check (fat32_test.self_test_two): the same first cluster
#     on both, read in turns; a FAT entry that differs; a batch on one volume.
#   - two different programs of one size at one first cluster, one per disk, run
#     from the shell: each prints its own text. A cache keyed by the cluster
#     alone runs the first one twice.
#   - df describes the root, whatever else is mounted: the disks differ in size.
#   - fsck.fat -n is clean on both, and /same.txt on each holds that volume's
#     bytes.
#
# Then `mount=` that cannot work: each of these has to say why on serial and the
# boot has to reach its ready marker, on a disk root and on the live desktop.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-fat2.XXXXXX")
KEEP="${KEEP:-0}"
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    if [[ "$KEEP" = 0 ]]; then rm -rf "$WORK";
    else echo "fat-two: artifacts kept in $WORK"; fi
}
trap cleanup EXIT

command -v fsck.fat >/dev/null || { echo "fat-two: fsck.fat (dosfstools) is needed"; exit 1; }

fail() { # $1 tag, $2 why
    KEEP=1
    echo "FAIL ($1): $2"
    if [[ -f "$WORK/$1.log" ]]; then
        tr -d '\000' < "$WORK/$1.log" | grep -a -E '^(fat32|vfs|root|cmdline|power|acpi):|fat32.test: (TWO|two|wanted)|panic|#PF|#GP' | tail -25
    fi
    exit 1
}

for v in a b; do
    cat > "$WORK/prog$v.cst" <<CST
use "std/causticos/prog.cst" as prog;
fn main(argc as i64, argv as *u8) as i32 {
    prog.outs("program-on-volume-$v\n");
    return 0;
}
CST
    caustic -q --target=caustic-x86_64 "$WORK/prog$v.cst" -o "$WORK/prog$v.cse"
done
"$PY" scripts/mkroot.py --profile shell --img "$WORK/d0.img" --add "$WORK/proga.cse:/prog.cse" -q
"$PY" scripts/mkroot.py --profile shell --img "$WORK/d1.img" --size 48M --label VOLUME2 \
    --add "$WORK/progb.cse:/prog.cse" -q
# Not a filesystem at all, the same size as a small disk.
truncate -s 40M "$WORK/blank.img"

# The premise of the program check: one first cluster, one size, other bytes.
"$PY" - "$WORK/d0.img" "$WORK/d1.img" <<'PY' || fail premise "the two programs do not share a first cluster and a size"
import sys
sys.path.insert(0, 'scripts')
import fat32
found = []
for path in sys.argv[1:]:
    f, bpb = fat32.open_image(path)
    first, attr, size = fat32.lookup(f, bpb, '/prog.cse')
    found.append((first, size, fat32.read_file(f, bpb, first, size)))
print(f'  /prog.cse: first cluster {found[0][0]}, {found[0][1]} bytes, on both disks')
sys.exit(0 if found[0][:2] == found[1][:2] and found[0][2] != found[1][2] else 1)
PY

iso() { # out, profile, live|no-live, cmdline
    local args=(--profile "$2" --cmdline "$4" --out "$1")
    [[ "$3" = no-live ]] && args+=(--no-live)
    bash scripts/mkiso.sh "${args[@]}" >/dev/null
}

start_qemu() { # tag, iso, disk, second disk ("" for none)
    QEMU_ISO="$2"
    QEMU_DISK="$3"
    QEMU_DISK2="$4"
    QEMU_MEM=256M
    QEMU_SMP=2
    QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
    QEMU_HTTPD_PORT=18996
    source scripts/qemu-args.sh
    qemu-system-x86_64 "${QEMU_ARGS[@]}" -qmp "unix:$WORK/$1.qmp,server,nowait" \
        -serial stdio -display none > "$WORK/$1.log" 2>&1 &
    QPID=$!
}

stop_qemu() {
    kill -9 "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=''
}

# ── The boot with two volumes ─────────────────────────────────────────────
echo "--- two volumes: root=ahci-p0 mount=ahci-p1:/d2 selftest"
iso "$WORK/two.iso" shell no-live 'root=ahci-p0 mount=ahci-p1:/d2 selftest'
start_qemu two "$WORK/two.iso" "$WORK/d0.img" "$WORK/d1.img"
rc=0
"$PY" - "$WORK/two" "$WORK/d0.img" "${TOUT:-90}" <<'PY' || rc=$?
import json, socket, sys, time
sys.path.insert(0, 'scripts')
import fat32
base, root_img, tout = sys.argv[1], sys.argv[2], float(sys.argv[3])

def serial():
    with open(base + '.log', 'rb') as f:
        return f.read().replace(b'\0', b'').decode('utf-8', 'replace')

end = time.time() + tout
for mark in ('fat32.test: TWO VOLUMES PASS', 'shell: ready', 'vfs: mounted /d2'):
    while mark not in serial():
        if 'TWO VOLUMES FAIL' in serial():
            print('the kernel test failed'); sys.exit(1)
        if time.time() > end:
            print(f'the guest never printed "{mark}"'); sys.exit(1)
        time.sleep(.1)
time.sleep(1)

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
KEYS = {' ': ['spc'], '\n': ['ret'], '/': ['slash'], '.': ['dot'], '>': ['shift', 'dot']}

def type_line(line):
    for ch in line + '\n':
        keys = KEYS.get(ch, [ch])
        qmp('send-key', {'keys': [{'type': 'qcode', 'data': k} for k in keys], 'hold-time': 10})
        time.sleep(.04)

def wait_file(name):
    end = time.time() + 15
    while time.time() < end:
        vol, bpb = fat32.open_image(root_img)
        found = fat32.lookup(vol, bpb, name)
        if found is not None and found[2] > 0:
            return
        time.sleep(.2)
    print(f'{name} never appeared on the root'); sys.exit(1)

# The root's program first, so it is in the image cache when /d2's is asked for.
for line, out in (('/prog > /o1.txt', '/o1.txt'),
                  ('/d2/prog > /o2.txt', '/o2.txt'),
                  ('/prog > /o3.txt', '/o3.txt'),
                  ('df > /df.txt', '/df.txt')):
    type_line(line)
    wait_file(out)
time.sleep(1)
qmp('system_powerdown')
PY
[[ "$rc" = 0 ]] || fail two "the boot did not get as far as the power button"
deadline=$((SECONDS + 15))
while kill -0 "$QPID" 2>/dev/null && (( SECONDS < deadline )); do sleep .1; done
if kill -0 "$QPID" 2>/dev/null; then fail two "the machine was still on 15 s after the press"; fi
wait "$QPID" 2>/dev/null || true
QPID=''
tr -d '\000' < "$WORK/two.log" > "$WORK/two.clean"
grep -q 'acpi: poweroff (S5)' "$WORK/two.clean" || fail two "the machine stopped without powering off"
grep -q 'fat32: volume on ahci-p1 mounted at /d2' "$WORK/two.clean" || fail two "no line names the volume at /d2"
echo "  kernel test: $(grep -a 'TWO VOLUMES' "$WORK/two.clean")"

"$PY" - "$WORK/d0.img" "$WORK/d1.img" <<'PY' || fail two "what the host reads back is wrong"
import sys
sys.path.insert(0, 'scripts')
import fat32
root, second = sys.argv[1:3]
vol, bpb = fat32.open_image(root)

def text(v, b, name):
    first, attr, size = fat32.lookup(v, b, name)
    return fat32.read_file(v, b, first, size)

want = {'/o1.txt': b'program-on-volume-a\n',
        '/o2.txt': b'program-on-volume-b\n',
        '/o3.txt': b'program-on-volume-a\n'}
for name, expected in want.items():
    got = text(vol, bpb, name)
    if got != expected:
        print(f'{name}: expected {expected!r}, got {got!r}')
        sys.exit(1)
    print(f'  {name}: {got.decode().strip()}')

# df, in KiB: the root's size, which is not the second disk's.
df = text(vol, bpb, '/df.txt').decode().splitlines()[1].split()
vol2, bpb2 = fat32.open_image(second)
kib = fat32.cluster_count(bpb) * fat32.cluster_bytes(bpb) // 1024
kib2 = fat32.cluster_count(bpb2) * fat32.cluster_bytes(bpb2) // 1024
if int(df[2]) != kib or kib == kib2:
    print(f'df says {df[2]} KiB; the root has {kib}, the second disk {kib2}')
    sys.exit(1)
print(f'  df: {kib} KiB, the root (the second disk has {kib2})')

# The bytes self_test_two wrote, read past the kernel.
def byte(tag, off):
    return (off + (off >> 8) + tag) & 0xFF
for path, v, b, tag in ((root, vol, bpb, 0x41), (second, vol2, bpb2, 0xB7)):
    got = text(v, b, '/same.txt')
    if got != bytes(byte(tag, i) for i in range(len(got))) or len(got) != 66048:
        print(f'{path}: /same.txt does not hold its own bytes')
        sys.exit(1)
print('  /same.txt: each disk holds its own bytes')
PY
for img in d0 d1; do
    if ! out=$(fsck.fat -n "$WORK/$img.img" 2>&1); then
        KEEP=1
        echo "$out"
        fail two "fsck.fat -n is not clean on $img"
    fi
    echo "  fsck.fat -n $img: clean"
done

# ── mount= that cannot work, and one on the live desktop ──────────────────
boot_case() { # tag, iso, disk, second disk, ready marker, wanted serial line
    local tag="$1" ready="$5" want="$6"
    start_qemu "$tag" "$2" "$3" "$4"
    local deadline=$((SECONDS + ${TOUT:-90})) seen=0 raw
    while kill -0 "$QPID" 2>/dev/null && (( SECONDS < deadline )); do
        raw="$(tr -d '\000' < "$WORK/$tag.log")"
        if [[ "$raw" == *"$ready"* && "$raw" == *"$want"* ]]; then seen=1; break; fi
        sleep .1
    done
    stop_qemu
    [[ "$seen" = 1 ]] || fail "$tag" "wanted '$want' and '$ready' on serial"
    echo "  $tag: $want ... $ready"
}

# A root disk fresh from mkroot, since the first boot wrote to d0.
"$PY" scripts/mkroot.py --profile shell --img "$WORK/r.img" -q
echo "--- mount= refused on a disk root: the boot goes on"
iso "$WORK/nope.iso" shell no-live 'root=ahci-p0 mount=nope:/d2'
boot_case nope "$WORK/nope.iso" "$WORK/r.img" "" 'shell: ready' 'fat32: mount=nope:/d2: device not found'
iso "$WORK/same.iso" shell no-live 'root=ahci-p0 mount=ahci-p0:/d2'
boot_case same "$WORK/same.iso" "$WORK/r.img" "" 'shell: ready' 'fat32: mount=ahci-p0:/d2: that device is the root'
iso "$WORK/blank.iso" shell no-live 'root=ahci-p0 mount=ahci-p1:/d2'
boot_case blank "$WORK/blank.iso" "$WORK/r.img" "$WORK/blank.img" 'shell: ready' 'fat32: mount=ahci-p1:/d2: no FAT32 volume'
iso "$WORK/nopath.iso" shell no-live 'root=ahci-p0 mount=ahci-p1'
boot_case nopath "$WORK/nopath.iso" "$WORK/r.img" "$WORK/d1.img" 'shell: ready' 'fat32: mount=ahci-p1:: want DEV:/PATH'

echo "--- the live desktop, with and without the disk it names"
iso "$WORK/live.iso" desktop live 'mount=ahci-p0:/d2'
boot_case live "$WORK/live.iso" "$WORK/r.img" "" 'wm: ready' 'fat32: volume on ahci-p0 mounted at /d2'
iso "$WORK/livenope.iso" desktop live 'mount=nope:/d2'
boot_case livenope "$WORK/livenope.iso" "" "" 'wm: ready' 'fat32: mount=nope:/d2: device not found'

echo '=== fat-two: PASS (two volumes kept to themselves; mount= refusals keep booting) ==='
