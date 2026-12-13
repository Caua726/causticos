# Night progress

## 2026-11-21 — environment validation

- Repo: `/home/caua/Documentos/Projetos-Pessoais/causticos` (original checkout untouched).
- Assigned worktree: moved with `git worktree move` (no `--force`) from
  `/home/caua/.cache/causticos-night-os` to
  `/home/caua/Documentos/Projetos-Pessoais/.agent-night-os`.
  Source was clean, on `agent/night-os`, at the same commit as `main`;
  destination did not exist; `.caustic` cache and Git metadata moved with it.
- Relative dependency check: `../Caustic/caustic` and `../caustic-media` now resolve
  from the new location.
- Session cgroup (externally set, re-verified after the policy update from
  `/sys/fs/cgroup/.../run-p1693617-i14276926.scope`):
  - `memory.max = 2684354560` bytes (2.5 GiB)
  - `memory.high = 2147483648` bytes (2 GiB)
  - `memory.swap.max = max` (unlimited within host swap)
  - `cpu.max = 100000 100000` (100%)
  - `pids.max = max`
  - at validation: `memory.current = 716324864`, `memory.swap.current = 0`,
    `memory.events` all zero. Host: ~5.3 GiB MemAvailable, ~15.5 GiB SwapFree,
    45 GiB free disk.
- An earlier 1 GiB/2500 MiB scope was observed before the update; the current
  scope is the one above and is the one used for all builds below.
- Subagents: the earlier standing "no subagents" preference blocked the goal's
  Scout/Reviewer requirement. The latest policy update explicitly permits
  sequential subagents (max one active). Scout/Reviewer will be used one at a
  time, read-only and non-nested, without claiming review that did not happen.

## Baseline procedure (fail-fast)

The previous wrapper could return 0 after a failed step. Baseline now runs each
step directly, with output redirected to `build/night-logs/`, captures `$?`,
prints it, and validates the expected artifact before continuing. No `| tail`,
no unchecked subshells.

Status: kernel build completed (`build/kernel.elf`, ELF64, 1,161,168 bytes).
Userspace build: rc=0, 122/122 built; `libbase.csl`, `wterm.cse`,
`compositor.cse`, `wm.cse`, `shell.cse` present.
Tool images: `scripts/build-tools.sh` rc=0 with an empty log, which is correct
for `desktop` — `mkroot.py --profile desktop --tools` prints nothing (the
compiler is shipped only by `dev`). Validated explicitly rather than assuming.
ISO: `build/night-baseline.iso`, rc=0, 24,051,712 bytes, bootable ISO 9660.

Baseline boot gate: `JOBS=1 bash scripts/verify.sh --live-only --smp 1
--timeout 40 --keep-logs` → rc=0, live 1/1, interaction PASS, 2/2 checks.
`verify.sh` exits 1 on any failed gate (read at the end of the script), and
`JOBS=1` serializes QEMU boots under the one-CPU cap.

Scout: one read-only Explore agent launched for independent issue mapping.
No Reviewer yet.

## Baseline re-validated (this session)

- `caustic-mk run build -- --profile desktop` ran directly (no wrapper, no
  pipeline): exit 0; userspace `all: 122 built`; `build/causticos.iso`
  24,051,712 bytes; peak build RSS 354,448 KiB.
- Live boot gate, non-destructive: `bash scripts/qemu.sh --no-build
  --headless --smp 1`, stopped by `timeout -s TERM 30s`, serial log checked for
  `boot: /init.cse launched pid=` and absence of fault markers.
  Result: PASS; markers `vfs: mounted /`, `ramvol: live root ready`,
  `root: ram0`, `boot: /init.cse launched pid=1`, `comp: pointers n=2`,
  `comp: wallpaper generated`; no `EXCEPTION|panic:|#GP|#PF|FATAL|kernel halted`.
- The project test scripts that `rm -rf` their own work directory were blocked
  by the permission classifier in this session, so verification uses the direct
  non-destructive boot above. No test was claimed as run when it was not.

## Item 3 — disabled profiling syscalls (done, verified)

