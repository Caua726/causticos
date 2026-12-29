#!/usr/bin/env bash
# test-ioring.sh — the async ring (kernel/ipc/ioring.cst) from a program:
# userspace/tests/ringtest.cse as /init, on 1, 2 and 4 cpus under KVM. Each boot
# must say "ringtest: PASS"; a FAIL, a kernel panic or 60 s of nothing fails.
#
#   SMPS="2" scripts/test-ioring.sh
set -euo pipefail
cd "$(dirname "$0")/.."
SMPS="${SMPS:-1 2 4}"
OUT=$(mktemp -d "${TMPDIR:-/tmp}/causticos-ioring.XXXXXX")
(cd userspace && caustic-mk build ringtest >/dev/null)
bash scripts/mkiso.sh --profile base --init ringtest \
    --add userspace/build/ringtest.cse --out "$OUT/ring.iso" >/dev/null
STATUS=0
for smp in $SMPS; do
    log="$OUT/smp$smp.log"
    : > "$log"
    qemu-system-x86_64 -machine q35 -accel kvm -cpu host -m 256M -smp "$smp" \
        -display none -no-reboot -nodefaults -vga std \
        -cdrom "$OUT/ring.iso" -boot d -serial "file:$log" &
    q=$!
    deadline=$((SECONDS + 60))
    while [ $SECONDS -lt $deadline ]; do
        if grep -aqE 'ringtest: (PASS|FAIL)|EXCEPTION|PANIC|panic' "$log"; then break; fi
        sleep 0.05
    done
    kill -9 $q 2>/dev/null || true; wait $q 2>/dev/null || true
    { grep -a 'ringtest:' "$log" || true; } | tr -d '\000' | sed "s/^/  smp$smp /"
    if grep -aq 'ringtest: PASS' "$log"; then echo "  smp$smp: PASS"
    else
        echo "  smp$smp: FAIL ($log)"
        { grep -aE 'EXCEPTION|PANIC|panic' "$log" || true; } | tr -d '\000' | head -5
        STATUS=1
    fi
done
[ "$STATUS" = 0 ] && echo "=== ioring: PASS ===" || echo "=== ioring: FAIL (logs in $OUT) ==="
exit "$STATUS"
