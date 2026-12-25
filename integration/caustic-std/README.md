# Changes that wait for the Caustic std

What here builds only against a Caustic std newer than the installed one. Each
was built and tested against an isolated snapshot of `agent/night-caustic`
(std at `2ddeb00`, toolchain built from it), never against this repo's normal
build. Apply with `git apply` once that std is installed.

## wterm-scroll-shift.patch (A3.5, the OS side of the scroll contract)

The Caustic side (`term.set_scroll_hint` / `term.take_scroll`, commit
`0d2b6a1`) lets a TEXT terminal count the rows a scroll moved instead of
marking the whole screen. With this patch the wterm turns the hint on, and in
`after()`:

- asks caustic-media's toolkit to move the rows' pixels up
  (`ui.tree.shift_request` on the grid view, `keep` = the text area; the
  toolkit records one `command.move_region` and damages only what comes in);
- does so only when the toolkit will take it this frame (`_can_move`: the
  window moves pixels, nothing on a layer above, the view where it was
  painted); otherwise every row is painted again, as before;
- a scroll as tall as the screen moves nothing (every row is new);
- re-flattens every row's cells into the shared segment (rows that only moved
  are painted from them the next time anything repaints them);
- paints again, sc rows up, any row still waiting to be painted (its stale
  pixels move with the shift), and widens the pending range by sc; the
  cursor's last row follows the move.

Clipping and overlap: `move_region` in caustic-media's software backend
copies the rows that stay inside the texture in the order that does not
overwrite its own source (its `OP_MOVE_REGION`), and the keep rectangle is
the grid only, so the title bar and scroll bar never move.

Test: `scripts/test-wterm-scroll.sh`, an A/B on pixels. Run it once with a
terminal without the hint (`WTERM=<ref.cse>`), then with the patched one
(`WTERM=<new.cse> REF=<ref artifacts dir> REQUIRE_MOVE=1`). Seven cases (a
burst, single lines, a wrapped line, clear, output arriving while a line is
typed): every settled screen must equal the reference byte for byte.

Measured (KVM, smp1): the control (reference against itself) equal in all
cases; patched against reference equal in all cases, `rows moved=33
kept=339` (339 row repaints avoided in the script). A mutant shifting one row
too far fails 4 of 7 cases. Two guards are not exercised by these cases (a
mutant without each passes): the cursor-row follow, and the widening of the
pending range — kept as defence for a scroll landing between a row's
invalidation and its paint.

## clock-page-and-thread-stack.patch (A10.4, A24.1; applies to the Caustic repo)

Made on `c61adab`. `time_ns` reads the kernel's clock page (SYS_CLOCK_PAGE, 67)
when there is one a process can read, SYS_TIME_NS otherwise. `thread.spawn`
commits 64 KiB of its 2 MiB when the program's stacks grow by themselves, which
it knows from its own thread block (low above floor); a program without the
probes gets all of it committed, as before. Tested with `stdt.cst` (here), -O0
and -O2, KVM smp1/2, against the unpatched std: 200,000 reads bracketed by the
syscall, none outside; 59-75 ns -> 9-20 ns a read; eight threads 17.1 MB -> 0.8
MB; 2000 frames deep in a thread, and 200 spawn/join.

## ../caustic-media (A16.3)

`dirmodel-refilter.patch` applies to caustic-media `03ffa64`: `refilter`, a
filter out of what was read last (`set_filter` still reads the folder again,
which its own test relies on); 88 unit checks at -O0 and -O2.
`files-refilter.patch` applies here, once that is the dependency: the file
manager's search calls it. The folder is watched, so a change still shows.