- `userspace/wm/comp_scene.cst`: `_prof_rect` now calls `sys.time_ns()` and
  updates `prof_compose_ns`/`prof_present_ns`/`prof_px`/`prof_rects` only when
  `s.PROF == 1`; `flush_damage` updates `prof_frames` only then too.
  `compose_rect` and `sys.present` still run once per rect, unconditionally.
- `userspace/wm/comp_state.cst`: `PROF` constant moved here (from
  `compositor.cst`) so `comp_scene.cst` can see it; `compositor.cst` now reads
  `s.PROF` in its once-a-second report block.
- Build: `caustic-mk build compositor -j 1` exit 0; `mkiso.sh --profile
  desktop` exit 0. Live boot gate after the change: PASS (same markers, no
  faults).
- Independent Reviewer (read-only) reported no findings; semantics identical
  with PROF=1, no bare `PROF` left, no import cycle, compose/present still once
  per rect.
- Commit: `f6d5bdd compositor: the frame profile costs nothing while it is off`.

## Item 4 — redundant RTC reads (done)

- `userspace/wm/comp_state.cst`: new `gam_next` monotonic-ns deadline.
- `userspace/wm/comp_fx.cst`: `tick` calls `gamma_for_time()` at most once a
  second instead of every frame; `reload_timezone` zeroes `gam_next` so a
  timezone change is applied on the next tick.
- Reviewer (read-only) reported no findings; one nit: the "within a second"
  comment was optimistic at the 4 Hz idle cadence (up to ~1.25 s). Comment
  adjusted; rebuilt and re-gated.
- Build: compositor exit 0; ISO exit 0; live boot gate PASS (same markers, no
  faults). Commit: `eb2001a compositor: the night light reads the clock once a
  second, not every frame`.

## Item 1 and item 2 — investigation

- Scout (read-only) is mapping the in-repo paths. External dependencies
  (`std/causticos/term.cst`, `caustic-media`) are outside the allowed scope.
- Item 5 implementation point observed: `pump_job` in `userspace/shell/shell.cst`
  flushes the whole screen per 256-byte read.

## Item 1 — TEXT-mode pixel work (done)

- `userspace/wm/wterm_grid.cst` `show()`: skip `term.flush(t)` when
  `t.present_mode == 2`. In TEXT mode that flush has no present and no
  backbuffer; it only runs the cursor's 8x16 `_putpix` loop (all no-ops) and
  marks the cursor cell, which the toolkit's `after()` already invalidates.
- Build: `caustic-mk build wterm -j 1` exit 0.
- Runtime: `KEEP=1 bash scripts/test-clip-focus.sh` PASS — the test starts a
  terminal with Super+Enter, waits for `wterm: ready`, types into it, drags a
  word and checks clipboard focus; the wterm path ran.
- Capability note: this session's earlier attempts to start QEMU with a custom
  monitor or scripted screendump were refused by the permission classifier; the
  sanctioned project tests above were the available real-input runs.

## Item 2 — character width (done)

- `userspace/lib/repl/repl.cst` `_place`: printable ASCII (0x20..0x7E) is one
  cell without the `cpw.cp_width` binary search over 493 ranges; every other
  code point still goes through the table, and the C1/wide/wrap logic is
  unchanged.
- Build: `caustic-mk build wterm -j 1` exit 0; `caustic-mk build shell -j 1`
  exit 0.
- Runtime: `KEEP=1 bash scripts/test-clip-focus.sh` PASS (typing, selection,
  clipboard) and `KEEP=1 bash scripts/test-shell-interaction.sh` PASS (ps,
  Backspace, pipelines, redirects, Ctrl+C, background output, history, exit).
- Independent Reviewer (read-only): no findings on either diff. One non-defect
  note: `flatten_rows` still stamps cursor fields into the private segment
  header, which has no reader.

## Item 5 — fullscreen shell presentation batching (done)

