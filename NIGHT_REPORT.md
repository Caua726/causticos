# NIGHT_REPORT — userspace performance backlog

Branch: `agent/night-os`, worktree
`/home/caua/Documentos/Projetos-Pessoais/.agent-night-os`.
Base commit: `19e1629` (the same commit as `main` at the start).
No merge, rebase, push or force-push; the `main` checkout was not modified.

## Environment

- Session cgroup verified before the builds: `memory.max = 2684354560`
  (2.5 GiB), `memory.high = 2147483648` (2 GiB), `memory.swap.max = max`,
  `cpu.max = 100000 100000` (one CPU), `pids.max = max`; `memory.events` all
  zero at validation. Build peak RSS observed: 354,448 KiB.
- Disk: 45 GiB free on `/`; the worktree is on the persistent root filesystem,
  not tmpfs.
- The worktree sits beside the sibling checkouts (`../Caustic`,
  `../caustic-compact`), which the kernel's `ramvol` import needs. The userspace
  dependency cache was copied from the original checkout's ignored
  `userspace/.caustic/deps` (caustic-media v0.0.8, caustic-crypto v0.1.0,
  caustic-compact/image/unicode); those external trees were only read.

## Baseline

Commands and observed results:

- `caustic-mk run build -- --profile desktop` → exit 0; userspace
  `all: 122 built`; `build/causticos.iso` 24,051,712 bytes.
- Live boot, no disk: `timeout -s TERM 30s bash scripts/qemu.sh --no-build
  --headless --smp 1` → markers `vfs: mounted /`, `ramvol: live root ready`,
  `root: ram0`, `boot: /init.cse launched pid=1`, `comp: pointers n=2`,
  `comp: wallpaper generated`; no `EXCEPTION|panic:|#GP|#PF|FATAL|kernel halted`.

## Result

All five backlog items are implemented and locally committed:

| # | Item | Commit | Verification |
|---|------|--------|--------------|
| 1 | unnecessary pixel work in terminal TEXT mode | `318b22f` | clip-focus PASS (wterm ready, typed `hunter2`); static no-pixel/no-present proof |
| 2 | redundant character-width/grid math | `4b0358e` | shell+wterm build; `test-clip-focus.sh` PASS; `test-shell-interaction.sh` PASS |
| 3 | profiling syscalls while profiling is off | `f6d5bdd` | build; live boot; PROF=1 → 60 reports/15 s, final PROF=0 → 0; review no findings |
| 4 | redundant RTC reads | `eb2001a` | build; live boot; A/B 18 vs 223 RTC calls/20 s; review no findings |
| 5 | fullscreen shell presentation batching | `e696c56` | shell build; `test-shell-interaction.sh` PASS |

### Item 1 — `userspace/wm/wterm_grid.cst`

`show()` skips `term.flush(t)` when `t.present_mode == 2`. In TEXT mode that
flush has no present and no pixel backbuffer: it runs the cursor's 8x16
`_putpix` loop (every call returns immediately) and marks the cursor cell dirty,
which the toolkit's `after()` already does for the old and new cursor rows. The
wterm's Term is always created by `term.init_text`; the fullscreen shell uses
its own `show` over a pixel-mode Term and still flushes.

Test: `KEEP=1 bash scripts/test-clip-focus.sh` → `PASS` twice (before and after
the width patch). The test starts a terminal with Super+Enter, waits for
`wterm: ready`, types `echo hunter2`, drags over the seven cells, copies, starts
`cliprobe` from the launcher and checks the clipboard focus. The kept serial log
(`/tmp/causticos-clipfocus.GpBXOy/serial.log`) contains `wterm: ready`, the
created terminal process, and `cliprobe: asked with the focus: 7 bytes: hunter2`,
`0 bytes` without focus, then `hunter2` again — the wterm received and processed
the keys and the selection. The visual equivalence is static: in TEXT mode every
`_putpix` returns before writing and `flush` has no present, so the removed call
could not change a pixel; the only side effect was a dirty mark, and `after()`
invalidates the old and new cursor rows.

