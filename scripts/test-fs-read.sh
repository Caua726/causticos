#!/usr/bin/env bash
# test-fs-read.sh — every byte a program reads off the FAT32 disk is the byte
# that was written there.
#
# vfs_read reads clusters that follow each other on the disk in one request
# (fat32_vol.run_read) instead of one request per cluster. This checks the data
# that path hands back, on a real AHCI disk (root=ahci-p0) with 512-byte
# clusters, the layout where a run is longest:
#
#   - files of every awkward size around a cluster (512 B) and a run (64 KiB),
#     up to 1 MiB, written onto the image from the host;
#   - two files the guest grows by alternate appends (`>>`), so their cluster
#     chains interleave and a run has to stop at every jump;
#   - a read from an offset that is not a cluster boundary (tail -c +1001).
#
# The guest hashes them with md5sum into files on the disk; the host lifts those
# off the image and compares them with hashes of what it wrote. The shell's
# output goes to a framebuffer nobody reads, so the disk is the only verdict.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

[ -f build/causticos.iso ] || { echo "build/causticos.iso missing"; exit 1; }
[ -f userspace/build/md5sum.cse ] || { echo "userspace not built"; exit 1; }

WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-fsread.XXXXXX")
DISK="$WORK/disk.img"
GOT="$WORK/got.txt"
SIZES="1 511 512 513 4095 4096 4097 65535 65536 65537 131073 300007 1048583"

"$PY" - "$WORK" $SIZES <<'PY'
import random, sys
work = sys.argv[1]
for k, n in enumerate(sys.argv[2:]):
    r = random.Random(1000 + k)
    open(f'{work}/f{k:02d}.bin', 'wb').write(bytes(r.getrandbits(8) for _ in range(int(n))))
PY
ADDS=()
k=0
for n in $SIZES; do
    f=$(printf 'f%02d.bin' $k)
    ADDS+=(--add "$WORK/$f:/$f")
    k=$((k + 1))
done
"$PY" scripts/mkroot.py --profile shell --img "$DISK" -q "${ADDS[@]}"

ISO="$WORK/boot.iso"
bash scripts/mkiso.sh --no-live --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null

MON="$WORK/mon.sock"
LOG="$WORK/serial.log"
QEMU_ISO="$ISO"
QEMU_DISK="$DISK"
QEMU_MEM=256M
QEMU_SMP="${QEMU_SMP:-1}"
QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
QEMU_HTTPD_PORT="${QEMU_HTTPD_PORT:-18997}"
source scripts/qemu-args.sh
: > "$LOG"
qemu-system-x86_64 "${QEMU_ARGS[@]}" -monitor "unix:$MON,server,nowait" \
    -serial stdio -display none > "$LOG" 2>&1 &
QPID=$!
cleanup() {
    kill -9 $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true
    echo "fs-read: artifacts kept in $WORK"
}
trap cleanup EXIT

mon() { printf '%s\n' "$1" | socat - "unix-connect:$MON" >/dev/null 2>&1 || true; }

for _ in $(seq 1 300); do
    if tr -d '\000' < "$LOG" | grep -qE "shell: (netd up|no netd)"; then break; fi
    kill -0 $QPID 2>/dev/null || { echo "FAIL: the guest died"; tail -20 "$LOG"; exit 1; }
    sleep 0.1
done
sleep 1

