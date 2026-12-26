#!/usr/bin/env bash
# test-csl-data.sh — a library's data exists once, in the library, on the real loader.
#
# The sources live with the compiler, in tests/csl-data/, where its size checks are;
# only this kernel loads the result. A program writes the library's globals, reads
# them back through the library, and holds a library address in .data and in a custom
# section. runall spawns it, under a name it knows, at each -O level, and its exit
# code names what failed.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/portable.sh

SRC="$(cd "${CAUSTIC_DIR:-../Caustic}" && pwd)/tests/csl-data"
export CAUSTIC_LIB="${CAUSTIC_LIB:-$(dirname "$(dirname "$SRC")")}"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/causticos-csl-data.XXXXXX")
QPID=''
cleanup() {
    if [[ -n "$QPID" ]]; then
        kill -9 "$QPID" 2>/dev/null || true
        wait "$QPID" 2>/dev/null || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

caustic -q --target=caustic-x86_64 --shared --base=0x33000000 "$SRC/data_root.cst" -o "$WORK/libcsldata.csl"
ISO="$WORK/test.iso"
bash scripts/mkiso.sh --cmdline 'root=ahci-p0' --out "$ISO" >/dev/null

fails=0
for level in 0 1 2; do
    caustic -q "-O$level" --target=caustic-x86_64 -lcsldata "-L$WORK" "$SRC/data_prog.cst" -o "$WORK/prog.cse"
    "$PY" scripts/mkroot.py --profile base --init runall --img "$WORK/root.img" -q \
        --add "$WORK/prog.cse:/u64t.cse" --add "$WORK/libcsldata.csl:/lib/libcsldata.csl"
    QEMU_ISO="$ISO"
    QEMU_DISK="$WORK/root.img"
    QEMU_MEM=64M
    QEMU_SMP=1
    QEMU_ACCEL="${QEMU_ACCEL:-$(qemu_accel)}"
    QEMU_HTTPD_PORT=18994
    source scripts/qemu-args.sh
    : > "$WORK/serial.log"
    qemu-system-x86_64 "${QEMU_ARGS[@]}" -serial stdio -display none > "$WORK/serial.log" 2>&1 &
    QPID=$!
    DEADLINE=$((SECONDS + ${TOUT:-20}))
    while kill -0 "$QPID" 2>/dev/null && (( SECONDS < DEADLINE )); do
        if grep -aq 'runall: DONE' "$WORK/serial.log"; then break; fi
        sleep .1
    done
    kill -9 "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=''
    if grep -aq '^runall: <<< u64t exit=0[[:space:]]*$' "$WORK/serial.log"; then
        echo "csl-data: -O$level passed"
    else
        echo "csl-data: -O$level FAILED"
        grep -aE 'runall:|imgcache|unresolved|fault|PANIC' "$WORK/serial.log" | head -20 || true
        fails=$((fails + 1))
    fi
done
[[ "$fails" = 0 ]] || exit 1
echo '=== csl-data: PASS ==='