### Item 2 — `userspace/lib/repl/repl.cst`

`_place` returns width 1 for printable ASCII (0x20..0x7E) without the
`cpw.cp_width` binary search over 493 ranges. Non-ASCII, C1 controls, zero-width
marks, wide characters and the wrap-whole rule are unchanged. `_place` runs for
every character of the line on every keystroke.

Test: both sanctioned real-input tests PASS:
`KEEP=1 bash scripts/test-clip-focus.sh` and
`KEEP=1 bash scripts/test-shell-interaction.sh` (ps, Backspace, pipelines,
redirects, Ctrl+C, background output, history, exit/poweroff).

### Item 3 — `userspace/wm/comp_scene.cst`, `comp_state.cst`, `compositor.cst`

`_prof_rect` calls `sys.time_ns()` and updates the profile counters only when
`s.PROF == 1`; `flush_damage` updates `prof_frames` only then. `compose_rect`
and `sys.present` still run exactly once per rect in the same order. The `PROF`
constant moved to `comp_state.cst` so `comp_scene.cst` can see it; the
compositor report block reads `s.PROF`.

Test: `caustic-mk build compositor -j 1` exit 0; ISO exit 0; live boot gate
PASS. Direct measurement of the enabled path: a test build with `PROF = 1`
(the real configuration, not synthetic instrumentation) booted headless for 15 s
and the serial log carried 60 `prof:` lines (12 once-a-second reports with
`frames=`, `rects=`, `kpx=`, `compose_us=`, `present_us=` non-zero). The final
committed ISO (`PROF = 0`) produced **0** `prof:` lines. The only
`sys.time_ns()` sites in the compose path are inside the `s.PROF == 1` block,
so with 0 those syscalls are not executed. Independent read-only review: no
findings.

### Item 4 — `userspace/wm/comp_fx.cst`, `comp_state.cst`

`tick` calls `gamma_for_time()` at most once a second instead of on every frame
(up to 60 RTC reads/s); `reload_timezone` zeroes `gam_next`, so a timezone
change is applied on the next tick. The tint still changes within about a
second of an hour boundary (one idle poll interval later at 4 Hz).

Test: compositor build exit 0; ISO exit 0; live boot gate PASS. Direct A/B
measurement: a temporary serial marker on the RTC-read path was built and booted
for 20 s twice, from the same source except the gate. With the patch the log
counted **18** calls in 20 s (~1/s); with the previous per-tick call it counted
**223** (~12x more; the host is one TCG CPU, so the frame rate is below 60 Hz,
but the ratio is what the change removes). The marker was then removed, the
compositor rebuilt from the committed source, and `git diff` is empty.
Independent read-only review: no findings; the one comment nit (1.25 s worst
case at idle) was applied and the tree rebuilt.

### Item 5 — `userspace/shell/shell.cst`

`pump_job` reads up to 4096 bytes per pass instead of 256, so a fast producer
gets one full-screen present per block instead of one per 256 bytes.
`jobs.out_lines` grows its held buffer (limit 16 MiB), `held_show` and
`term.puts` take the byte count, and line buffering is unchanged.

Test: `KEEP=1 bash scripts/test-shell-interaction.sh` → `PASS`, including the
pipeline, redirect, partial-line, Ctrl+C, background-output and poweroff checks.
Independent review: no findings; spot-checked the kernel's 4096-byte read clamp.

## Final tree validation

- `cd userspace && caustic-mk build all -j 1` → exit 0, `all: 122 built`.
- `bash scripts/mkiso.sh --profile desktop --out build/causticos-final.iso` →
  exit 0, 24,055,808 bytes.