key_of() {
    case "$1" in
        [a-z0-9]) printf '%s' "$1" ;;
        ' ') printf 'spc' ;;
        '-') printf 'minus' ;;
        '/') printf 'slash' ;;
        '.') printf 'dot' ;;
        '>') printf 'shift-dot' ;;
        '|') printf 'shift-backslash' ;;
        '&') printf 'shift-7' ;;
        '+') printf 'shift-equal' ;;
        *)  echo "no key name for '$1'" >&2; exit 1 ;;
    esac
}
type_line() {
    echo "typing: $1"
    local i
    for (( i=0; i<${#1}; i++ )); do mon "sendkey $(key_of "${1:$i:1}")"; done
    mon "sendkey ret"
}
wait_for_file() {
    local name="$1" i
    for (( i=0; i<300; i++ )); do
        sleep 0.2
        if "$PY" scripts/fat32.py "$DISK" get "$name" "$GOT" >/dev/null 2>&1; then return 0; fi
        kill -0 $QPID 2>/dev/null || return 1
    done
    return 1
}

# Interleaved appends: fa and fb take clusters turn about. Each is typed only
# once the one before has finished (its marker is on the disk): a line typed
# while a job starts or ends was once lost on the way in (1 run in 9, one
# command process missing), which is an input-delivery question, not the read
# path this test is about.
for r in 1 2 3; do
    type_line "seq 1 3000 >> /fa.txt && touch /a$r"
    wait_for_file "a$r" || { echo "FAIL: append $r to fa never finished"; exit 1; }
    type_line "seq 5 2000 >> /fb.txt && touch /b$r"
    wait_for_file "b$r" || { echo "FAIL: append $r to fb never finished"; exit 1; }
done

FILES=""
k=0
for n in $SIZES; do FILES="$FILES /$(printf 'f%02d.bin' $k)"; k=$((k + 1)); done
type_line "md5sum$FILES /fa.txt /fb.txt > /sums.txt && touch /summed"
wait_for_file summed || { echo "FAIL: md5sum never finished"; tail -20 "$LOG"; exit 1; }
"$PY" scripts/fat32.py "$DISK" get sums.txt "$WORK/sums.txt" >/dev/null
type_line "tail -c +1001 /f12.bin | md5sum > /tail.txt && touch /tailed"
wait_for_file tailed || { echo "FAIL: tail | md5sum never finished"; exit 1; }
"$PY" scripts/fat32.py "$DISK" get tail.txt "$WORK/tail.txt" >/dev/null

# The write side: copies made by the guest, lifted off the image and compared
# byte for byte — a contiguous 1 MiB file and a fragmented one. The copy of the
# big file is timed (from Enter to its marker on the disk, 0.2 s polling).
T0=$(date +%s.%N)
type_line "cp /f12.bin /c12.bin && touch /copied"
wait_for_file copied || { echo "FAIL: cp of the 1 MiB file never finished"; exit 1; }
T1=$(date +%s.%N)
echo "FS_COPY_1MIB_S=$(echo "$T1 - $T0" | bc -l | cut -c1-5)"
type_line "cp /fa.txt /ca.txt && touch /copied2"
wait_for_file copied2 || { echo "FAIL: cp of the fragmented file never finished"; exit 1; }
# A listing, a new entry in the same directory, a listing again: the second has
# to see the new name (the directory cluster a listing holds is dropped by any
# write to it), the first must not.
type_line "ls / > /ls1.txt && touch /x1 && ls / > /ls2.txt && touch /listed"
wait_for_file listed || { echo "FAIL: the listings never finished"; exit 1; }
"$PY" scripts/fat32.py "$DISK" get ls1.txt "$WORK/ls1.txt" >/dev/null
"$PY" scripts/fat32.py "$DISK" get ls2.txt "$WORK/ls2.txt" >/dev/null
"$PY" scripts/fat32.py "$DISK" get c12.bin "$WORK/c12.bin" >/dev/null
"$PY" scripts/fat32.py "$DISK" get ca.txt "$WORK/ca.txt" >/dev/null

"$PY" - "$WORK" $SIZES <<'PY'
import hashlib, sys
work = sys.argv[1]
want = {}
for k, n in enumerate(sys.argv[2:]):
    want[f'/f{k:02d}.bin'] = hashlib.md5(open(f'{work}/f{k:02d}.bin', 'rb').read()).hexdigest()
seq = lambda a, b: ''.join(f'{i}\n' for i in range(a, b + 1)).encode()
want['/fa.txt'] = hashlib.md5(seq(1, 3000) * 3).hexdigest()
want['/fb.txt'] = hashlib.md5(seq(5, 2000) * 3).hexdigest()
got = {}
for line in open(f'{work}/sums.txt').read().splitlines():
    h, _, name = line.partition('  ')
    got[name] = h
bad = 0
for name, h in want.items():
    if got.get(name) != h:
        print(f'FAIL: {name}: guest md5 {got.get(name)} != host {h}')
        bad = 1
    else:
        print(f'  ok   {name}')
tail = hashlib.md5(open(f'{work}/f12.bin', 'rb').read()[1000:]).hexdigest()
t = open(f'{work}/tail.txt').read().split()[0]
if t != tail:
    print(f'FAIL: tail -c +1001 /f12.bin: guest md5 {t} != host {tail}'); bad = 1
else:
    print('  ok   tail -c +1001 /f12.bin (read from a non-cluster offset)')
if open(f'{work}/c12.bin', 'rb').read() != open(f'{work}/f12.bin', 'rb').read():
    print('FAIL: /c12.bin (guest cp of the 1 MiB file) differs from the original'); bad = 1
else:
    print('  ok   /c12.bin written by the guest, byte for byte')
seq = lambda a, b: ''.join(f'{i}\n' for i in range(a, b + 1)).encode()
if open(f'{work}/ca.txt', 'rb').read() != seq(1, 3000) * 3:
    print('FAIL: /ca.txt (guest cp of the fragmented file) differs'); bad = 1
else:
    print('  ok   /ca.txt written by the guest from a fragmented source, byte for byte')
l1 = open(f'{work}/ls1.txt').read().split(); l2 = open(f'{work}/ls2.txt').read().split()
if 'x1' in l1 or 'x1' not in l2 or 'ls1.txt' not in l2:
    print('FAIL: listing before/after a new entry:', 'x1' in l1, 'x1' in l2, 'ls1.txt' in l2); bad = 1
else:
    print('  ok   a listing after a new entry in the same directory shows it; the one before does not')
sys.exit(bad)
PY
echo "=== fs-read: PASS (every byte read back is the byte written) ==="
