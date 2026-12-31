# causticos — Architecture

How causticos is put together, and *why*. This is the design record for the
userspace model: processes, IPC, devices, display, input, and the terminal/shell —
plus the principles that decide each call.

> Status note: nearly all of this is **built and verified** — processes, channels,
> surfaces, device acquisition, the compositor, the window manager, the terminal and
> the shell all exist and ship. §11 lists what is built and the short list that is
> still only designed. This document is the decided design, written down so it isn't
> re-litigated; where it once described an intention as though it were the system,
> §2 now says so plainly.

---

## 1. Identity: everything is a key

A causticos program interacts with the world through **file descriptors (fds)**. An
fd is a small per-process integer that names a kernel object the process holds. We
call it a **key**: holding the key lets you *use* the thing.

> **Tudo é uma chave.** Files, IPC channels, the screen, devices, child processes —
> each is an object you hold an fd to.

Three things this is, and is not:

- **fd = monopoly of *mechanism*, not of *interface*.** Everything is *named/held*
  uniformly (an fd: held, passed, closed the same way). But there is **no `ioctl`**
  and no pretend "everything is a byte stream." Each object *kind* has its own
  honest, closed set of operations (a surface has `mmap`+`present`; a channel has
  `read`/`write`; a file has `read`/`write`/`seek`). A file and a channel *do* share
  `read`/`write` — because both genuinely *are* byte sequences; that is honest, not a
  forced interface.
- **Not a capability system.** The fd is a plain integer index, not a CSpace entry.
  No rights masks, no generations, no capability-monopoly bootstrap. It is
  *capability-like in spirit* (you can only act through keys you hold) but **int-fd
  in mechanism** — deliberately simpler than seL4/Fuchsia.
- **The identity is a property inherited from the language.** Caustic the language
  has "no magic, no implicit — every operation is visible." causticos is that applied
  to *authority*: the OS hides no power the way the language hides no behaviour. The
  identity is the *property* (explicitness), not a noun ("everything is a file/object").

---

## 2. Principles

1. **Kernel = mechanism. Userspace = policy.** The kernel provides objects, `spawn`,
   the fd table, and the dispatch of raw events. *Anything with a decision in it* —
   the terminal, the shell, the keymap, compositing, line editing, job control — is a
   userspace program. The kernel has no concept of "shell", "terminal", or "tty".
2. **Explicit acquisition; authority is the key, not the name.** You obtain a key by
   either (a) **asking the kernel** — `dev_open` a device by class, `open` a file,
   `spawn` a program — or (b) **being handed one** at spawn or over a channel. Once
   you hold it, the key is the whole of your authority over that thing: it is what
   you pass, what you close, and what the kernel checks.

   The root filesystem **is** a global namespace, and this document used to claim it
   was not. `open("/x")` resolves against it from any process; so does `spawn` when
   given a path, and so does the loader when it pulls a program's libraries out of
   `/lib`. Saying otherwise described an intention, not the system. What is true, and
   is the part that matters, is narrower: **a name is never authority.** A path gets
   you a key by going through the kernel, and everything after that — reading,
   writing, passing it to a child — happens through the key alone. There is no
   ambient cwd: the kernel keeps no directory per process. A shell keeps its own,
   as a directory key (`SYS_DIR_OPEN`), and at each spawn hands the child that key
   as `sys.KEY_DIR`. The key holds the directory, not its path: the std opens a
   relative name under it (`SYS_OPENAT`) and `prog.abspath` asks where a name under
   it is now (`SYS_DIR_RESOLVE`), so a rename does not lose it and a removed
   directory resolves nothing; a later `cd` does not move a program already
   started. The `/dev` tree
   exists and is a mount like any other (`kernel/fs/devfs.cst`): it holds the nodes
   the kernel itself publishes — `null` today — and `open("/dev/null")` resolves
   against it. What `open` on a node gives you is a key to that node, not a path to
   a driver: a device is still acquired by class (§6). `argv` is data the kernel
   never resolves.

   Granted, per-process namespaces — where even that first `open` resolves through a
   root you were handed — remain the direction. They are not built, and until they
   are, this paragraph says so.
