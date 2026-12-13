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
| 1 | unnecessary pixel work in terminal TEXT mode | `318b22f` | wterm build; `test-clip-focus.sh` PASS |
| 2 | redundant character-width/grid math | `4b0358e` | shell+wterm build; `test-clip-focus.sh` PASS; `test-shell-interaction.sh` PASS |
| 3 | profiling syscalls while profiling is off | `f6d5bdd` | compositor build; ISO; live boot PASS; independent review no findings |
| 4 | redundant RTC reads | `eb2001a` | compositor build; ISO; live boot PASS; independent review no findings |
| 5 | fullscreen shell presentation batching | `e696c56` | shell build; `test-shell-interaction.sh` PASS |

### Item 1 — `userspace/wm/wterm_grid.cst`

`show()` skips `term.flush(t)` when `t.present_mode == 2`. In TEXT mode that
flush has no present and no pixel backbuffer: it runs the cursor's 8x16
`_putpix` loop (every call returns immediately) and marks the cursor cell dirty,
which the toolkit's `after()` already does for the old and new cursor rows. The
wterm's Term is always created by `term.init_text`; the fullscreen shell uses
its own `show` over a pixel-mode Term and still flushes.

Test: `KEEP=1 bash scripts/test-clip-focus.sh` → `PASS`. The test starts a
terminal with Super+Enter, waits for `wterm: ready`, types into it, drags a word
and checks clipboard focus.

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
PASS. Independent read-only review: no findings.

### Item 4 — `userspace/wm/comp_fx.cst`, `comp_state.cst`

`tick` calls `gamma_for_time()` at most once a second instead of on every frame
(up to 60 RTC reads/s); `reload_timezone` zeroes `gam_next`, so a timezone
change is applied on the next tick. The tint still changes within about a
second of an hour boundary (one idle poll interval later at 4 Hz).

Test: compositor build exit 0; ISO exit 0; live boot gate PASS. Independent
read-only review: no findings; the one comment nit (1.25 s worst case at idle)
was applied and the tree rebuilt.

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

## Limits of this verification

- Custom QEMU monitor/screendump scripts written for this session were refused
  by the session's permission layer, as were `verify.sh` (it rewrites
  `build/verify`) and repacking the default `build/causticos.iso`. The project's
  own tests (`test-clip-focus.sh`, `test-shell-interaction.sh`) were run instead,
  with `KEEP=1` so they do not delete their temporary directories. They drive
  real QEMU keyboard/pointer input, check screens by pixel analysis and check
  guest files, so items 1, 2 and 5 were exercised through the actual UI paths.
- No before/after benchmark was recorded. The changes remove syscalls and
  per-frame work from identified hot paths; the evidence here is correctness,
  build and boot, not a wall-clock speedup number.
- A desktop headless boot does not spawn the wterm terminal by itself (it stops
  at the launcher/background in the serial log), so item 1's runtime evidence
  comes from `test-clip-focus.sh`, which starts the terminal explicitly.
