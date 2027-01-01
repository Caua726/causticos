#!/usr/bin/env bash
# verify.sh — exercise boot paths and the interactive shell.
#
# Five boot gates use the SAME kernel binary the ISO ships:
#
#   live     the ISO alone, no disk on the bus. Proves the root travels
#            inside the image.
#   persist  a scratch FAT32 disk as the root, with `selftest`, exercising
#            AHCI and the FAT32 write path.
#   smoke    the live ISO with `smoke`: kernel memory, IPC, drivers, VFS,
#            and ring-3 test gauntlet.
#   uefi     the live ISO through OVMF, with firmware memory reclaimed.
#   nohpet   the smoke boot on a machine with no HPET: the clock is then the
#            ACPI PM timer, and the audio smoke's rate check is what fails
#            when that clock runs at the wrong speed.
#
# Every run also boots the shell on a scratch FAT32 root, types `ps`, a
# pipeline, and Ctrl+C through QEMU's keyboard, then checks the command output.
# `--interaction-only` isolates that real-input gate.
#
# And the installer (scripts/test-install.sh): the live ISO installs onto an
# empty disk, and the disk alone then boots by BIOS, UEFI and BIOS again, each
# boot reading what the last wrote to /var. `--install-only` runs just that.
#
# What the script this replaces got wrong, and why each is fixed here:
#
#   - It worked on build/disk.img — the same file the development flow uses — so
#     running it destroyed a seeded disk, and it failed outright while the
#     libvirt VM held that file open. Everything here lives under build/verify/
#     and is created per run, so it is safe to run with the VM up.
#   - It hardcoded an absolute `cd` to one machine's checkout.
#   - Its success marker was ALL PHASE-6 TESTS PASS: a FAT32 test standing in for
#     a boot gate. It never checked that /init was actually spawned, so a kernel
#     that mounted the disk and then failed to start userspace passed.
#   - RUN_SMOKE_INIT was a compile-time switch, so the suite ran on a DIFFERENT
#     BINARY from the one being shipped. The command line replaced it.
#   - -enable-kvm was unconditional, so the sweep simply failed on a machine
#     without KVM instead of falling back.
#
# Two things it got RIGHT are preserved deliberately: qemu is launched as a
# direct child (never wrapped in `timeout`, so the kill reaps qemu itself and
# releases the image lock — otherwise the next run inherits a locked file and
# reports a spurious timeout), and the serial log is stripped of NUL bytes before
# grep — the kernel's output used to interleave them (miscounted string lengths,
# now checked before every sweep), and a raw grep missed every marker.
set -uo pipefail

cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$(dirname "$0")")"

source "$(dirname "$0")/portable.sh"

SMPS="1,2,4"
RUNS=1
TOUT=25
GATES="live persist smoke uefi nohpet"
INTERACTION_ONLY=0
INSTALL=1
KEEP=0
USE_ACCEL=0

usage() {
    cat <<'EOF'
usage: caustic-mk run verify -- [options]

  --smp 1,2,4      cpu counts to sweep (default 1,2,4)
  --runs N         boots per cpu count (default 1 — raise it to hunt an
                   intermittent; the default answers 'is it broken', which
                   one boot per configuration already does)
  --timeout S      per-boot deadline in seconds (default 25)
  --live-only      only the live gate (no disk)
  --persist-only   only the persist gate (AHCI + FAT32 writes)
  --smoke-only     only the smoke gate (the in-kernel test gauntlet)
  --uefi-only      only the uefi gate (the live ISO through OVMF, at the desktop
                   profile's memory, 128M at least)
  --nohpet-only    only the nohpet gate (the smoke boot with no HPET)
  --interaction-only only the real shell interaction gate (ps, pipes, Ctrl+C)
  --install-only   only the install gate (live ISO onto a disk, then the disk
                   alone by BIOS and UEFI)
  --keep-logs      leave the serial logs in build/verify/ for inspection
  --kvm            use the host accelerator (default: TCG, so the sweep is
                   identical on every machine)
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --smp) SMPS="$2"; shift 2 ;;
        --runs) RUNS="$2"; shift 2 ;;
        --timeout) TOUT="$2"; shift 2 ;;
        --live-only) GATES="live"; INSTALL=0; shift ;;
        --persist-only) GATES="persist"; INSTALL=0; shift ;;
        --smoke-only) GATES="smoke"; INSTALL=0; shift ;;
        --uefi-only) GATES="uefi"; INSTALL=0; shift ;;
        --nohpet-only) GATES="nohpet"; INSTALL=0; shift ;;
        --interaction-only) GATES=""; INTERACTION_ONLY=1; INSTALL=0; shift ;;
        --install-only) GATES=""; INTERACTION_ONLY=1; INSTALL=2; shift ;;
        --keep-logs) KEEP=1; shift ;;
        --kvm) USE_ACCEL=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "verify: unknown option '$1' (try --help)" >&2; exit 1 ;;
    esac
