#!/bin/bash
# bench-vs-linux.sh — future.md §4.7: the speed battery, causticos against Linux
# on the same machine.
#
# Both run as guests of the same QEMU, with the same machine, cpu model, cpu
# count and memory, under KVM: causticos boots its ISO with benchc as /init,
# Linux boots the host's own kernel with a two-file initramfs (benchl as /init,
# and /true). Each prints one line per operation; this puts them side by side.
#
#   scripts/bench-vs-linux.sh                 smp 1 and smp 2
#   SMPS="2" scripts/bench-vs-linux.sh        only smp 2
#   LINUX_KERNEL=/path/vmlinuz scripts/...    another Linux
#
# "boot" is from starting QEMU to the battery's first line. It is not the same
# path on the two sides and is labelled for what it is: causticos goes through
# the firmware and Limine from a CD, Linux is handed to QEMU directly
# (-kernel), which skips its bootloader. The desktop's own boot is measured by
# scripts/bench-desktop.sh.
#
# The port rows set causticos' port call against Linux's pipe round trip: the
# IPC each system offers its services, not the same mechanism.
#
# A run is a measurement, not a verdict: the script fails only when a side does
# not finish (no "bench: DONE").
set -e
cd "$(cd "$(dirname "$0")/.." && pwd)"

SMPS="${SMPS:-1 2}"
MEM="${MEM:-256M}"
LINUX_KERNEL="${LINUX_KERNEL:-/usr/lib/modules/$(uname -r)/vmlinuz}"
OUT=build/bench
mkdir -p "$OUT/initramfs"

[ -r "$LINUX_KERNEL" ] || { echo "bench: no Linux kernel at $LINUX_KERNEL (set LINUX_KERNEL)"; exit 1; }
[ -e /dev/kvm ] || { echo "bench: needs /dev/kvm"; exit 1; }

# ---- causticos: benchc as /init ----
[ -f userspace/build/benchc.cse ] || { echo "bench: userspace/build/benchc.cse not built"; exit 1; }
bash scripts/mkiso.sh --profile base --init benchc \
    --add userspace/build/benchc.cse --add userspace/build/true.cse \
    --out "$OUT/bench.iso" >/dev/null

# ---- Linux: a static benchl as /init ----
musl-gcc -static -O2 -o "$OUT/initramfs/init" bench/linux/benchl.c -lpthread
printf 'int main(void){return 0;}\n' > "$OUT/true.c"
musl-gcc -static -O2 -o "$OUT/initramfs/true" "$OUT/true.c"
mkdir -p "$OUT/initramfs/dev" "$OUT/initramfs/proc"
(cd "$OUT/initramfs" && find . | cpio -o -H newc --quiet) > "$OUT/linux.cpio"

COMMON=(-machine q35 -accel kvm -cpu host -m "$MEM" -display none -no-reboot -nodefaults -vga std)

# run_one <log> <qemu args...>: boots, waits for DONE (or FAIL, or 120 s of
# nothing), prints the milliseconds from start to "bench: start".
run_one() {
    local log="$1"; shift
    : > "$log"
    local t0; t0=$(date +%s%N)
    qemu-system-x86_64 "${COMMON[@]}" -serial "file:$log" "$@" &
    local q=$! boot_ms=""
    local deadline=$((SECONDS + 120))
    while [ $SECONDS -lt $deadline ]; do
        if [ -z "$boot_ms" ] && grep -aq 'bench: start' "$log"; then
            boot_ms=$(( ($(date +%s%N) - t0) / 1000000 ))
        fi
        if grep -aqE 'bench: (DONE|FAIL)|EXCEPTION|panic' "$log"; then break; fi
        sleep 0.02
    done
    kill -9 $q 2>/dev/null || true; wait $q 2>/dev/null || true
    echo "${boot_ms:-?}"
}

# value <log> <name>: the median of one operation.
value() { grep -a "bench: $2 " "$1" | head -1 | sed -E 's/.*median_ns=([0-9]+).*/\1/'; }

fmt_ns() {
    local v="$1"
    if [ -z "$v" ]; then echo "-"; return; fi
    if [ "$v" -ge 10000000 ]; then echo "$((v / 1000000)) ms"
    elif [ "$v" -ge 10000 ]; then echo "$((v / 1000)) us"
    elif [ "$v" -ge 1000 ]; then printf '%d.%02d us\n' $((v / 1000)) $(( (v % 1000) / 10 ))
    else echo "$v ns"; fi
}

STATUS=0
for smp in $SMPS; do
    cl="$OUT/causticos-smp$smp.log"
    ll="$OUT/linux-smp$smp.log"
    cboot=$(run_one "$cl" -smp "$smp" -cdrom "$OUT/bench.iso" -boot d)
    lboot=$(run_one "$ll" -smp "$smp" -kernel "$LINUX_KERNEL" -initrd "$OUT/linux.cpio" \
        -append "console=ttyS0 quiet rdinit=/init")
    grep -aq 'bench: DONE' "$cl" || { echo "bench: causticos smp$smp did not finish ($cl)"; STATUS=1; }
    grep -aq 'bench: DONE' "$ll" || { echo "bench: Linux smp$smp did not finish ($ll)"; STATUS=1; }

    echo
    echo "=== smp $smp, $MEM, KVM (-cpu host); median of 7 rounds ==="
    printf '%-12s %12s %12s %9s\n' "op" "causticos" "Linux" "cos/linux"
    for op in syscall yield thread_rt proc_rt port_thread_rt port_proc_rt open_read read_4k ring_nop ring_read_4k stat stat_par spawn_wait mem_8m walk_64m; do
        # Linux has no port: its IPC round trip is the pipe's.
        lop="$op"
        case "$op" in port_thread_rt) lop=thread_rt ;; port_proc_rt) lop=proc_rt ;; esac
        c=$(value "$cl" "$op"); l=$(value "$ll" "$lop")
        ratio="-"
        if [ -n "$c" ] && [ -n "$l" ] && [ "$l" -gt 0 ]; then
            ratio=$(awk -v c="$c" -v l="$l" 'BEGIN { printf "%.2fx", c / l }')
        fi
        printf '%-12s %12s %12s %9s\n' "$op" "$(fmt_ns "$c")" "$(fmt_ns "$l")" "$ratio"
    done
    printf '%-12s %12s %12s   %s\n' "boot" "${cboot} ms" "${lboot} ms" "(QEMU start to first line; Linux skips the bootloader)"
done
exit $STATUS