3. **Hardware is taken with authority, and the person grants it.** Any program may
   *ask* what devices there are; taking one needs a hardware key covering its class
   (`kernel/sys/hwkey.cst`). The kernel makes one, covering everything, for `/init`,
   which hands netd the network card and soundd the converter; the desktop hands its
   terminals the network and the sound, and a terminal gives a command part of that
   only when the person typing says so (`hw net ping 10.0.2.2`). **User > OS** still
   holds — the person can grant a device to any program — but no program takes one
   on its own: before, any program could, and `netsnoop` took the network away from
   everyone (bugs.md N127).
4. **No fork** (spawn instead). **No signals-as-magic** (events as readable fds).
   **No `ioctl`.** **No tty in the kernel.**

---

## 3. Object kinds (what a key opens)

| kind | what it is | honest ops |
|---|---|---|
| **file** | bytes on a filesystem (FAT32 via VFS) | open/read/write/seek/close |
| **channel** | bidirectional byte stream between two endpoints — the founding IPC primitive | read/write/close |
| **surface** | a 2D pixel buffer mapped into the holder | mmap + present(damage) |
| **device** | a raw hardware resource acquired by class (exclusive, preemptible) | per-device; raw |
| **process** | a handle to a spawned child | spawn/wait/(kill) |

A **console is not an object kind — it is a channel.** Keyboard/mouse are **devices**
yielding raw event streams. The set stays small on purpose: one new concept, the
*channel*, absorbs console + pipe + tty + IPC.

---

## 4. Processes  *(built)*

- **Process ≠ Thread.** A *Process* is the isolation/identity unit: an address space
  (`*vma.Aspace`, which holds the memory map **and** the fd table = its authority) +
  pid + lineage (parent/children) + state/exit_code + one or more threads. A *Thread*
  is the scheduler/execution unit and points back to its Process (`process_ptr`).
  `pid != tid`.
- **Creation = create-suspended → configure → start. No fork.** `spawn` makes a fresh
  aspace, loads a fresh image, and creates a suspended main thread. The child's fd
  table starts **empty** — authority is never ambient; the parent installs keys
  explicitly. There is no COW address-space duplication. (This is the same shape NT
  uses — `NtCreateProcessEx` then `NtCreateThreadEx` then resume — arrived at
  independently and for the same reason: every step of building a child should be
  something you can see.)
- **A spawn NAMES its source; it does not carry it.** `SpawnParams` gives either a
  path the kernel opens or an **fd you already hold** (a file, or a segment for an
  image that never came from the filesystem). It used to take the image as bytes,
  which meant the parent read the whole file into an eager-committed mapping, the
  kernel staged a second copy, and the loader copied a third time into the child —
  and because bytes are not an object, ten processes running one program cost ten
  copies of its text. Nobody else does that: Linux and the BSDs take a path or an fd
  (`execveat`), NT an image **section**, Fuchsia a **VMO**, seL4 **frame caps**. What
  travels is always a reference, because a buffer can be neither shared nor counted.
- **The image cache** (`kernel/sys/imgcache.cst`) is what a named source buys. A
  program's read-only segments are laid into frames once, keyed by what the file *is*
  (first cluster + size), and those same frames are mapped into every process running
  it; only the writable half is copied per process. Its libraries ride the same
  mechanism, which is where it started. Frames come back under memory pressure
  (`pmm.alloc_pages` reclaims before reporting OOM), and while a process is running
  from a file, changing that file is `E_TXTBSY`.
- **wait + deferred reaper.** A dying thread can't free its own kernel stack (it is
  running on it). It is queued in `schedule()` *before* the context switch and freed
  by a per-cpu reaper in `idle` *after* the switch — race-free. `wait` then frees the
  address space + Process struct. Verified leak-free on smp 1/2/4.
- **fd lifecycle (contract).** Each fd-table slot holds **one reference** to its
  KObject. `close` — and process exit, when the address space is torn down — drops the
  reference; the object's `close` op runs at the last reference. Clearing a slot
  *anywhere* must `ko_unref`.
- **No fixed number of fds.** The table's first 64 slots live in the address space;
  past them it moves to the kernel heap and doubles as it fills, charged to the
  process's bookkeeping and held to its budget like any memory it has. `POLL` takes
  as many entries as the caller's table has slots.
