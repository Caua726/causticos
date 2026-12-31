# Writing programs for causticos

A program here is a `.cst` file compiled to a `.cse` and put on the root image.
Four shapes, in the order they get harder: a terminal program, a window, a
network client, and audio.

Every one of them ends with the same three steps, so they are worth learning
once:

1. **Write** `userspace/<category>/<name>.cst`.
2. **Declare** it in `userspace/Causticfile` — this file *is* the build.
3. **Ship** it: add a `bin <name>` line to a profile in `profiles/`.

```
target "hello" {
    src "coreutils/hello.cst"
    out "build/hello.cse"
}
```

```sh
caustic-mk run run          # builds kernel + userspace + ISO, then boots it
```

There is no third list. A `bin` naming something that is not a target fails the
build by name, and `caustic-mk run doctor` checks every profile against the
manifest before you get that far.

---

## 1. A terminal program

A whole program — `coreutils/echo.cst` as it started, before it took GNU's
`-n`, `-e` and `-E`:

```caustic
use "std/causticos/prog.cst" as prog;

fn main(argc as i64, argv as *u8) as i32 {
    let is i64 as i with mut = 1;
    while (i < argc) {
        prog.outs(prog.arg(argv, i));
        if (i < argc - 1) { prog.out(" ", 1); }
        i = i + 1;
    }
    prog.out("\n", 1);
    return 0;
}
```

`prog` is the small facade over the syscall ABI: `prog.arg(argv, i)` for an
argument, `prog.out(buf, len)` and `prog.outs(cstr)` for stdout, `prog.getc()`
and `prog.getline()` for stdin. Return 0 for success.

The import path is relative to the source file and reaches into the sibling
Caustic checkout — set `CAUSTIC_DIR` if yours is somewhere else.

File and text tools share `userspace/lib/futil` (a buffered reader, a whole-file
`slurp`, small parse helpers). Read `coreutils/wc.cst` before writing your own
line counter.

---

## 2. A window

A graphical program is a **client of the compositor**. It does not touch the
framebuffer: it asks for a shared memory segment, draws pixels into it, and
tells the window manager which rectangle changed. The compositor composites.

The conversation is 32-byte messages on the channel the WM handed you as the
key `sys.KEY_WM` — `wmp.wm_fd()` finds it — in this order:

```caustic
use "../../lib/wmproto/wmproto.cst" as wmp;
use "std/os/causticos.cst" as sys;

// 1. Read MSG_WELCOME — it carries the screen size and the size the WM gave you.
//    a = screen_w, b = screen_h, c = (win_w << 32) | win_h
let is [4]i64 as m;
let is [32]u8 as acc;
let is i64 as fill with mut = 0;
while (wmp.msg_read(wmp.wm_fd(), &fill, cast(*u8, &acc[0]), &m[0]) != 1) { }

// 2. Make a pixel buffer big enough for the whole screen, once. A resize
//    changes which sub-rectangle you use, not the allocation.
let is i64 as npages = (m[1] * m[2] * 4 + 4095) / 4096;
let is i64 as seg = sys.seg_create(npages, 0);
let is i64 as va  = sys.mmap_fd(sys.PROT_READ | sys.PROT_WRITE, seg);

// 3. Send the FD FIRST, then the message announcing it. FD_SEND has a single
//    slot, so the order matters.
sys.fd_send(wmp.wm_fd(), seg);
wmp.msg_send(wmp.wm_fd(), wmp.MSG_HELLO, npages, m[1] * 4, wmp.PROTO_VER);
```

After that it is a loop: write 32-bit pixels into the mapping, send
`MSG_COMMIT` with the damaged rectangle, and read events.

