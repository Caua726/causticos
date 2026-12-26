#!/usr/bin/env bash
# apply.sh — the last integration step, once Caustic and caustic-media are in.
# Refuses, saying what is missing, until they are; changes nothing before that.
# Never commits. --check only checks.
set -uo pipefail
cd "$(dirname "$0")/../.."
miss=0
need() { echo "missing: $1"; miss=1; }
CC=$(command -v caustic) || { echo "missing: caustic"; exit 1; }
"$CC" --help 2>&1 | grep -q -- --no-sse || need "an installed caustic with --no-sse (c61adab or later); $("$CC" --version | head -1) has none"
# where that caustic looks: beside its bin/ (the one under ~/.local is not /usr/local's)
STD=${CAUSTIC_STD:-$(dirname "$(dirname "$CC")")/lib/caustic/std}
grep -q '_clock_page' "$STD/os/causticos.cst" 2>/dev/null || need "a std whose time_ns reads the clock page (eb44dbd), in $STD"
grep -q 'stack_grows' "$STD/thread.cst" 2>/dev/null || need "a std whose thread.spawn commits its stack as it grows (eb44dbd), in $STD"
grep -q 'fn take_scroll' "$STD/causticos/term.cst" 2>/dev/null || need "a std with term.take_scroll (0d2b6a1), in $STD"
D=userspace/.caustic/deps
grep -q '^fn refilter' $D/caustic-media/ui/dirmodel.cst 2>/dev/null || need "caustic-media with dirmodel.refilter (integration/caustic-media/dirmodel-refilter.patch), in $D"
TAG=$(sed -n 's/^depend "caustic-media".*tag "\([^"]*\)".*/\1/p' userspace/Causticfile)
[ "$(cat $D/caustic-media/.caustic-tag 2>/dev/null)" = "$TAG" ] || need "caustic-media fetched at $TAG (userspace/Causticfile)"
PATCHES="integration/caustic-std/wterm-scroll-shift.patch integration/caustic-media/files-refilter.patch integration/final/opt-levels.patch"
for p in $PATCHES; do git apply --check "$p" 2>/dev/null || need "a tree $p applies to"; done
git diff --quiet || need "a clean tree"
[ $miss = 0 ] || exit 1
echo "everything is in"
[ "${1:-}" = --check ] && exit 0
for p in $PATCHES; do git apply "$p" && echo "applied $p" || exit 1; done