- Syscalls: `SYS_SPAWN`, `SYS_WAIT`, `SYS_PROC_KILL` (forced, cross-cpu — marks the
  threads and each leaves at its next boundary; it kills every thread of a
  multi-thread process. Only an ancestor may kill, and the target's whole subtree
  goes with it, the way a job ends as a whole). How long `SYS_WAIT` waits is the
  caller's, given as its third argument and marked present by bit 62 of the pid
  (`WAIT_HAS_TIMEOUT`): 0 answers at once (`E_AGAIN` while the child runs), a
  positive count is a window in ns, a negative one waits until the child exits,
  and a kill interrupts any of them with `E_INTR`; without the bit it is the old
  five-second window. With nothing to wait for — no such child, or one already
  collected — it returns `E_NOENT` at once. The std's `wait` waits until the
  child exits. `SYS_THREAD_SPAWN`/`SYS_THREAD_EXIT`
  add threads over a shared aspace — each with its own stack and its own thread
  block at its fs base, which is how a thread's stack grows; `SYS_EVENT_SUBSCRIBE`
  delivers child-exit events and, to a queue that names `EVENT_POWER`, requests for
  the power to go: holding such a queue is what makes a process (the desktop, the
  boot shell) the one that takes the machine down gracefully.

---

## 5. IPC: the channel  *(built)*

The channel is the **founding IPC primitive** — get it right and console, pipes,
shell↔terminal, and all future IPC fall out of it.

- **Transports a byte *stream*, data only.** Two endpoints, each an fd; `read`/`write`/
  `close`. Message framing (record boundaries) is **userspace** policy (length-prefix
  on the stream) — not baked into the kernel primitive. (Stream-in-the-kernel,
  framing-in-the-app is the Unix/TCP school, the opposite of Fuchsia's
  message+handle primitive.)
- **A console is a channel** whose far end is held by a renderer (the terminal). The
  program writes characters / reads keys; the terminal renders / feeds.
- **Endpoint handoff is the founding transfer.** A channel endpoint is *meant to be
  passed*: a child gets its stdin/stdout by **receiving channel endpoints at spawn**.
  A process can mint a channel (both ends) and hand one end to a child — that is how
  pipes (`a | b`) and shells relaying their children's I/O work, with no runtime
  handle-passing:
  - terminal mints a pair, keeps one end (renders), hands the other to the shell at
    spawn → the shell has a console.
  - shell runs `ls`: mints a pair, hands one end to `ls` at spawn, keeps the other and
    relays to the terminal.
  - `a | b`: shell mints a pair, hands the write end to `a` and the read end to `b`.
  All bytes, zero runtime handle-passing.
- **Handle-passing over a channel** (delegating an arbitrary key through an open
  channel) is a *future, honest extension* of the same object — a "send key" op the
  kernel mediates — added when a broker/service-discovery workload forces it. It is
  **not** part of the founding core, by the no-speculative rule.

---

## 6. Devices & acquisition  *(acquisition + preemptible grab stack built; enumerate via SYS_QUERY_DEVS)*

- **`dev_open(class, index) → fd`** — e.g. `dev_open(DEV_KEYBOARD, 0)`,
  `dev_open(DEV_FB, 0)`. You ask the kernel for a device *by class*; it returns a key.
  The **`index` is real**: it selects the index-th registered instance of the class,
  and `dev_open(DEV_KEYBOARD, 1)` with a single keyboard is `E_NOENT` — never a silent
  alias of instance 0. **`dev_count(class)`** enumerates (how many before you index).
- **The class is a fact the driver declares, not a kernel value judgement.** A driver
  announces its class in its `.cdvrspec` `device { class: <name>; acquire: <fn> }`
  block; the framework registers the instance (with its Hardware node as the
  discriminator) after a successful bind. The kernel doesn't "know what a keyboard is" —
  `dev_open` is a query over the instances drivers declared. A boot-provided pseudo-
  device (the Limine framebuffer) registers the same way at init. New device = one more
  declaration, no syscall-layer edit.
- **Not by path** — `dev_open` takes a class, and the class is a fact a driver
  declared, not a name in a tree. The `/dev` tree is not the acquisition path: it
  carries the kernel's own nodes (`/dev/null`, `kernel/fs/devfs.cst`), and opening
  one of those is `open` through devfs, never `dev_open`. **Acquiring needs a
  hardware key** covering the class (`E_PERM` without one): `/init` receives one
  covering every class (`KEY_HW`), every other key is narrowed from one a process
  holds (`SYS_HW_NARROW`) and handed on at spawn. The terminal's `hw CLASSES cmd`
  is how a person grants one command a device. The same key has one class that is
  not a device: `HW_PROC` (`hw proc htop`) lets `SYS_PROC_KILL` end what the caller
  did not start, except `/init` and what `/init` started. Counting and describing devices
  (`DEV_COUNT`, `QUERY_DEVS`, `DEV_INFO`) needs no key.