| You send | Meaning |
|---|---|
| `MSG_HELLO` | here is my buffer (npages, stride, protocol version) |
| `MSG_COMMIT` | this rectangle changed: `a=x b=y c=(w<<32)\|h` |
| `MSG_SET_TITLE` | the title: `wmp.set_title(fd, text, n)`, up to 255 bytes of UTF-8 (protocol 4) |
| `MSG_CLOSE` | I am exiting |
| `MSG_SPAWN_REQ` | please open another terminal |
| `MSG_SPAWN_NAMED` | open a complete root filename, optionally on a file: `wmp.spawn_named(name, len)`, `wmp.spawn_named_arg(fd, name, len, file, flen)` |
| `MSG_POINTER_TRACK` | `a=1` subscribes to pointer motion without a button held; `a=0` stops it |
| `MSG_SET_FRAME` | `a=0`: the program draws its own title bar and borders, the WM none; `a=1` the WM's again |
| `MSG_MOVE_RESIZE` | while a press in the window is held: the WM drags it — `a=0` a move, else `EDGE_*` bits a resize |
| `MSG_SET_STATE` | `a` = `SET_MINIMIZE`, `SET_MAXIMIZE` or `SET_RESTORE`, as a frame's buttons do |

| You receive | Meaning |
|---|---|
| `MSG_WELCOME` | screen size + your window size |
| `MSG_KEY` | a keysym, normalised |
| `MSG_MOUSE_BTN` | button mask + x,y relative to your content |
| `MSG_MOUSE_MOVE` | latest content-relative pointer position, buttons and modifiers |
| `MSG_MOUSE_WHEEL` | delta + position |
| `MSG_RESIZE` | your new size |
| `MSG_FOCUS` | 0 or 1 |
| `MSG_CLOSE_REQ` | please exit |
| `MSG_STATE` | `a` = `STATE_MAXIMIZED` / `STATE_MINIMIZED` bits, sent when they change |

Protocol version 3 sends `MSG_SPAWN_NAMED` filenames in a segment before the
message (`a=filename byte length`, `b=c=0`), following the same FD-send ordering
as the clipboard. Include `.cse`; do not use title packing or shell quoting.
The WM passes the selected image path literally, including spaces, apostrophes
and dollar signs. The 16-byte title field limits presentation, not file selection.

The clipboard is the WM's. `wmp.clip_set(text, n)` replaces it; `wmp.clip_get()`
asks for it, and `MSG_CLIP_DATA` answers with `a` = the text's length and the
text in a segment sent just before (`wmp.clip_take()`). Only the focused window
is given the text, so ask when the user pastes: a window without the focus is
answered as if the clipboard were empty.

A program that copies more than text keeps the data itself and says only which
formats it has: `wmp.sel_offer(fd, which, formats)`, `which` the clipboard
(`SEL_CLIPBOARD`) or the primary selection (`SEL_PRIMARY`), `formats` the
`DND_*` bits drag and drop uses. When a window pastes, the WM sends
`MSG_SEL_SEND` (`a` = format, `b` = which) and the program answers with
`wmp.sel_put`; the segment goes on to the window pasting as it is.
`wmp.sel_get(fd, which, format)` pastes (format 0 asks only which formats there
are) and `MSG_SEL_DATA` answers (`a` = format, `b` = bytes, `c` = which | the
formats << 8, the segment before it). `wmp.sel_watch(fd, 1)` asks for
`MSG_SEL_CHANGED` on every change. `clip_set` and `clip_get` keep working with
either: `clip_get` reads the owner's text.

The launcher runs console applications inside `wterm` and passes the selected
image path literally. This gives `newterm` the terminal control channel it needs
to request another terminal; window applications are started directly.

Pointer motion is always delivered during a button grab. Unpressed motion is
opt-in through `MSG_POINTER_TRACK`; subscribers also receive the position when
the pointer leaves their content. Coordinates can be outside the window.
Motion is coalesced, so clients must use the latest position rather than count
events. Terminals do not subscribe.

`userspace/wm/wmpat/wmpat.cst` is the smallest complete example — a window that
draws a pattern and handles resize. Read it start to finish; it is short.

### Protocol 4

Everything below is in `lib/wmproto/wmproto.cst`, with the message layouts in its
comments. `tests/wmprobe.cst` uses all of it in one window; `open wmprobe` in a
terminal shows it.