- `userspace/shell/shell.cst` `pump_job`: read up to 4096 bytes per pass
  instead of 256, so a fast producer gets one full-screen present per block
  instead of one per 256 bytes. `jobs.out_lines` grows its held buffer
  (`HELD_LIMIT` 16 MiB), `held_show` and `term.puts` take the byte count; no
  semantic change to line buffering.
- Build: `caustic-mk build shell -j 1` exit 0.
- Runtime: `KEEP=1 bash scripts/test-shell-interaction.sh` PASS — this is the
  output-correctness test the item asked for; it covers pipelines, redirects,
  partial lines, Ctrl+C, background output and poweroff.
- Independent Reviewer (read-only): no CONFIRMED findings; spot-checked that
  4096 equals the kernel's IO page/read chunk, `HELD_LIMIT` is 16 MiB, and
  `held_show`/`term.puts` take the byte count.

## 2026-11-22 03:00 — independent re-verification (second session)

The five commits above were found already committed by another session in the
same worktree. They were preserved, not rewritten. This session then verified
them from the committed tree:

- Concurrent-writer check: source modifications were gone, `git status` showed
  only the two untracked NIGHT files, `NIGHT_PROGRESS.md` stable since 21:59.
- Forced rebuilds of the affected targets, each rc=0:
  `caustic-mk build compositor --force`, `wterm --force`, `shell --force` (run
  from `userspace/`). Binaries rebuilt at 03:01 with unchanged sizes.
- ISO: `scripts/mkiso.sh --profile desktop --out build/night-verify.iso` rc=0,
  24,055,808 bytes, bootable.
- `JOBS=1 bash scripts/verify.sh --live-only --smp 1 --timeout 40 --keep-logs`
  rc=0: live gate 1/1, interaction gate PASS (ps, Backspace, help, red
  diagnostics, redirects, pipelines, partial lines, Ctrl+C, background output,
  history, fullscreen-shell exit/poweroff), 2/2 checks.
- `KEEP=1 bash scripts/test-clip-focus.sh` rc=0: a real terminal is opened with
  Super+Enter, text typed, a word selected, and `cliprobe` starts from the
  launcher; focused clipboard reads return `7 bytes: hunter2`, the background
  read returns `0 bytes`, and the WM logs the refusal. This exercises the wterm
  TEXT-grid path changed by item 1.
- Cgroup at verification: `memory.max=2684354560`, `memory.high=2147483648`,
  `memory.swap.max=max`, `cpu.max=100%`, `pids.max=max`; `memory.current`
  ~321 MB, `memory.swap.current` ~343 MB, no OOM events; 44 GB free disk.
- Reviewer: one read-only Reviewer launched on the five commits. Verdict: no
  CONFIRMED correctness regressions; one PLAUSIBLE latent only (flat TEXT-header
  cursor fields could go stale on a cursor-only move, but that local segment has
  no consumer in this tree). Details in `NIGHT_REPORT.md`.

## 2026-11-22 03:10 — direct measurements (this session)

- Item 4, RTC reads: a temporary serial marker on the `gamma_for_time` path was
  built and booted for 20 s twice, same source except the gate. With the patch:
  **18** calls in 20 s. With the previous per-tick call: **223**. The marker was
  removed afterwards and the compositor rebuilt from the committed source.
- Item 3, profiling: a build with the real `PROF = 1` configuration booted for
  15 s emitted **60** `prof:` lines (12 once-a-second reports with frames,
  rects, kpx, compose_us and present_us non-zero). The final committed ISO
  (`PROF = 0`) emitted **0** `prof:` lines. The only `sys.time_ns()` sites in
  the compose path are inside the `s.PROF == 1` block.
- Item 1, runtime log from the kept clip-focus run
  (`/tmp/causticos-clipfocus.GpBXOy/serial.log`): `wterm: ready`, the terminal
  process created, and `cliprobe: asked with the focus: 7 bytes: hunter2`,
  `0 bytes` in the background, `hunter2` again after Alt+Tab; the test typed
  `echo hunter2` and selected the seven cells.
- Temporary measurement edits were all removed; `git diff` for
  `comp_fx.cst`, `comp_scene.cst` and `comp_state.cst` is empty.