- **Exclusive ownership, but preemptible.** One holder per physical device at a time
  (you cannot have two owners of the scanout, nor two readers of the raw key stream).
  A `dev_open` may **grab** the device from the current holder, forming a **stack**;
  on `close`/release ownership returns to the previous holder. The displaced holder is
  **notified** — its device-fd goes quiet/inactive until it regains ownership. The
  kernel only maintains the grab stack; *who grabs from whom* and the escape hatch to
  break a stuck grab are **userspace policy**. Only a holder of the class's key can
  grab at all, so a grab is a decision someone with the authority made.
- **Handoff coexists.** A windowed app does *not* `dev_open` the keyboard; it
  **receives** a derived input channel + a surface from the compositor at spawn. A
  fullscreen app `dev_open`s the hardware directly. Both are first-class; the kernel
  forces neither.
- **Network reporting:** `ifconfig` asks netd, which holds the ports, over the
  explicitly handed netd channel. Netproto version 3 identifies `REQ_IFINFO` by
  device port index; `EV_IFINFO` carries the address and mask/link in its header,
  followed by the 32-byte driver name, an i64 gateway and the port's 16 `NET_INFO`
  words (168 payload bytes), so asking about the network does not take the card
  from netd. Only a port netd does not serve is read from the card itself, which
  needs the network card's key (`hw net ifconfig`). An unconfigured interface
  is distinct from a missing service or a failed query.
  Receive mode is reported by the driver, not inferred from the presence of a
  setter. E1000 starts with host filtering; virtio-net negotiates its control
  queue and explicitly disables promiscuous reception. `NET_FLAG_PROMISC`
  means enabled; `NET_FLAG_PROMISC_UNKNOWN` means the device cannot confirm
  its mode. Filter commands are serialized and only acknowledged completions
  update the reported state.
  Virtio-net negotiates `VIRTIO_NET_F_STATUS` and reads the live 16-bit link
  status on every query; PCI presence is not link state. Configuration-change
  interrupts are acknowledged even when no receive queue completion is pending.
- **Disks are a class too (`DEV_BLOCK`), and a mount is a key's.** Every disk,
  every partition of a valid GPT (`ahci-p0p1`) and the live root (`ram0`) is a
  block device: raw sectors behind a key, described by `DEV_INFO` with
  `DEV_INFO_EXT` (size, sector size, model, mounted/root flags). The kernel keeps
  the one rule a filesystem needs: no raw write reaches a disk while a volume on it
  is mounted (`E_BUSY`), and one writer at a time. `SYS_MOUNT` puts the FAT32
  volume on a block device the caller holds into the tree; `SYS_UNMOUNT` takes it
  out after writing everything back, and refuses while anything is open on it.
  Partitioning and formatting are userspace (`lib/gpt`, `lib/fatfmt`, `mkfs`,
  `instalar` — docs/installer.md); the kernel only reads the table again when a
  key that wrote a whole disk is closed. The root is named by its partition's
  GUID (`root=uuid:`), never by the port the disk happens to be on.

---

## 7. Display & surfaces  *(designed)*

- **A surface is a backbuffer + present.** Physically: kernel-allocated pages mapped
  into the holder's address space (the surface-fd's `mmap` region) + a
  `present(damage_rect)` op that publishes the dirty rectangle to the scanout.
- **One owner of the scanout.** Backbuffer+present (not direct scanout) is chosen
  because it **generalises to N surfaces composited without a refactor** — the surface
  object is identical whether there is one fullscreen app or a compositor; only the
  *target* of `present` changes (real framebuffer → compositor). Direct scanout would
  work for a single surface and then break when a second owner appears (the classic
  fbcon-vs-DRM ownership war) — i.e. it would force the refactor we refuse.
- **The compositor is just a program.** A userspace process that holds the framebuffer
  surface and composites client surfaces. It is **optional** — a fullscreen app holds
  the framebuffer surface directly. The kernel does not privilege any "compositor".