**Text longer than a message.** A string travels as `MSG_TEXT` messages, 24 bytes
each, followed by the message that uses it and names its length — in one write
(`wmp.send_text`). No segment, nothing shared that could change under the reader.
The receiving side keeps a `wmp.TextIn` per channel: `text_add` on every
`MSG_TEXT`, `text_take` on the message that uses it. At most 255 bytes, cut at a
character boundary. Titles (`wmp.set_title`) and the input method's text use it.

**Cursor.** `MSG_SET_CURSOR a=shape` sets the cursor over your content: the CSS
names, numbered as Wayland's cursor-shape-v1 (`wmp.CURSOR_DEFAULT` = 1 …
`wmp.CURSOR_NONE` = 35); 0 goes back to the default. Send it when the shape under
the pointer changes, not on every motion.

**Size.** `MSG_SIZE_HINTS a=pack_wh(min) b=pack_wh(max) c=pack_wh(wanted)` — 0 for
no bound. A floating window gets the size it asks for, inside its bounds and the
screen, as a `MSG_RESIZE`; the user's resizing stays inside the bounds; a tiled
or maximised window keeps the rect its layout gives it.

**Frames.** Set `wmp.HELLO_TWO_BUFFERS` in `MSG_HELLO`'s `c` and make the segment
twice the size: buffer 1 starts at half of it. Draw in one, send the changed
rectangles as `MSG_COMMIT`, then `MSG_PRESENT a=buffer b=1`: the compositor shows
that buffer from then on, and `MSG_FRAME a=other buffer b=time` comes back once
the frame is on the screen — draw the next one then, in the buffer it names. That
is the pace of the screen (60 Hz) and no tearing. A window that is not on the
screen (another tag, minimised) gets no `MSG_FRAME` until it is again. One buffer
works too: `MSG_PRESENT a=-1 b=1` asks for the frame without switching.

