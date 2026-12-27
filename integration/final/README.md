# The final integration

**Done on 2026-11-25.** Caustic 0.1.12 is installed, the patches below are applied and
the items closed; A4.4 was closed in this repository (`userspace/shell/burst.cst`). What
follows is how it was prepared.

`bash integration/final/apply.sh --check` says which prerequisite is missing;
without `--check`, and with all of them, it applies the patches (no commit).

## Prerequisites

1. **Caustic** merged to its main and installed, toolchain and std, at or after
   `eb44dbd` (the std at `d961901` is byte for byte the one verified here).
   The compiler found first on the PATH is `~/.local/bin/caustic`, with the std in
   `~/.local/lib/caustic/std`; an install to `/usr/local` alone would not be used.
   The compiler itself is verified here at `c61adab`; later code-generation commits
   (`d961901` is ahead of it) are not: the gates below are for the final one.

caustic-media is in: v0.0.9 (`f82e977`), named in `userspace/Causticfile`.

## What is left, in order

1. The compiler agent names its final commit (and the three submodules').
2. Build it in isolation (stages 2 and 3 identical); one copy of this tree with
   `apply.sh` run against it; the gates below, once.
3. Report to that agent, which merges and installs.
4. `apply.sh` here, commit; the same gates on the installed toolchain.
5. A3.1-A3.5, A4.1, A4.4, A10.4, A24.1 closed with that evidence; counts, report.

## Dependencies, checked 2026-11-24

| Dependency | Verified at | Public tag | Same bytes |
|---|---|---|---|
| caustic-image | `f7d9733` | v0.2.0 | yes |
| caustic-compact | `33023cf` | v0.2.0 | yes |
| caustic-unicode | `f6349a0` | v0.2.0 | yes |
| caustic-crypto | `53b3cce` | v0.1.0 | yes |
| caustic-media | `f82e977` | v0.0.9 | yes |

A fresh clone of this tree fetched all five from GitHub at these tags and built
(2026-11-24). v0.0.8 is skipped: checkouts here had `c893bd7` under that name,
and caustic-mk would take it for the new one.
The tree's caustic-image is v0.1.0
with an edit of `csif/container.cst` (IEND's 24 bytes) that v0.2.0 has, byte for
byte. The caustic-media rounded-shape antialiasing differs from the old one's on purpose
(the owner's word, 2026-11-24).

## Patches, in order

`caustic-std/wterm-scroll-shift.patch` (A3.5), `final/opt-levels.patch` (userspace `-O2`, kernel `-O2 --no-sse`).
`caustic-std/clock-page-and-thread-stack.patch` and
`caustic-media/dirmodel-refilter.patch` belong to the other repositories.

## Which items each prerequisite closes

| Items | Closed by |
|---|---|
| A3.1 A3.2 A3.3 A3.4 A4.1 A4.4 A10.4 A24.1 | Caustic installed |
| A3.5 | Caustic installed, and the scroll patch |
| A15.1 | the caustic-media tag |
| A16.3 | the caustic-media tag, and the files patch |

## Gates after applying

selftest (TCG, KVM smp1/2, `clock=hpet`; AHCI root), `verify.sh` KVM smp2/smp1 and
TCG smp1 (the uefi gate is in it), `test-userspace.sh`, `test-thumbs`,
`test-clip-focus`, `test-snap-desk`, `test-tty-hold`, `test-power-button`,
`test-wterm-output`, `test-wterm-scroll` with `REQUIRE_MOVE=1`, `test-fs-read`,
`test-soundd`, `test-audio`, `test-hda`, `test-shell-net`, `scenet` and `blitt` on
smp2, `caustic-std/stdt.cst`; `latt` on a quiet host (N17).