---

## 8. Input  *(keyboard + mouse devices built; compositor relays focus + pointer; wterm forwards xterm mouse tracking)*

- **Keyboard = a device yielding RAW events.** `dev_open(DEV_KEYBOARD)` → an fd whose
  reads return raw event records (scancode, key down/up, modifier snapshot). Lossless;
  **the kernel applies no keymap.**
- **Keymap + cooking = userspace.** Layout (ABNT2/US/dvorak), what "Ctrl+C" means,
  dead keys, compose, future IME — all *policy*, all changeable, all in the terminal
  (or the app). Collapsing to ASCII in the kernel would be lossy (no key-up, no
  modifiers, no arrows/F-keys) *and* would put policy in the kernel — the
  historically-criticised legacy-VT mistake. Rejected. The layouts live in
  `/etc/keymaps` and `lib/keymap` applies them (in the compositor, and in the
  fullscreen shell when that is the holder); `keymap set` picks one.
- **LEDs are the holder's to drive.** Whether CapsLock is on is a fact of the
  layout, so it is userspace's; the keyboard only shows what it is told.
  `write(kbd_fd, &mask, 1)` — bit 0 Scroll, bit 1 Num, bit 2 Caps — sends it
  the LED command. Only the grab-stack top may (else `E_AGAIN`). The keyboard's
  ACK/RESEND come in on IRQ1 like keys, and 0xFE is also a key release (ABNT2's
  keypad point), so the kernel takes them as answers only while it awaits one.
- **Why one owner.** The framebuffer scanout is physically one (physical law). For
  input the physical event stream is one, and *someone* must decide who receives each
  event; multiplexing input (routing by focus, deciding who consumes a click) is
  **policy** → the kernel does the minimum: it hands the raw stream to **one** holder;
  whoever wants fan-out writes the multiplexer in userspace (the compositor).
  Single-consumer also avoids "every program sees every keystroke" (ambient keylogger).
- **Focus routing falls out of the channel model.** The holder of the keyboard (the
  compositor) reads raw events and **relays** them to the focused client's channel.
  "Who gets input" = "whom the holder forwards to" = a userspace decision. The kernel
  has no notion of focus. Mouse is the same shape (DEV_MOUSE / DEV_TABLET): the
  compositor reads raw deltas, applies the accel curve (accel.cst, a smoothstep
  gain tunable via /var/wm/pointer.cst), and relays button/wheel to the focused
  client. The wterm turns those into xterm mouse reports (SGR/X10) on the child's
  stdin when a TUI enabled tracking — mouse-in-terminal with no kernel change.
- **A fullscreen app may `dev_open` the keyboard/mouse itself** and read raw — no
  compositor required — once it holds their key: a game wanting raw mouse *is* the
  owner, and exclusivity hands it the raw stream. Either as what boots, or granted
  them by whoever holds them (`hw keyboard,mouse game` in a shell that may give them).

---

## 9. Terminal & shell  *(launch built; the programs are userspace, to come)* — not intrinsic

The kernel knows **nothing** about a shell, a terminal, or a tty. Both are ordinary
userspace programs.

- **The terminal** is a userspace process that holds the framebuffer surface + the
  keyboard device, renders text (cursor, scroll, colours — all its own policy),
  applies the keymap, and **serves console channels** to clients.