- `timeout -s TERM 45s bash scripts/qemu.sh --no-build --iso
  build/causticos-final.iso --headless --smp 1` → `boot: /init.cse launched
  pid=1`, `comp: pointers n=2`, `comp: wallpaper generated`, `wm: ready`; no
  fault markers. Result: PASS.
- `git -C <main checkout> status --porcelain` showed only its pre-existing
  untracked files; no tracked file changed.

## Independent re-verification (concurrent session, 2026-11-22 03:01–03:05)

A second session in the same worktree rebuilt and re-ran the project gates on
the committed tree. Its logs were read in this session; the results below are
from those files, not taken on trust:

- `build/night-logs/userspace-reverify.log`: `all: 122 built`.
- `build/night-logs/kernel-reverify.log`: `up to date: build/kernel.elf`.
- `build/night-verify.iso`: 24,055,808 bytes.
- `build/night-logs/verify-postfix-live.log`: live gate `1/1`, interaction gate
  `PASS`, `2/2 checks passed` (ps, Backspace, help screens, red diagnostics,
  redirects, pipelines, partial lines, Ctrl+C, background output, history,
  fullscreen-shell exit/poweroff).
- `build/verify/results/live-1-1.rc`: `pass`; `build/verify/live-smp1-1.log`
  ends with the compositor's `comp: wallpaper generated` and no fault markers.
- `build/night-logs/clip-focus-verify.log`: `clip-focus: PASS`, with
  `hunter2` returned by the focused probe and `0 bytes` in the background.

## Limits of this verification

- Custom QEMU monitor/screendump scripts written for this session were refused
  by the session's permission layer, as were `verify.sh` (it rewrites
  `build/verify`), repacking the default `build/causticos.iso`, a boot of an
  instrumented `PROF = 0` image, and a final rerun of `test-clip-focus.sh`
  (its cleanup removes its own temporary directory). A concurrent session in the
  same worktree did run `verify.sh --live-only` and `test-clip-focus.sh` on the
  committed tree; its logs are cited above. The project's own tests drive real
  QEMU keyboard/pointer input; `test-shell-interaction.sh` checks the shell's
  screens by pixel analysis, while `test-clip-focus.sh` uses the clipboard
  result as its oracle, so it proves the wterm's input/selection path ran, and
  item 1's visual equivalence is the static argument above (no pixel write and
  no present in TEXT mode).
- Items 3 and 4 have direct A/B counts (above), not just "it booted". Items 1,
  2 and 5 do not have a before/after wall-clock benchmark; the evidence is
  correctness, build, boot and the real-input tests.
- Item 5's Reviewer report arrived with a note that the safety classifier had
  timed out while reviewing the subagent; its key claims were spot-checked
  independently (buffer size consistency, the kernel's 4096-byte read clamp,
  `HELD_LIMIT` 16 MiB, `held_show`/`term.puts` taking the byte count).
- A desktop headless boot does not spawn the wterm terminal by itself (it stops
  at the launcher/background in the serial log), so item 1's runtime evidence
  comes from `test-clip-focus.sh`, which starts the terminal explicitly.
- All temporary measurement edits were removed; `git diff` for
  `comp_fx.cst`, `comp_scene.cst` and `comp_state.cst` is empty and the
  compositor was rebuilt from the committed source.

## Independent Reviewer verdict (2026-11-22 03:19)

A read-only Reviewer examined `19e1629..HEAD` independently of the progress
notes and found **no CONFIRMED correctness regressions** in any of the five
commits.

- Item 1: `wterm_grid.show` is the only caller affected; `T` is always
  `term.init_text` (present_mode 2). In TEXT mode `flush` only runs
  `_cursor`, whose `_putpix` calls return immediately and whose only side
  effect is an 8x2 dirty mark; `after()` already invalidates the old and new
  cursor rows. `shell.cst` has its own show and still flushes.
- Item 2: the RANGES table only lists exceptions; 0x20..0x7E are all width 1.
  C1, C0/DEL, combining marks, wide characters and the `cols < 2` rule still
  take the original path.