done

WORK=build/verify
rm -rf "$WORK"; mkdir -p "$WORK"

# TCG by default, like `run`: the sweep then means the same thing on every
# machine that runs it. --kvm opts into the host's accelerator when it has one.
ACCEL=()
ACCEL_NAME=tcg
if [ "$USE_ACCEL" = 1 ]; then
    A="$(qemu_accel)"
    if [ "$A" != tcg ]; then ACCEL=(-accel "$A" -cpu host); ACCEL_NAME="$A"; fi
fi

FAIL_PATTERN='EXCEPTION|panic:|#GP|#PF|FATAL|kernel halted'

# Markers each gate requires. A gate passes only when EVERY one appeared, and the
# report says which was missing — "it timed out" is not a diagnosis.
#
# Every gate also wants the bootloader's memory back: the line appears only once
# every cpu has left the stack it booted on, so a cpu that did not — or a reclaim
# that never ran — fails the boot instead of quietly costing the machine RAM.
LIVE_MARKERS=(
    'KB back from the bootloader'
    'ramvol: live root ready'
    'root: ram0'
    'vfs: mounted /'
    'boot: /init.cse launched pid='
)
PERSIST_MARKERS=(
    'KB back from the bootloader'
    'vfs: mounted /'
    'boot: /init.cse launched pid='
    'ALL PHASE-6 TESTS PASS'
)
# The last line each smoke prints when it passes. The ring-3 gauntlet runs its
# smokes in a fixed order and the kill smoke is the last of them.
SMOKE_MARKERS=(
    'KB back from the bootloader'
    'kvmap_smoke: PASS'
    'pcid_smoke: PASS'
    'heap_smoke: PASS'
    'random_smoke: PASS'
    'surface_smoke: PASS'
    'vfswatch_smoke: PASS'
    'userspace.vmatree_smoke: PASS'
    'rcu_smoke: PASS'
    'dummy.dma: PASS'
    'dummy.portio: PASS'
    'dummy.memory: PASS'
    'netdev_smoke: PASS'
    'audio_smoke: PASS'
    'vfs.test: ALL PASS'
    'userspace.kill_smoke: sleep PASS'
)
# On the smoke boot a FAIL from any smoke fails the gate.
SMOKE_FAIL_PATTERN="$FAIL_PATTERN|FAIL"
# The live ISO again, through UEFI firmware instead of the BIOS: a different
# loader path in Limine, a different memory map, and on this one the bootloader
# hands over the firmware's boot-services memory — some 45 MB the kernel must
# take back. 128M is the floor UEFI needs (scripts/qemu-args.sh says why); the
# desktop profile's own `memory` line raises it, as `run --uefi` does
# (scripts/qemu.sh), because the root the ISO carries is that profile's.
UEFI_MEM=128
UEFI_WANT="$("$PY" scripts/mkroot.py --profile desktop --print-memory 2>/dev/null || true)"
if [ -n "$UEFI_WANT" ] && [ "$UEFI_WANT" -gt "$UEFI_MEM" ]; then UEFI_MEM="$UEFI_WANT"; fi
UEFI_MARKERS=("${LIVE_MARKERS[@]}")
# The smoke boot again with no HPET: every smoke has to pass on the clock that
# replaces it, and the kernel has to say which clock that is.
NOHPET_MARKERS=("${SMOKE_MARKERS[@]}" 'timer: no HPET; the clock is the ACPI PM timer')

# Hand-counted string lengths first. One counted long sends the literal's NUL
# and whatever follows it in rodata to the console — the NUL bytes this log
# used to be full of — and one counted short cuts a message; neither shows up
# as a failed boot, so no gate below would ever see it.
"$PY" scripts/check-str-lens.py || { echo "verify: a string length is miscounted (scripts/check-str-lens.py --fix)" >&2; exit 1; }

# The build cache tracks target files, not their imported .cst modules.
# Force these images so changes to shared kernel/runtime code reach the gates.
echo "verify: building the images under test"
caustic-mk build kernel --force >/dev/null 2>&1 || { echo "verify: kernel build failed" >&2; exit 1; }
(cd userspace && caustic-mk build all --force >/dev/null 2>&1) || { echo "verify: userspace build failed" >&2; exit 1; }