**More windows.** `MSG_WINDOW_NEW` on any of your channels asks for another window:
`a = wmp.window_a(tag, role, flags, anchor, gravity, adjust)`,
`b = wmp.pack_rect16(x, y, w, h)` (the anchor rectangle, in the owner's content),
`c = wmp.pack_rect16(w, h, off_x, off_y)`. `MSG_WINDOW a=tag b=0` answers, with the
new channel sent just before it (`sys.fd_recv` on the channel you asked on); on
the new channel the window goes as the first one did, `MSG_WELCOME` first.
`b` != 0 is the errno.

| Role | What it is |
|---|---|
| `ROLE_TOPLEVEL` | another window like the first: its own taskbar button |
| `ROLE_DIALOG` | belongs to the window that asked: above it, centred on it, no button of its own; `WF_MODAL` keeps input off the owner while it is up |
| `ROLE_MENU`, `ROLE_LIST` | a popup: no frame, placed against the anchor rectangle as Wayland's `xdg_positioner` places one (same anchor, gravity and adjustment values); `WF_GRAB` gives it the keyboard, and a press outside it dismisses it and every popup it hangs from (`MSG_POPUP_DONE`: close it) |
| `ROLE_TOOLTIP` | a popup that takes neither focus nor pointer |

`MSG_POPUP_PLACED a=pack_xy(x, y) b=pack_wh(w, h)` says where a popup went,
relative to its owner's content, after any flip, slide or cut;
`MSG_POPUP_PLACE` on the popup's channel places it again. A popup or a dialog
goes when its owner closes (a dialog stays, as a window of its own). One program
may have 16 windows; closing one of them neither ends the program nor waits for
it — the last one does.

A popup that takes the keyboard leaves the window it hangs from active, as on
Wayland and X11: that window is not sent `MSG_FOCUS a=0` for it, only when the
keyboard goes somewhere else altogether — a toolkit closes its menus when its
window stops being the active one. And a window is only ever told about the
buttons pressed in it: a menu opened by a press, under a pointer whose button is
still down, gets its motion with no button held, not a press it never had.

**Input method.** While a text field of yours has the focus, say where its caret
is: `MSG_TEXT_INPUT a = 1 | (purpose << 8) b = pack_wh(x, y) c = pack_wh(w, h)`, again
when it moves, `a = 0` when the field loses the focus. The input method then sends
`MSG_IME_PREEDIT a=len b,c=its cursor` (text being composed: show it at the caret,
underlined, not yet typed; `a=0` removes it) and `MSG_IME_COMMIT a=len` (type
this), the text in `MSG_TEXT` before each. The WM's own method is Ctrl+Shift+U,
the code in hex, Enter. `TI_PURPOSE_PASSWORD` turns it off for that field.

**Drag and drop.** While a button is held down in your window, `MSG_DRAG_START
a = formats b = actions` starts a drag (`wmp.DND_FILES` — absolute paths, one a
line —, `DND_TEXT`, `DND_PNG`, `DND_HTML`; `DND_COPY`, `DND_MOVE`, the bits of
caustic-media's `window/transfer.cst`). `MSG_DRAG_ICON` just before it, with an
ARGB segment, puts an image under the pointer. The window under the pointer gets
`MSG_DRAG_ENTER a = formats | actions << 16`, then `MSG_DRAG_MOTION` (the latest
position only) and `MSG_DRAG_LEAVE`, and answers each with `MSG_DRAG_ANSWER a = the
one format it takes b = the action` (0: not here); the cursor shows the answer. On
the drop, the source gets `MSG_DRAG_SEND a = format b = action` and answers with
`wmp.drag_data(fd, format, bytes, n)` — the data is made only now, only in the
format taken — and the WM hands that segment to the target with `MSG_DROP a =
format b = bytes c = action` (`sys.fd_recv`). The source then gets `MSG_DRAG_END
a = what was done` (0: nothing was dropped). Escape gives up. A terminal takes
files and text as words on its command line, quoted, never as Enter.

**Opening a program on a file.** `wmp.spawn_named_arg(fd, "imgview.cse", 11,
path, plen)`: a window program gets the path as `argv[1]`; a terminal program runs
in a new terminal with it as its argument. From a terminal, `fd` is
`wmp.term_ctl()`, and the terminal passes it on — that is what `open PROGRAM
[FILE]` does.

A **text** window (a terminal, a TUI) uses the same protocol with
`kind = 1` in `MSG_HELLO`: the segment then holds packed character cells rather
than pixels, and the compositor renders the font in 8x16 cells. A window of that
kind costs a few hundred KB instead of a full framebuffer.

`wterm` used to be one; it is on caustic-media's toolkit now (its own title
bar, Noto Sans Mono, the system palette), and keeps its protocol-level work —
keys as the keymap made them, the clipboard, drops, asking the window
manager to end a process — through the backend's `set_first`, which shows a
program every message before the toolkit, and `await_message`, which waits for
one of a kind. Each row of its grid is a widget of its own, so output
repaints the rows it changed.

---

## 3. A network client

The network stack lives in **ring 3**, in `netd`. A program does not speak to
the NIC; it becomes a client of netd. netd is started by the compositor (it is
`/init`, so it is the one process allowed to), and every program below it is
handed netd's **gate** as the key `sys.KEY_NET`: `lib/netcli/netsvc`'s `adopt()` makes the
program a client through it the first time it needs the network, and `gate()`
is what a spawner passes to its children. Handing the gate on costs netd
nothing, so a program that never opens a socket is never a client.

The layers, pick the one you need:

| Layer | Use it for |
|---|---|
| `lib/netcli` | a `Conn`: `read`, `write`, `write_all`, `read_exact`, `close` |
| `lib/http` | `build_request`, `read_head`, chunked bodies, redirects |
| `lib/tls` | TLS 1.3 with certificate verification, over any `Conn` |
| `DEV_NET` directly | raw ethernet frames — what `ping` uses for ICMP; it takes the card from netd, so it needs the card's key (`hw net ping ...`) |

`wget` is the worked example that goes all the way up:

```caustic
use "../lib/netcli/netcli.cst" as nc;
use "../lib/http/http.cst"     as http;
use "../lib/tls/tls13.cst"     as tls;

// a TCP Conn, optionally wrapped in TLS, then HTTP on top
tls.client(&tlsctx, &raw, ...);
http.build_request(cast(*u8, &reqbuf[0]), 2048, ...);
http.read_head(&resp, &conn, 0);
```

`wget` downloads into a PID-specific directory reserved with `mkdir` in the
destination's parent, then renames the completed file to its requested name.
Only a complete HTTP 200 body and a successful close reach that publication
step; a successful zero-byte body still creates its output. HTTP errors,
certificate rejection, and truncated transfers discard this invocation's
temporary data without creating or truncating the requested destination.
A pre-existing temporary directory is refused, never reused or removed.
`test-shell-net.sh` exercises output absence, preservation of existing bytes,
successful replacement, and a legitimate empty response through the real shell.

Before resolving or connecting, `wget` checks live carrier state through `netd`,
not the presence of a cached DHCP lease. It reports a disconnected cable only
when every managed interface successfully reports link down; an unrelated
disconnected port does not block a working route. Carrier is queried again on
address, resolution, or connection errors, while unknown status keeps the
original error instead of inventing a cable-loss diagnosis.

`ping` is the opposite end — it opens `DEV_NET` and builds ICMP by hand. Both
are legitimate; the question is whether you want a byte stream or a packet.

Under QEMU the guest reaches the outside world through SLIRP, and nothing
reaches in unless a port is forwarded — `qemu-args.sh` forwards one for the
guest's `httpd`.

---

## 4. Audio

Two ways in, and the difference is whether you want to share.

**Through `soundd`** — the userspace mixer. More than one program can be audible
at once. The spawning process hands over soundd's gate as the key `sys.KEY_SOUND`; `lib/sndcli`'s
`adopt()` makes the program a client through it, and `gate()` is what a
spawner hands its children. `open(id)` opens a voice at
the mixer's reported sample rate and channel count; `write(id, pcm, bytes)`
feeds PCM with backpressure, `drain(id)` waits for playback, and `close(id)`
releases the voice.

The **master volume** is soundd's too, one for the whole mix: `master(vol,
mute)` sets it (0..100, mute 0 or 1) and `subscribe()` asks for an
`SEV_MASTER` (a = volume, b = mute) now and after every change, whoever made
it. Neither needs a stream, so a program that only controls the volume never
opens one. A program with its own loop reads `SEV_MASTER` off `ctl_fd()`; one
without waits in `told()`, which also hands over one that `drain()` or
`close()` read while waiting for their answer. soundd sends the next
`SEV_MASTER` only once everything before it was read, so a slow subscriber is
owed the latest value and never let go for it; answers left unread still are. The curve is cubic (50% is -18 dB, 100% changes no sample), and
soundd keeps the choice in `/var/sound` (`volume=NN`, `mute=0|1`; `/etc/sound`
is the default under it) — it is the only writer of that file.
`scripts/test-volume.sh` measures each setting in what the converter played.

`aplay FILE.wav` and `aplay URL` use this path by default. A missing mixer
channel is an error, not a reason to take the hardware silently.


**Directly** — `sys.dev_open(sys.DEV_AUDIO_OUT, dev, 0)` gives you the device
itself: a DMA ring of PCM plus a control page, mapped into your address space.
There is no mixer in the kernel, so **one holder at a time** — and the grab
stack makes a second opener a takeover, not a refusal. Taking it needs a
hardware key for the converter (`sys.KEY_HW`; `E_PERM` otherwise): a program
gets one only from whoever starts it, and in a terminal that is the person
typing, with `hw audio`. Use this only when exclusive control is intentional.

`hw audio aplay --direct [-d INDEX] FILE.wav` opts into this takeover; `-d`
without `--direct` is rejected. Releasing the device restores the previous
holder, including a displaced `soundd`. `arecord` uses `DEV_AUDIO_IN` for
capture, with the same mapped-ring shape, and so runs as `hw audio arecord`.

The direct `write` path owns the application cursor. Acquisition starts the
clock immediately; `hw_ptr` identifies the period already in flight, not a
place that can still be filled. Writes start at least one period beyond it,
including the first write and underrun recovery, so initial PCM is not lost
behind a device-side queue. The file-playback regression compares the entire
recorded PCM with its source, including the first samples.

The `aplay` played/streamed frame total counts accepted source PCM frames.
Widening mono to stereo does not double it, and silence completing the final
DMA period is excluded. Direct playback still queues that tail and waits for
the hardware/application cursors before closing the device.

For HTTP WAVs, `aplay` allocates and primes its source buffer before acquiring
the running audio sink. The half-second reserve is a startup condition only;
once running, every available complete PCM frame can be submitted as room
allows. EOF starts a shorter valid clip without waiting for that reserve.
No gain adjustment hides starvation: sources slower than their PCM rate can
still underrun. The paced streaming regression checks zero reported underruns,
waveform gaps and startup/steady RMS level on an adequately fast source.

---

### On caustic-media's toolkit

A program with menus, dialogs, tables and laid-out text can use
[caustic-media](https://github.com/Caua726/caustic-media)'s toolkit (`ui/`),
whose CausticOS backend speaks protocol 4. `userspace/apps/files` (the file
manager) and `userspace/apps/imgview` (the image viewer) are built that way:
`use "caustic-media/ui/ui.cst" as ui;`, the target in `userspace/Causticfile`
with `--window` and without `-lbase` (the toolkit brings the std it builds on),
and `caustic-media` is a `depend` of the userspace project, which brings
caustic-image, caustic-compact and caustic-unicode with it. The toolkit finds
its fonts in `/fonts`, which the `desktop` profile ships, with the programs and
`memory 256M` — a profile's `memory` is the least RAM `caustic-mk run run` and
`run libvirt` boot it with when no `-m` is given.

## Where things live

```
userspace/
  apps/          programs on caustic-media's toolkit: launcher, files, imgview;
                 look/ turns lib/look's palette into the toolkit's theme
  coreutils/     cat, ls, grep, sort, …  (the ~45 small ones)
  sysutils/      ps, top, df, wget, ping, aplay, …
  editors/       vic, pager, hexedit
  shell/         the shell
  wm/            compositor, wm, wterm, wmpat
  soundd/        the audio mixer
  tests/         in-system harnesses (runall drives them)
  lib/           shared code — futil, netcli, http, tls, wmproto, sndcli, …
  Causticfile    every target: the build
profiles/        which of them ship, per image
```

## Testing it

The fastest loop is not a full boot: put your program on a root image as `/init`
and boot straight into it.

```sh
caustic-mk run iso -- --profile base --init mytest --out build/t.iso
caustic-mk run run -- --iso build/t.iso --headless
```

Whatever it writes to stdout comes out on the serial console. That is how the
`tests/*.cst` harnesses work, and `scripts/test-*.sh` wraps the pattern — read
`scripts/test-link.sh`, it is about thirty lines.

For something that needs the whole desktop, add `bin mytest` to
`profiles/desktop.profile` and open it from the launcher.

## Language notes

causticos is written in Caustic, and a few of its edges matter here:

- **Struct fields should be `i64`.** Mixed widths (`u8` next to a pointer) can
  alias each other. Byte arrays go last. `AllI64` and `VtableShape` in
  `tests/u64t.cst` assert the two proven shapes still behave.
- **`call()` for function pointers**, not a bare call.
- **No cyclic imports** — the compiler crashes on them, which is why composition
  is pushed up to `main`.
- Relative paths in `use` work, including `../`.

[caustic-language-gotchas]: more of these live in the Caustic repo's own docs.