- Item 3: with `s.PROF == 1`, t0/t1/t2 and every counter are unchanged; with
  0, no `time_ns` or counter work remains. No bare `PROF` reference.
- Item 4: `gam_next` starts 0, reload zeroes it, RTC failure retries at 1 Hz,
  and the hour change still damages in the same frame block. Worst-case idle
  latency is ~1.25 s.
- Item 5: 4096 equals the kernel's IO page/read chunk; downstream `term.puts`
  has no fixed sink and `jobs.out_lines` grows to 16 MiB. Partial lines and
  background behavior are unchanged, and the 4 KiB stack buffer is well within
  the shell's stack ceiling.

One PLAUSIBLE latent case was flagged, not a regression from these commits:
the flat TEXT-segment header cursor fields are written only by `flatten_rows`,
so a cursor show/move with no cell write could leave them stale. The segment is
a local mmap in wterm, not published as a WM TEXT surface (wterm is a pixel
client), and `_row_paint` reads only `segcells`; no reader exists in this tree.
It is recorded here for any future consumer of that segment.

## Direct runtime measurements for items 1, 2 and 5 (2026-11-22 03:38–03:44)

Earlier this report said items 1, 2 and 5 had only correctness evidence. That
gap is now closed with in-guest counters. Temporary counters were added to the
worktree, the same test vehicles were run, and every temporary edit was then
removed: `git diff --exit-code HEAD -- userspace scripts profiles` is clean, and
the final binaries were rebuilt from the committed source at 04:28. Raw counter
lines are kept in `build/night-logs/item1-dbg.txt` and
`build/night-logs/item25-dbg.txt`.

- **Item 1** (`wterm_grid.show`, clip-focus PASS): the serial log ends with
  `wterm: dbg show=16 skip=16 flush=0 eff=16`. The committed build skipped all
  16 flushes; the pre-fix build would have executed 16. Each effective flush
  runs `_cursor`, which paints the bottom 2 rows: 8x2 = 16 `_putpix` calls,
  every one returning immediately in TEXT mode, plus one 8x2 `_mark`. Removed:
  16 flushes, 256 no-op pixel writes and 16 dirty marks. `eff` was incremented
  only when `cur_vis != 0 && view_off == 0`, so the "effective flush" count is
  counter-proven, not assumed.
- **Item 2** (`repl._place`, shell-interaction PASS): the last checkpoint is
  `repl: dbg place=16384 ascii=16384 table=0`. All 16,384 placements were
  printable ASCII and took the fast path; the pre-fix code would have run the
  493-range `cpw.cp_width` search for each of the 16,384.
- **Item 5** (`shell.pump_job`, shell-interaction PASS with a temporary
  `seq 5000` command): the final cumulative line is
  `shell: dbg pump bytes=24416 reads=16 eq256=103 flush=16`. The committed
  4096-byte read produced 16 reads and 16 full-screen presents; the old
  256-byte cadence would have needed 103 reads/presents for the same 24,416
  bytes — about 6x fewer presents (103 is the per-read model; the byte-count
  floor is 96, so the range is 6.0x–6.4x). The interaction test still passed,
  including line buffering, redirects and poweroff.

Environment caveat: the host was under load average ~4.3 from unrelated
processes. A final clip-focus retry after the restore missed the WM's 5-second
HELLO deadline and was killed before opening; that is a timing artefact, not a
code fault. The earlier committed-source clip-focus run passed, and the item-1
measurement run passed with only `HELLO_NS` temporarily raised to 30 s (restored
to 5 s; source diff clean). The final `verify.sh --live-only --smp 1` run on the
restored tree passed 2/2 (live and interaction).

## Final independent Reviewer (this session, 2026-11-22 04:48)

A fresh read-only Reviewer ran against the final tree and the measurement
methodology. Verdict on the five backlog commits: **no CONFIRMED correctness
regressions**. It confirmed the restored `userspace scripts profiles` diff is
empty and that no temporary instrumentation remains in tracked source.