# No UEFI firmware on this host is a gate that cannot run, not one that failed —
# but it is said out loud, so a sweep never looks wider than it was.
case " $GATES " in *" uefi "*)
    if ! "$PY" scripts/ovmf.py >/dev/null 2>&1; then
        echo "verify: gate uefi skipped — no UEFI firmware here (python3 scripts/ovmf.py says where it looked)"
        GATES="$(echo " $GATES " | sed 's/ uefi / /; s/^ *//; s/ *$//')"
    fi ;;
esac
[ -n "$GATES" ] || [ "$INTERACTION_ONLY" = 1 ] || { echo "verify: no gate left to run" >&2; exit 1; }

# The live ISO exercises kernel DEFLATE expansion; smoke and persist retain
# their uncompressed/physical-root paths.
case " $GATES " in *" live "*|*" uefi "*)
    bash scripts/mkiso.sh --profile desktop --compress --out "$WORK/live.iso" >/dev/null ;;
esac
case " $GATES " in *" smoke "*|*" nohpet "*)
    bash scripts/mkiso.sh --profile desktop --cmdline smoke --out "$WORK/smoke.iso" >/dev/null ;;
esac
case " $GATES " in *" persist "*)
    # No live root in this ISO: the disk must be the only candidate, so a pass
    # cannot be the live path quietly standing in for the disk path. That also
    # exercises root_pick()'s no-module branch, which is the path every machine
    # with an installed system takes.
    #
    # `selftest`, not `smoke`: smoke replaces /init with the in-kernel gauntlet,
    # so it can never produce the "/init.cse launched" marker this gate requires.
    # selftest runs the FAT32 write suite AND still boots userspace, which is
    # what "the disk path works end to end" actually means. No root= either —
    # letting root_pick choose is the behaviour under test.
    source scripts/rebuild.sh
    cos_persist_iso "$WORK/persist.iso" "selftest"
    "$PY" scripts/mkroot.py --profile verify --img "$WORK/pristine.img" -q ;;
esac

TOTAL_PASS=0
TOTAL_FAIL=0

run_one() {   # run_one <gate> <smp> <index>
    local gate="$1" smp="$2" idx="$3"
    local log="$WORK/$gate-smp$smp-$idx.log"
    # The machine comes from qemu-args.sh like everywhere else. Building it here
    # by hand made this the THIRD copy of the device line, and it had already
    # drifted from the other two: memory hardcoded at 512M long after the default
    # became 64M, and no sound card at all — so the audio driver was exercised by
    # `run` and by the test scripts, and silently not by the gate.
    local disk=""
    if [ "$gate" = persist ]; then
        disk="$WORK/disk-smp$smp-$idx.img"
        cp "$WORK/pristine.img" "$disk"
    fi
    local iso="$WORK/$gate.iso"
    local firmware=bios mem="" hpet=on
    if [ "$gate" = uefi ]; then iso="$WORK/live.iso"; firmware=uefi; mem="${UEFI_MEM}M"; fi
    if [ "$gate" = nohpet ]; then iso="$WORK/smoke.iso"; hpet=off; fi

    # A port per run. The machine forwards a host port to the guest's httpd, and
    # twenty boots at once all asked for 18080 — nineteen of them died at startup
    # with "Could not set up host forwarding rule" and were reported as a kernel
    # that printed no markers. Concurrency turned a fixed port into a bug.
    local port=$((18100 + smp * 1000 + idx))

    local args
    mapfile -t args < <(
        QEMU_ISO="$iso" QEMU_DISK="$disk" QEMU_SMP="$smp" QEMU_ACCEL="$ACCEL_NAME" \
        QEMU_HTTPD_PORT="$port" QEMU_FIRMWARE="$firmware" QEMU_MEM="$mem" QEMU_HPET="$hpet" \
        bash -c 'source scripts/qemu-args.sh; printf "%s\n" "${QEMU_ARGS[@]}"'
    )
    args+=(-serial stdio -display none)

    qemu-system-x86_64 "${args[@]}" > "$log" 2>&1 &
    local qpid=$!
    local deadline=$((SECONDS + TOUT))
    local -n markers="${gate^^}_MARKERS"
    local fail_pattern="$FAIL_PATTERN"
    case "$gate" in smoke|nohpet) fail_pattern="$SMOKE_FAIL_PATTERN" ;; esac

    # Wait for ALL markers, not for one of them. Waiting on a single "last"
    # marker means depending on the order the kernel happens to print in, and
    # that order is not what the list documents: the FAT32 suite finishes before
    # userspace is spawned, so keying on ALL PHASE-6 TESTS PASS killed qemu while
    # the log still read "boot: open /init.cse" — reported as a missing marker,
    # blamed on the kernel, and intermittent because it was a race with the kill.
    while kill -0 "$qpid" 2>/dev/null; do
        local raw_now; raw_now="$(tr -d '\000' < "$log")"
        local seen=1
        for m in "${markers[@]}"; do
            [[ "$raw_now" == *"$m"* ]] || { seen=0; break; }
        done
        [ "$seen" = 1 ] && break
        grep -qaE "$fail_pattern" <<< "$raw_now" && break
        [ "$SECONDS" -ge "$deadline" ] && break
        sleep 0.2
    done
    kill -9 "$qpid" 2>/dev/null
    wait "$qpid" 2>/dev/null      # reap, so the image lock is gone before the next run

    local raw; raw="$(tr -d '\000' < "$log")"
    [ "$KEEP" = 1 ] || rm -f "$WORK/disk-smp$smp-$idx.img"

    local hit; hit="$(grep -aE -m1 "$fail_pattern" <<< "$raw")"
    if [ -n "$hit" ]; then
        echo "  $gate smp=$smp run=$idx: FAIL  ${hit:0:70}"
        echo "    log: $log"; KEEP=1
        return 1
    fi
    local missing=()
    for m in "${markers[@]}"; do
        # Not `echo | grep -q`: under pipefail, grep -q leaving at the first
        # match sends echo SIGPIPE, and the pipeline "fails" — a marker early
        # in a long log was reported missing while it sat on line 74.
        [[ "$raw" == *"$m"* ]] || missing+=("$m")
    done
    if [ "${#missing[@]}" -ne 0 ]; then
        echo "  $gate smp=$smp run=$idx: FAIL  missing: ${missing[*]}"
        echo "    log: $log"; KEEP=1
        return 1
    fi
    [ "$KEEP" = 1 ] || rm -f "$log"
    return 0
}