- **The shell** is a userspace program. It holds a **console channel** (received at
  spawn), reads keys / writes characters, and runs programs by naming them:
  `spawn(path)` → `wait`. It passes a console channel to each child it runs (that is
  how the child's stdio "inherits").

  It used to read the `.cse` into an `mmap`'d buffer and hand `spawn` the bytes,
  which is what the "no spawn-by-path" rule cost: an eager-committed copy of every
  program the shell launched, held for as long as the job lived, and no sharing
  between two shells running the same thing. The rule was also not true of the
  kernel, which already opened `/lib` by path in the middle of a spawn. Naming a
  source is *more* faithful to §1, not less — a path gets you a key through the
  kernel, and authority still travels only as keys.
- **Launch *(built)*.** The boot path loads `/init.cse` from the root volume
  (`vfs.open → proc_spawn_file → proc_start`, behind a bounded mount-wait, failing
  loud — never a silent hang) and runs it in ring 3. `init` is an ordinary file on the
  disk, not embedded: drop the terminal in as `/init.cse` and it launches, no kernel
  change. The terminal then `dev_open`s the surface + keyboard and spawns the shell with
  a console channel. A fullscreen app may run with no terminal at all.

  `/init.cse` is the compositor today, loaded from the root volume like any other
  file. The root itself is a block device the kernel builds from a bootloader
  module when one is present (mechanism); *which* programs are on it is a build
  profile (policy). Nothing about "init" is special-cased in the kernel.

Contrast with Unix: the Unix TTY subsystem (line discipline, termios, sessions, job
control, the controlling terminal) is a large *intrinsic kernel* thing. causticos
keeps **one** new concept (the channel) in the kernel and puts every terminal decision
in a swappable userspace program.

---

## 10. Lineage — why these choices

- **Plan 9 / modern-userspace school (causticos sides here):** byte streams, raw input
  with userspace keymap, backbuffer+present, console-is-a-stream, policy outside the
  kernel.
- **Rejected — legacy intrinsic (Unix VT/tty, kernel keymap, direct scanout):** bakes
  policy into the kernel; the criticised parts of Linux's console history.
- **Rejected — full capability (seL4/Fuchsia: CSpace, message+handle IPC primitive,
  no-ambient lockdown, capability-monopoly bootstrap):** too heavy and too closed.
  causticos is int-fd with *open* acquisition, not a sandbox-first capability OS.
- **The causticos twist:** the fd is *simultaneously* a file/channel/surface/device/
  process handle — one held mechanism, honest per-type ops, no `ioctl`. You acquire by
  asking the kernel or by handoff; the only hardware constraint is exclusivity
  (preemptible), not permission.

---

## 11. Status: built vs designed

**Built and verified (smp 1/2/4):**
- Boot (Limine, long mode, higher-half), SMP, memory (PMM buddy / slab heap / 4-level
  paging / per-aspace VMAs + fd table), scheduler with deferred reaper, time
  (PIT/LAPIC/HPET via ACPI), driver framework (`.cdvrspec` over PCI), AHCI + FAT32 +
  VFS, e1000 NIC.
- Ring-3 userspace + syscall ABI, CSE + ELF loaders.
- **Process model**: Process ≠ Thread, `spawn` (create-suspended, no fork), `wait`,
  deferred race-free reaper.
- **Polymorphic fd (`KObject`)**: every fd backs a `{type, refcount, ops, priv}` with a
  struct-of-fn-ptrs vtable; `VfsFile` is the `priv` of a `KOBJ_FILE`; a null op is an
  honest errno, never an `ioctl`. File read/write/close/lseek/readdir dispatch through
  it. Close-on-exit drains the fd table on aspace teardown (coe_smoke green). (Atomic
  refcount deferred to the channel work, when two fd tables first share a KObject.)
- **Surface** (`KOBJ_SURFACE`): the display key. `dev_open(DEV_FB)` mints a surface over
  the framebuffer; `SYS_MMAP|MMAP_FD` maps its kernel-allocated backbuffer into the
  holder (a `VMA_FILE` the surface owns — teardown unmaps without freeing, close frees);
  `SYS_PRESENT` blits the damage rect to the scanout. The scanout is mapped
  write-combining (PAT PA1 → WC, per-cpu); `fb.cst` reads the real bpp from Limine.
  `SYS_SURFACE_INFO` copies the surface's `{width, height, pitch, bpp_bytes, format}` so
  the holder can index the padded backbuffer. Proven ring-3 → screen: the fb smoke
  surface_info's the surface (and gates its draw on it), then does dev_open/mmap/present
  from a ring-3 CSE and the kernel confirms the pixels (smp 1/2/4). v0 backbuffer is one
  contiguous ≤4 MiB block (full-screen / non-contiguous is a refinement).
- **Device model** (the registry behind `dev_open`): one entry per device *instance*, not
  per class. `device_register(class, acquire, ctx)` appends; `dev_open(class, index)`
  resolves the index-th instance (index is **honest** — out-of-range is `E_NOENT`, not an
  alias); `dev_count(class)` enumerates. Drivers declare their class in the `.cdvrspec`
  `device { class; acquire }` block and the framework auto-registers after bind — no glue,
  no kernel-side switch. Proven: `devreg_smoke` (count + honest index, smp 1/2/4).
- **Channel** (`KOBJ_CHANNEL`): the founding IPC primitive — two endpoints over a pair of
  byte ring buffers; read/write are honest ops (dispatch via ko_read/ko_write, so
  SYS_READ/SYS_WRITE drive a channel fd), no framing/handle-passing in the kernel.
  `SYS_CHANNEL_CREATE` mints a pair. **Blocking parks, it does not poll**: a blocked
  endpoint sleeps until the peer's write/read/close calls `poll_wake_key` on the channel
  they share, and the readiness counter it reads first closes the lost-wakeup window —
  the same mechanism `SYS_POLL`, netdev and audio use. A wake reaches only the threads
  parked on that key (`ko_wait_key`: what each kind of object's waiters wait on), never
  every poller: when it reached them all, `seq 1 100000 | wc -l` took 84 s and an idle
  desktop cost 22% of a host core, against under a second and 9%. Measured on a two-thread ping-pong, the round trip went from
  5.39 ms (1 ms poll on both sides, compounding) to 52–890 µs; what is left is the
  scheduler's context-switch cost, not the channel's. The KObject **refcount is atomic**
  (lock xadd) so two aspaces can share an endpoint.
  **Endpoint handoff at spawn is live**: `SYS_SPAWN`'s `fdacts` hands the parent's
  KObjects to the still-suspended child as labelled keys, at fds the kernel picks;
  the child finds each by its label (`SYS_KEY`). Proven: a ring-3 child finds a
  channel endpoint by its label, blocks on read, wakes on the byte (smp 1/2/4).
- **Keyboard device** (`KOBJ_DEVICE`): `dev_open(DEV_KEYBOARD)` → an fd whose read drains
  a ring of **raw 2-byte events** (scancode + down/up + 0xE0-extended). The PS/2 handler
  decodes only the device protocol, **no keymap** — layout/meaning are userspace. Proven
  ring-3: a child dev_opens the keyboard, blocks on read, the kernel injects an event,
  the child exits with the scancode (smp 1/2/4). v0 has no exclusivity (grab stack later).
- Syscall ABI (flat-numbered, `SYS_COUNT = 27`): `kern_info`, `time_now`/`sleep`,
  `proc exit`/`getpid`/`yield`, `io_write_serial`, `mmap`/`munmap`,
  `open`/`read`/`write`/`close`/`lseek`, `spawn`/`wait`,
  `unlink`/`mkdir`/`rmdir`/`rename`/`stat`/`readdir`, `dev_open`/`dev_count`/`present`/
  `surface_info`, `channel_create`.
- **Boot → userspace handoff**: the boot path loads `/init.cse` from the FAT32 disk and
  runs it in ring 3 (bounded mount-wait, loud failure, no silent hang). Proven by a stub
  that writes a ring-3 serial marker. **This is the last kernel mechanism before the
  terminal — the kernel side of the userspace model is now complete.**

**Built since:**
- **A spawn names its source** (§4): `SpawnParams` carries a path or an fd, never the
  image, and `kernel/sys/imgcache.cst` maps one set of frames into every process
  running the same program — with reclaim under memory pressure and `E_TXTBSY` while
  a process is running from a file. `userspace/tests/imgt.cst` measures it.
- **Preemptible device ownership** (grab stack) — keyboard, mouse, and the framebuffer
  surface all ride `kernel/sys/grab.cst`; a non-top holder goes quiet, ownership returns
  on close.
- The **terminal** (wterm), the **shell**, and the **compositor** + window manager.
- `SYS_PROC_KILL` (forced, cross-cpu); file-fd handoff at spawn (fdacts); `thread_spawn`
  (multi-thread process, `SYS_THREAD_SPAWN`/`SYS_THREAD_EXIT`); signal-replacement event
  fds (`SYS_EVENT_SUBSCRIBE`); device enumeration (`SYS_QUERY_DEVS`).

**Designed here, not yet built:**
- **Granted, per-process namespaces** — the piece §2 is honest about not having: a
  root you were handed, so that even the first `open` resolves through a key rather
  than against the one global filesystem.
- **Handle-passing over a channel** beyond the current one-slot
  `SYS_FD_SEND`/`SYS_FD_RECV` (SCM_RIGHTS-style, several in flight).

---

*This document records decided design. When a piece is built, move it from §11
"designed" to "built" and keep the rest as the contract.*