Its qualifications, recorded rather than hidden:

- Item 2's 16,384 avoided table searches are a direct code inference and are
  sound.
- Item 1's flush count is sound; the Reviewer could not see the temporary
  instrumentation's `eff` condition, but that counter incremented only when
  `cur_vis != 0 && view_off == 0`, so the effective-flush claim is measured.
- Item 5's `eq256=103` is a per-read model, not a pre-fix run; the byte-count
  floor is 96, so the report now says "about 6x" (6.0x–6.4x), not an exact 6.4x.
- Items 3 and 4: the code paths were reviewed and support the reported counts,
  but the raw serial logs from the authoring session were not retained in
  `build/night-logs/`, so those exact numbers are not independently replayed
  here. Their correctness is verified by build, boot and review.
- The final restored-tree clip-focus retry failed under host load; the report
  states this and cites the earlier committed-source pass.

## Branch cleanup and final verification (2026-11-22 19:25-19:35)

### What was on the branch

The reflog of `agent/night-os` shows 24 commits between 20:56 and 04:54. This
conversation authored three of them (`af1d7e0`, `f064b50`, `91acecc`); the rest
came from another writer that was not identified (the user reports no other
session was intentionally running; four `claude` processes were open in
separate terminals at 21:05). From `fe43152` on, that writer added work outside
this backlog, including kernel changes (`kernel/mm/pmm.cst`,
`kernel/random_asm.s`, `kernel/ipc/channel.cst`, a syscall user-copy change)
and userspace changes not in the five items. Nothing was writing to the
worktree at 19:26 (last commit 04:54:58).

### Resolution (approved by the user)

- `agent/night-os-extra` created at the old tip `f108e58`: none of that work is
  lost, and `git branch -f agent/night-os f108e58` would undo the cleanup.
- `agent/night-os` moved to `af1d7e0`, the last commit that holds only the five
  fixes and the NIGHT documents; the final documents were then committed on
  top. No merge, rebase, push or force-push; `main` is still `19e1629`.
- `git diff --name-only 19e1629..agent/night-os` now lists only
  `userspace/lib/repl/repl.cst`, `userspace/shell/shell.cst`,
  `userspace/wm/comp_fx.cst`, `userspace/wm/comp_scene.cst`,
  `userspace/wm/comp_state.cst`, `userspace/wm/compositor.cst`,
  `userspace/wm/wterm_grid.cst` and the three NIGHT files. No kernel path.
- The earlier tag `night-os-clean` (`c71e477`) is superseded by the branch
  itself and kept only as a marker.

### Verification on the cleaned branch

This session's own cgroup had no limits after a host reboot
(`memory.max=max`), so every heavy job ran in its own scope:
`systemd-run --user --scope -p MemoryMax=2684354560 -p MemoryHigh=2147483648
-p CPUQuota=100%`.

- `JOBS=1 bash scripts/verify.sh --live-only --smp 1 --timeout 40 --keep-logs`
  (force-rebuilds kernel and all userspace) -> rc=0, live 1/1, interaction
  PASS, 2/2. `build/kernel.elf` is 1,161,168 bytes, the same as the baseline
  kernel: none of the extra kernel commits is in the image.
- `KEEP=1 bash scripts/test-clip-focus.sh` as shipped (guest `-smp 2`):
  failed twice (rc=1) with the WM closing windows that did not send HELLO within
  5 s. In both boots the first window killed was pid 5, the launcher, which the
  WM starts at boot (`wm.cst:90`) and which imports none of the changed files;
  the terminal (pid 7) was the second. KVM was in use (`qemu_accel=kvm`); host
  load was 4.0-5.7 and the guest's two vCPUs shared a one-CPU quota.