# Boots are independent, so they run concurrently — bounded by cores, minus a
# couple so the host stays usable. Serially, a sweep spent almost all of its
# wall time with the machine idle: a boot reaches its last marker in about 1.3
# seconds, and everything after that is waiting for the next one to start.
JOBS="${JOBS:-$(( $(nproc 2>/dev/null || echo 4) - 2 ))}"
[ "$JOBS" -lt 1 ] && JOBS=1

RESULTS="$WORK/results"
mkdir -p "$RESULTS"

for gate in $GATES; do
    echo
    echo "=== gate: $gate ($ACCEL_NAME, $JOBS at a time) ==="
    for smp in ${SMPS//,/ }; do
        running=0
        for i in $(seq 1 "$RUNS"); do
            {
                if run_one "$gate" "$smp" "$i" > "$RESULTS/$gate-$smp-$i.out" 2>&1
                    then echo pass > "$RESULTS/$gate-$smp-$i.rc"
                    else echo fail > "$RESULTS/$gate-$smp-$i.rc"
                fi
            } &
            running=$((running+1))
            if [ "$running" -ge "$JOBS" ]; then wait -n 2>/dev/null || wait; running=$((running-1)); fi
        done
        wait
        pass=0; fail=0
        for i in $(seq 1 "$RUNS"); do
            if [ "$(cat "$RESULTS/$gate-$smp-$i.rc" 2>/dev/null)" = pass ]
                then pass=$((pass+1))
                else fail=$((fail+1)); cat "$RESULTS/$gate-$smp-$i.out" 2>/dev/null
            fi
        done
        echo "  smp=$smp: $pass/$((pass+fail))"
        TOTAL_PASS=$((TOTAL_PASS+pass)); TOTAL_FAIL=$((TOTAL_FAIL+fail))
    done
done

if [ "$INSTALL" != 2 ]; then
    echo
    echo "=== gate: interaction ($ACCEL_NAME) ==="
    if QEMU_ACCEL="$ACCEL_NAME" bash scripts/test-shell-interaction.sh; then
        TOTAL_PASS=$((TOTAL_PASS+1))
    else
        TOTAL_FAIL=$((TOTAL_FAIL+1))
    fi
fi
if [ "$INSTALL" != 0 ]; then
    echo
    echo "=== gate: install ($ACCEL_NAME) ==="
    if QEMU_ACCEL="$ACCEL_NAME" WORK="$WORK/install" bash scripts/test-install.sh; then
        TOTAL_PASS=$((TOTAL_PASS+1))
    else
        TOTAL_FAIL=$((TOTAL_FAIL+1)); KEEP=1
    fi
    [ "$KEEP" = 1 ] || rm -rf "$WORK/install"
fi
echo
echo "=== $TOTAL_PASS/$((TOTAL_PASS+TOTAL_FAIL)) checks passed ==="
[ "$KEEP" = 1 ] && echo "logs kept in $WORK/"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
