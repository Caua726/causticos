# NIGHT_TASKS — authorized userspace performance backlog

Branch: `agent/night-os` (worktree `/home/caua/Documentos/Projetos-Pessoais/.agent-night-os`).
Never merge, rebase, push, or touch the `main` checkout or other repositories.

## Authorized issues (one at a time)

1. **TEXT mode pixel work** — remove unnecessary pixel operations in the
   terminal's TEXT surface path.
2. **Terminal width/grid math** — remove redundant terminal character-width and
   grid computations.
3. **Disabled profiling syscalls** — stop paying for profiling syscalls in
   compositor paths while profiling is off (`PROF == 0`).
4. **Redundant RTC reads** — avoid repeated wall-clock reads while keeping
   clock updates correct.
5. **Fullscreen shell presentation batching** — improve batching of fullscreen
   shell presentation, but only if output correctness can be tested.

## Constraints

- Preserve Unicode, terminal behaviour, input, presentation correctness, ABI and
  public interfaces.
- Forbidden: kernel scheduler, memory management, TLB, interrupts, drivers,
  filesystems, bootloader, kernel ABI; destructive disk operations; changes to
  external repositories.
- One issue at a time. Smallest correction that removes the measured cost.
- Verification: build, boot gates and, where the change is visual, a headless
  QEMU screendump compared against the baseline. QEMU only with the live ISO
  (no disk attached), resource-safe under the session cgroup.
- Commit only after independent verification. If verification is unavailable,
  mark the item BLOCKED with evidence.
- After two failed attempts on one issue, move on and document it.

## Resource envelope (externally enforced)

- `memory.max` 2684354560 bytes (2.5 GiB), `memory.high` 2147483648 bytes (2 GiB),
  `memory.swap.max` `max` (unlimited within host swap), `cpu.max` 100000/100000
  (one CPU), `pids.max` `max`.
- Verified in session scope `run-p1693617-i14276926.scope` on 2026-11-21.
- Heavy builds and benchmarks serialized; monitor memory/swap/OOM/disk before
  each expensive step.