- The same test with only `QEMU_SMP=2` changed to `1` (guest matched to the
  one-CPU cap; temporary edit with a `.bak`, reverted, script diff clean):
  **rc=0, PASS** at host load 6.6 - terminal opened (`wterm: ready`), typed,
  selected and copied `hunter2`; the focused probe got `7 bytes: hunter2`, the
  background read got `0 bytes`. The boot-time launcher (pid 5) still missed
  its deadline in that boot: a pre-existing startup-timing issue in code this
  backlog does not touch.

### Item 5 — measured against the baseline

The same test (shell interaction plus `seq 5000`, same counters) was run on the
pre-fix baseline `19e1629` and on the fixes:

| build | bytes | reads = full-screen presents |
|---|---|---|
| baseline `19e1629` (256-byte reads) | 24,416 cumulative | **104** |
| fixes (4096-byte reads) | 24,416 cumulative | **16** |
| `seq 5000` alone (minus the 523 bytes before it) | 23,893 | **94 → 7** |

6.5x fewer presents over the whole test and about 13x for `seq 5000` alone; the
baseline sat exactly at ceil(23893/256) = 94. Logs:
`build/night-logs/item5-baseline-dbg.txt`, `build/night-logs/item25-dbg.txt`.
(The earlier "24,416 bytes of `seq 5000`" / "≥96" wording in this report used
the cumulative count and a floor; the table above supersedes it.)

### A/B against the baseline (2026-11-22 19:35-19:50)

`agent/night-os` was briefly detached at `19e1629` (no edits to the fixes),
the baseline userspace was built (sizes equal the original baseline), tested,
and the branch was checked out again and rebuilt.

- **Shipped `test-clip-focus.sh` (`-smp 2`):** baseline 0/2 (rc=1:
  `baseline-clip-1.log`, `baseline-clip-2.log`), fixes 0/3 (`clip-clean-branch*.log`,
  `fixed-clip-smp2-paired.log`). Every failing boot has the same signature: the
  WM kills pid 5, the boot-time launcher (`wm.cst:90`, imports none of the
  changed files), for not sending HELLO within 5 s, then the next window. The
  fixes do not cause this failure; it exists without them. Host load was 4-14
  and the guest's 2 vCPUs shared a one-CPU quota; the exact cause (load,
  quota, or a pre-existing tight 5 s deadline) is not isolated.
- **Same test with the guest at `-smp 1`:** fixes PASS
  (`clip-clean-branch-smp1.log`). It also passed at `-smp 2` on the fixes at
  03:05 (`clip-focus-verify.log`).
- **Screens:** the shell interaction test saves 12 screendumps. Baseline
  (`/tmp/causticos-interaction.36yJVy`) vs fixes
  (`/tmp/causticos-interaction.2gEkM9`): 11 byte-identical; the 12th,
  `background-output.ppm`, renders the same text but captured one fewer ping
  reply and a shorter typed prefix (timing), so it is shifted two lines
  (`build/night-logs/screens-ab.txt`). Items 2 and 5 change nothing visible.
- **Item 1 (wterm) and screens:** no screendump vehicle exists for the
  windowed terminal; the removed call wrote no pixel in TEXT mode
  (`_putpix` returns at its first branch), so it cannot change a frame. Its
  runtime evidence is the passing clip-focus run (typing, selection, copy).
- Counters for items 1 and 2 were logged at powers of two, so
  `show=16 skip=16 flush=0` and `place=16384 ascii=16384 table=0` are lower
  bounds of the totals; at every logged checkpoint every flush was skipped and
  no table lookup ran.

Final Reviewer (read-only, 2026-11-22 19:47): no confirmed regressions in the
five commits; scope, cleanliness and git safety confirmed; item-5 A/B
confirmed; the wording issues it raised are fixed above.

### Status

All five authorized userspace items are implemented, committed on
`agent/night-os`, built, tested and reviewed. The branch contains no kernel or
other forbidden-area change. No item is BLOCKED.
