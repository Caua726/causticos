# causticos — userspace syscall ABI (v0)

The full contract a ring-3 program (and the `caustic-x86_64` backend's
syscall lib) needs to talk to the kernel. Pairs with
[CSE_FORMAT.md](CSE_FORMAT.md) (the executable container + entry ABI) and
[architecture.md](architecture.md) (*why* each call is shaped this way).

> Status: **v0, provisional** — numbers/layouts may still change until
> self-host (then `ABI_MAJOR` gates incompatible changes). Source of truth:
> `kernel/abi.cst` + the handlers in `kernel/sys/syshandlers.cst`.
> **`SYS_COUNT = 67`** (syscall `N` exists iff `N < SYS_COUNT`; probe it via
> `KERN_INFO`).
>
> All 65 are listed. §2 covers 0–26, §2b covers 27–64.

---

## 1. Calling convention

Identical register layout to Linux x86_64 — only the numbers and the
operation set differ.

- `rax` = syscall number; execute `syscall` (`0F 05`).
- args, in order: `rdi, rsi, rdx, r10, r8, r9` (System V order, but **`r10`
  not `rcx`** — `syscall` clobbers `rcx` with the return RIP).
- return in `rax`: **`< 0` is a causticos errno**, `>= 0` is a per-call success value.
- **changed:** `rax` (the result), and `rcx, r11`, which the `syscall`
  instruction itself overwrites. **Everything else is preserved** — the
  argument registers `rdi, rsi, rdx, r10, r8, r9` included, as on Linux.
  (Until 2026-10 the argument registers came back holding whatever the
  kernel's dispatch code had left in them.)

---

## 2. Syscalls

Args are listed by register. "→" is the `rax` return.

| #  | name | `rdi` | `rsi` | `rdx` | `r10` | `r8` | → |
|----|------|-------|-------|-------|-------|------|---|
| 0  | `KERN_INFO` | buf | buf_size | | | | bytes written, or size if buf_size=0 |
| 1  | `TIME_NOW_NS` | | | | | | monotonic ns since boot |
| 2  | `TIME_SLEEP_NS` | ns | | | | | 0 \| errno |
| 3  | `PROC_EXIT` | code | | | | | never returns |
| 4  | `PROC_GETPID` | | | | | | pid (tid if no Process) |
| 5  | `PROC_YIELD` | | | | | | 0 |
| 6  | `IO_WRITE_SERIAL` | buf | len | | | | bytes \| errno (kernel console; fd-less, for diagnostics) |
| 7  | `MMAP` | hint | len | prot | fd | | vaddr \| errno |
| 8  | `MUNMAP` | addr | len | | | | 0 \| errno |
| 9  | `OPEN` | path | path_len | flags | | | fd \| errno |
| 10 | `READ` | fd | buf | n | | | bytes (0 = EOF) \| errno |
| 11 | `WRITE` | fd | buf | n | | | bytes \| errno |
| 12 | `CLOSE` | fd | | | | | 0 \| errno |
| 13 | `LSEEK` | fd | off | whence | | | new offset \| errno |
| 14 | `SPAWN` | *SpawnParams | | | | | child pid \| errno |
| 15 | `WAIT` | pid | status_ptr | | | | exit code \| `E_AGAIN` |
| 16 | `UNLINK` | path | path_len | | | | 0 \| errno |
| 17 | `MKDIR` | path | path_len | | | | 0 \| errno |
| 18 | `RMDIR` | path | path_len | | | | 0 \| errno |
| 19 | `RENAME` | src | src_len | dst | dst_len | | 0 \| errno |
| 20 | `STAT` | path | path_len | out | | | 0 \| errno (out = `VfsStat`) |
| 21 | `READDIR` | fd | out | | | | 0 (entry) \| `E_NOENT` (end) (out = `VfsDirEntry`) |
| 22 | `DEV_OPEN` | class | index | flags | | | fd \| errno — `E_PERM` unless the caller holds a hardware key covering the class (see `HW_NARROW`) |
| 23 | `PRESENT` | fd | x | y | w | h | 0 \| errno |
| 24 | `CHANNEL_CREATE` | out_ptr | | | | | 0; writes `[fd_a, fd_b]` (2×i64) \| errno |
| 25 | `SURFACE_INFO` | fd | out | | | | 0; writes `{w,h,pitch,bpp,fmt}` (5×i64) \| errno |
| 26 | `DEV_COUNT` | class | | | | | count (≥ 0) |

### 2b. Syscalls 27–58

Appended after the first table was written, and each is documented at its number
in `kernel/abi.cst` — that comment is the source of truth for the exact layout of
whatever struct it fills.

| #  | name | args (`rdi, rsi, rdx, r10, r8`) | → |
|----|------|------|---|
| 27 | `COMMIT` | addr, len, prot | 0 \| errno — back a reserved range with frames |
| 28 | `DECOMMIT` | addr, len | 0 \| errno — drop the frames, keep the reservation |
| 29 | `SEG_CREATE` | npages, flags | fd \| errno — shareable RAM behind a key |
| 30 | `SEG_CLONE` | fd | fd \| errno — a second fd over the same frames |
| 31 | `SEG_COPY` | fd, off, ubuf, len, dir | 0 \| errno; dir 0 = seg→buf, 1 = buf→seg |
| 32 | `FD_SEND` | chan_fd, fd | 0 \| `E_AGAIN` (slot busy) — one-slot SCM_RIGHTS |
| 33 | `FD_RECV` | chan_fd | fd \| `E_AGAIN` (nothing pending) |
| 34 | `POLL` | entries, n, timeout_ns | n_ready \| errno (§5 `PollEntry`); n up to the caller's fd-table size (64, more once it has grown) |
| 35 | `PROC_KILL` | pid | 0 \| `E_NOENT` (not your descendant) — ends it and everything it started |
| 36 | `PROC_LIST` | entries, max | total count, the kernel row included (may exceed `max`: ask again with room; max 0 only counts) — no limit of its own (§5 `ProcInfo`) |
| 37 | `MEM_INFO` | out | 0; `[total_pages, free_pages, page_size, committed]` |
| 38 | `STATFS` | out | 0; `[total_bytes, free_bytes, block_size, flags]`; `STATFS_VOLATILE` (1) = gone at power off |
| 39 | `CPU_STAT` | out | ncpu; `[ncpu, busy_ns per cpu…, now_ns]`, cumulative |
| 40 | `TIME_WALL` | out | 0; raw RTC `[year,month,day,hour,min,sec]` |
| 41 | `POWEROFF` | | does not return — ACPI S5 |
| 42 | `REBOOT` | | does not return |
| 43 | `POWER_PENDING` | | what is asked of the power: 0, `POWER_OFF` (1), `POWER_REBOOT` (2); reading it does not make the caller a listener (`EVENT_POWER` does) |
| 44 | `STATX` | path, len, out | 0 \| errno — `stat` plus mtime |
| 45 | `EVENT_SUBSCRIBE` | pid, mask | fd \| errno — the signal replacement; records are `{pid, kind, code}`: `EVENT_EXIT` (1) for a child's exit, `EVENT_POWER` (2, pid 0, code = the `POWER_*` asked) for a power request. mask 0 = `EVENT_EXIT`; `EVENT_POWER` only when named |
| 46 | `THREAD_SPAWN` | entry, arg, stack_top, block | tid \| errno (same aspace); `block` is its thread block, its fs base (0 = none) |
| 47 | `THREAD_EXIT` | code | does not return |
| 48 | `QUERY_DEVS` | out, max | total device count |
| 49 | `DEV_INFO` | class, index, out | 0 \| errno — `DevInfo` (8 i64). With `DEV_INFO_EXT` OR'd into `class`, `out` takes 32 i64 and the class's own facts follow; for `DEV_BLOCK` (§4): sectors, sector size, `BLOCK_F_*` flags (mounted, volatile, partition, root, open for writing), the disk a partition is on, its start, number, GUIDs, and the disk's model |
| 50 | `NET_INFO` | net_fd, out | 0 \| errno — mtu, link state, frame_max |
| 51 | `GET_RANDOM` | buf, len | bytes \| errno |
| 52 | `RANDOM_QUALITY` | | `RANDOM_*` — says when the machine has no real entropy |
| 53 | `AUDIO_INFO` | audio_fd, out | 0 \| errno — the geometry the stream opened with |
| 54 | `CHAN_INFO` | chan_fd, out | 0 \| errno |
| 55 | `POWER_REQUEST` | kind | 0 \| `E_INVAL` — asks for `POWER_OFF`/`POWER_REBOOT` the way the power button does: whoever holds an `EVENT_POWER` queue is sent a record and closes its windows first; with none, or asked twice, the kernel acts at once |
| 56 | `POWER_CANCEL` | | 0 — the pending request is dropped (a window would not close) |
| 57 | `PROC_WAIT_INFO` | pid, out | as `WAIT` (15), and fills `[code, crashed, vector, error_code, rip, addr, name[16]]` — how the child ended, read as it is collected |
| 58 | `WATCH` | path, len | fd \| `E_INVAL` (not absolute, or too long) — the fd polls READABLE once the path, or for a directory an entry directly in it, has changed: a file opened for writing closed, a name created, removed or renamed. A read takes one i64, the changes since the last read, and never blocks (0 bytes when none). The path need not exist; names compare normalised and without regard to case |
| 59 | `PROC_EXIT_REASON` | code, reason | never returns — `PROC_EXIT` with the reason its code alone cannot carry (`END_REASON_*`, e.g. `END_REASON_OUTPUT_CLOSED`); the collector reads both out of `PROC_WAIT_INFO` |
| 60 | `KEY` | label, mask, out | fd \| `E_NOENT` — the key this process was handed at spawn whose label, under `mask`, equals `label` under it (`-1` compares the whole label); its whole label is written to `out` when that is not 0. `E_NOENT`: the spawner gave no such key, or it was closed |
| 61 | `DIR_OPEN` | path, len | dir_fd \| errno — a directory key for the directory an absolute path names (`E_NOTDIR` for a file). It holds the directory, not the path: a name resolved under it means the same directory after a rename moved it (or one of its parents), and nothing (`E_NOENT`) once the directory was removed — not even a new directory made in its place |
| 62 | `OPENAT` | dir_fd, path, len, flags | fd \| errno — `OPEN` for a name under a directory key, resolved where the directory is now (`.` and `..` taken, never above `/`); an absolute path is opened as it is. `E_NOTDIR` when `dir_fd` is no directory key, `E_NOENT` once its directory was removed (nothing is created then) |
| 63 | `DIR_RESOLVE` | dir_fd, path, len, out, cap | len \| errno — the absolute path a name under a directory key has now, NUL-terminated into `out`; `len` 0 is the directory itself. `E_RANGE` when it does not fit in `cap`; errors as `OPENAT` |
| 64 | `HW_NARROW` | hw_fd, mask | fd \| errno — a hardware key for part of the one at `hw_fd`, to hand a child: `mask` (bit `1 << class`) must be non-zero (`E_INVAL`) and lie inside the held key (`E_PERM`). A process may `DEV_OPEN` a class only while it holds a key covering it; the kernel makes one, covering every class (`HW_ALL`), and hands it to `/init` labelled `KEY_LABEL_HW` (12). Counting and describing devices needs no key |
| 65 | `DIR_LIST` | fd, buf, cap | bytes \| 0 \| errno — the next entries of a directory opened with `OPEN`, as many as fit in `buf`, one record each: `rec_len`, `size`, `mtime` (Unix seconds, 0 = not recorded), `attr`, `is_dir`, `name_len`, `id` (i64 words, 56 bytes) then the name, a NUL and padding to 8. 0 once there are no more; `E_INVAL` for `cap` below 312 (`DIR_LIST_MIN`), `E_NOTDIR` for a file. Shares its place in the directory with `READDIR`. One call lists what took a `READDIR` and a `STATX` per entry |
| 66 | `FILE_COPY` | src_fd, dst_fd, len | bytes \| 0 \| errno — up to `len` bytes (at most 16 MiB, `FILE_COPY_MAX`) copied by the kernel from `src_fd`'s offset to `dst_fd`'s, both moving on by what was copied; fewer at the source's end, 0 there. The bytes never pass through the caller. `E_INVAL` unless both are files and different open files; `E_BADF` for a source not open to read or a destination not open to write |
| 77 | `RING_CREATE` | sq_entries, out | fd \| errno — an async ring: a submission queue of `sq_entries` (a power of two, at most 4096) and a completion queue of twice that, in memory mapped into the caller; `out` gets `RingInfo` (address, the two sizes, the arrays' offsets, bytes). Files, channels, the network, timers: every operation (`NOP`, `READ`, `WRITE` by offset or position, `POLL`, `TIMEOUT`, `CANCEL`) goes through the same queues. A ring stays in its process (`E_PERM` to send it). Layout and operations: `kernel/abi.cst` at `SYS_RING_CREATE`; the program side: `userspace/lib/ioring` |
| 78 | `RING_ENTER` | fd, to_submit, min_complete, timeout_ns | taken \| errno — takes up to `to_submit` submissions, moves every waiting operation along, and returns once `min_complete` completions are in the queue (0: no wait) or `timeout_ns` passed (negative: none). An error only when it took nothing: `E_AGAIN` (the time passed, or no room for more in flight), `E_INTR` |
| 79 | `MOUNT` | block_fd, path, len, flags | 0 \| errno — the FAT32 volume on the block device the key names, mounted at `path` (absolute, not `/`, an existing directory nothing is mounted at: `E_NOENT`, `E_NOTDIR`, `E_EXIST`). The key is the authority, and the mount keeps its own hold on the device. `E_BUSY` when a volume on that disk is already mounted or a raw write to it is running; `E_INVAL` for a filesystem the kernel does not accept. While mounted, raw writes to the disk and its partitions are `E_BUSY` |
| 80 | `UNMOUNT` | path, len | 0 \| errno — the volume at exactly `path` leaves the tree after what is waiting is written and the disk's cache flushed. Needs a hardware key covering `DEV_BLOCK` (`E_PERM`). `E_INVAL` when nothing is mounted there; `E_BUSY` while a file, directory key or running program is open on it, another volume is mounted under it, and always for `/` |

**Pointers are user virtual addresses**; the kernel copies in/out and
validates them (bad pointer → `E_FAULT`). All sizes/counts are bytes unless
noted.

Per-call notes:

- **`MMAP`** (7): anonymous by default. `prot` = `MMAP_PROT_*` bits. If `prot`
  has the `MMAP_FD` bit set, **`r10` is an fd** whose object backs the
  mapping (a surface's backbuffer) and `len` is ignored — the object decides
  the size. `hint = 0` lets the kernel pick the VA; non-zero is honoured
  exactly (fail on overlap). Pages are mapped eagerly (no demand paging yet).
  **W^X:** `MMAP_PROT_WRITE | MMAP_PROT_EXEC` is `E_INVAL`, here and in
  `COMMIT` — no page is ever both writable and executable. A program that needs
  both maps the range twice.
- **`COMMIT`** (27): back a reserved range with frames, with the same `prot`
  bits and the same W^X refusal.
- **`READ`/`WRITE`** (10/11) work on **any fd kind**: a file, a channel
  endpoint, a keyboard device. They block where the object blocks (a channel
  read waits for bytes; a keyboard read waits for events; `0` from a channel
  = the peer closed = EOF).
- **`UNLINK`/`MKDIR`/`RMDIR`** (16–18): a missing entry or parent is `E_NOENT`;
  a file in a directory component is `E_NOTDIR`. `MKDIR` on an existing name
  returns `E_EXIST`. `UNLINK` refuses a directory with `E_ISDIR` **before**
  changing its entry; `RMDIR` refuses a nonempty directory with `E_NOTEMPTY`.
  Empty files remain separate entries even though FAT32 stores cluster 0 for
  all of them. Removal and rename identify the exact directory slot, not the
  data-cluster number; long-name entries are removed across cluster boundaries.
- **`STATX`** (44) exposes modification time in Unix epoch seconds; this ABI
  does not expose a birth-time field. New FAT32 file and directory entries
  store both creation date and creation time on disk from the same RTC sample
  as their initial write timestamp, at DOS's two-second resolution. Time zero
  is valid midnight when its date is present, not an unset timestamp. Content
  rewrites preserve the creation fields; existing entries are not backfilled.
- **`SPAWN`** (14): takes ONE pointer, to a `SpawnParams` (§5). Only a Process
  may spawn (`E_PERM` otherwise). The child's fd table starts **empty**; `fdacts`
  (a `[{label, src_fd}]` array, `n_acts ≤ 16`) is the *only* way it gets
  keys — see §6. The kernel picks each key's fd (the lowest free one) and the
  child finds it by its label with `KEY` (60): a key is found by what it is
  for, never by an agreed number. A label is opaque to the kernel — nonzero,
  and given once per spawn (`E_INVAL` otherwise); the std names them
  (`sys.KEY_STDIN`, `KEY_STDOUT`, `KEY_STDERR`, `KEY_DIR`, `KEY_TTY`,
  `KEY_WM`, `KEY_NET`, `KEY_SOUND`, … in `std/os/causticos.cst`). **No fd the
  kernel hands out is ever 0, 1 or 2**: the std reads those three as the
  stdio keys wherever they landed, so portable code that writes to 1 and 2
  reaches stdout and stderr and never one of its own descriptors.

  A spawn **names its source**; it does not carry the image. `src_kind` selects
  either a path the kernel opens (`SPAWN_SRC_PATH`) or an fd you already hold
  (`SPAWN_SRC_FD` — a file, or a **segment** for an image that never came from
  the filesystem, which is the `memfd_create` + `execveat` shape). An fd source
  is borrowed: it stays yours and you still close it.

  It used to take the bytes, and every caller paid the same three copies for it —
  an eager-committed one in the parent, a staging one in the kernel, and the
  loader's into the child — with nothing shared between two processes running the
  same program. The kernel now reads the source once into frames that every later
  spawn of that file maps instead of copying. While a process is running from a
  file, writing/unlinking/renaming it is `E_TXTBSY`.
  `argv` (r8) is an array of `argc` (r9) `{str_ptr, str_len}` i64 pairs, at
  most `ARGV_MAX` (256 KiB) of them counting each argument's length + 9 (its NUL
  and its pointer on the child's stack), else `E_2BIG` (-20) —
  the child's argument vector, copied onto its initial System V stack (at
  `_start`, `rsp` → `argc`, then `argv[0..n]`, NULL, **empty envp**, auxv). argv
  is **data, not authority**: the kernel never resolves it (a path in argv is
  just bytes; the child acts on it only through fds it was handed). `argc = 0`
  → the child's argv defaults to `["child"]`. fds = capability, argv = data —
  two separate explicit channels, nothing inherited.
- **`WAIT`** (15): `pid > 0` waits that child; reaps it; returns its exit code
  (also written to `status_ptr` as i64 if non-zero). The third argument is how
  long to wait, in ns, and it is read **only when bit 62 of `pid` is set**
  (`WAIT_HAS_TIMEOUT`) — a caller that does not set it gets the old five-second
  window, so a program that never heard of this argument (the kernel's own
  embedded smoke CSE among them) keeps working. With the bit: **0 answers at
  once** (`E_AGAIN` while the child runs), **positive** is a window of that
  length, **negative waits until it exits**. A kill interrupts any of them with
  `E_INTR`; a pid that is not your child is `E_NOENT`. See
  `SYS_PROC_WAIT_INFO`, which takes the same argument.
- **`DEV_OPEN`** (22): acquire a device *by class* (§5) — never by path. The
  `/dev` tree exists, but it is not this call: it holds the kernel's own nodes
  (`null`) and opening one goes through `open`/devfs, not `DEV_OPEN`. No
  permission gate — any program may ask. `index` selects the *index-th*
  instance of the class and is **real**: `DEV_OPEN(DEV_KEYBOARD, 1)` with one
  keyboard is `E_NOENT`, never a silent alias of instance 0. `flags` is 0 in
  v0. Pair with `DEV_COUNT` to enumerate. `E_NOMEM` means the instance exists
  but minting its object failed.
- **`PRESENT`** (23): publish a surface's damage rect `[x,y,w,h]` to the
  scanout. Only a surface fd has it; other fds → `E_INVAL`.
- **`SURFACE_INFO`** (25): the read-counterpart of `PRESENT`. Copies the
  surface's `{width, height, pitch, bpp_bytes, format}` (5×i64 = 40 B) to
  `out` so the holder can index its `mmap`'d backbuffer (`pitch` may exceed
  `width × bpp` when rows are padded). `format` is `SURFACE_FMT_XRGB8888 (0)`
  in v0. Non-surface fd → `E_INVAL`.
- **`DEV_COUNT`** (26): how many instances of `class` are registered (≥ 0).
  The enumeration counterpart of `DEV_OPEN`: ask, then `DEV_OPEN` each index
  `0..count-1`. An unserved class is honestly `0`, not an error. Pure query.
- **`DEV_BLOCK`** (class 10, through `DEV_OPEN`): a disk or partition's sectors,
  raw. Positions are bytes and every read, write and seek moves whole sectors
  (`E_INVAL` otherwise); ring reads and writes take an offset as on a file.
  Past the end: reads give 0, writes `E_NOSPC` — a partition reaches only its
  own sectors. `DEV_OPEN_WRITE` asks for writing: one writer per device
  (`E_BUSY`), and every write is `E_BUSY` while a volume on that disk is
  mounted, so nothing writes under the root's filesystem. Closing a key that
  wrote flushes the disk's cache and, for a whole disk, reads its GPT again:
  partitions that changed are gone and new ones registered; if one that would
  change is open or mounted, nothing changes and the close answers `E_BUSY`.
  An index keeps naming the same device name for the whole boot.

---

## 3. Errnos (`rax < 0`)

| value | name | | value | name |
|---|---|---|---|---|
| 0 | `E_OK` | | -9 | `E_NOENT` |
| -1 | `E_INVAL` | | -10 | `E_EXIST` |
| -2 | `E_NOSYS` | | -11 | `E_ISDIR` |
| -3 | `E_FAULT` | | -12 | `E_NOTDIR` |
| -4 | `E_BADF` | | -13 | `E_MFILE` |
| -5 | `E_NOMEM` | | -14 | `E_NOSPC` |
| -6 | `E_RANGE` | | -15 | `E_IO` |
| -7 | `E_PERM` | | -16 | `E_PIPE` (write to a channel whose far end closed) |
| -8 | `E_AGAIN` | | -17 | `E_TXTBSY` (change a file a live process was loaded from) |
| | | | -18 | `E_INTR` (kernel-internal: the caller is being terminated) |
| | | | -19 | `E_NOEXEC` (spawn: not an image this system runs) |
| | | | -20 | `E_2BIG` (spawn: more than `ARGV_MAX` of arguments) |
| | | | -21 | `E_NOTEMPTY` (rmdir: the directory still has entries) |
| | | | -22 | `E_CANCELED` (an async ring's operation taken back by `RING_CANCEL`) |
| | | | -23 | `E_BUSY` (in use: a mounted volume's disk written raw, a second writer on a block device, unmounting a volume with files open) |

---

## 4. Constants

```
MMAP_PROT_READ  = 1     MMAP_PROT_WRITE = 2     MMAP_PROT_EXEC = 4
MMAP_FD         = 0x10   # OR into prot → r10 is an fd-backed mapping
# WRITE | EXEC together is E_INVAL (W^X); map the range twice instead.

O_RDONLY = 0x0000   O_WRONLY = 0x0001   O_RDWR  = 0x0002
O_CREAT  = 0x0040   O_EXCL   = 0x0080   O_TRUNC = 0x0200   O_APPEND = 0x0400

SEEK_SET = 0   SEEK_CUR = 1   SEEK_END = 2

DEV_FB        = 0    # framebuffer → a surface
DEV_KEYBOARD  = 1    # keyboard   → a raw-event device
DEV_BLOCK     = 10   # a disk ("ahci-p0"), a GPT partition ("ahci-p0p1"), the live root ("ram0")
DEV_OPEN_WRITE = 1   # DEV_OPEN flags: a block device for writing (one writer per device)
HW_BLOCK      = 0x400  # the hardware-key bit for DEV_BLOCK, MOUNT and UNMOUNT

DEV_INFO_EXT  = 0x100000000   # OR'd into DEV_INFO's class: 32 i64 out
BLOCK_W_SECTORS = 8   BLOCK_W_SECSIZE = 9   BLOCK_W_FLAGS = 10   BLOCK_W_PARENT = 11
BLOCK_W_START = 12    BLOCK_W_PARTNUM = 13  BLOCK_W_GUID = 14 (2 words)
BLOCK_W_TYPE = 16 (2) BLOCK_W_ID = 18       BLOCK_W_MODEL = 20 (6 words, 48 bytes)
BLOCK_F_MOUNTED = 1   BLOCK_F_VOLATILE = 2  BLOCK_F_PARTITION = 4
BLOCK_F_ROOT = 8      BLOCK_F_WRITER = 16

ABI_MAJOR = 0   ABI_MINOR = 15  KERN_INFO_SIZE = 48
```

---

## 5. Data layouts

All integers little-endian. Field offsets matter — these are the byte
layouts the kernel reads/writes.

**`KernInfo`** (48 B, from `KERN_INFO`): six i64 —
`info_size, abi_major, abi_minor, syscalls_max (=SYS_COUNT), page_size (4096), flags`.

**`VfsStat`** (32 B, from `STAT`): four i64 — `size, first_cluster, attr, is_dir`.

**`VfsDirEntry`** (from `READDIR`): `name[256]` (u8, NUL-padded), then five i64 —
`name_len, first_cluster, size, attr, is_dir`.

`READDIR` returns `E_NOENT` only when iteration reaches the end. Callers must
distinguish that normal termination from `E_IO`, `E_INVAL` and other errors.
The FAT32 adapter translates its internal directory return codes before they
reach this ABI; an empty directory is not an invalid-argument failure.

**`SpawnParams`** (72 B, `SPAWN`'s only argument): nine i64 —
`src_kind, src_fd, path_uptr, path_len, fdacts_uptr, n_acts, argv_uptr, argc,
budget`. `src_kind` is `SPAWN_SRC_PATH (0)` or `SPAWN_SRC_FD (1)`; anything else
is `E_INVAL`, because a source is named explicitly rather than inferred from
whichever field happens to be non-zero. `budget` 0 = no
ceiling; > 0 caps the child's `committed_bytes`.

**`FdAction`** (16 B; `SPAWN`'s `fdacts` is an array of these): two i64 —
`label, src_fd`. Hands the child the KObject the parent holds at `src_fd`
(the parent keeps its own) as the key labelled `label`, at an fd the kernel
picks. A `src_fd` the parent does not hold gives nothing.

**Thread block** (64 B, at a thread's fs base — ring 3 reads it as `fs:[off]`):
three i64, then zeros reserved for later words —
`stack_low` (lowest committed byte of the thread's stack; a dynamic-stack
program's prologue probes compare against it and lower it as they commit
more), `self` (the block's own address), `stack_floor` (the bottom of the
stack's reservation — growth stops there: stack overflow). The loader writes
the first thread's in the top 64 bytes of its stack; `THREAD_SPAWN` takes the
one the spawner wrote for the stack it made (`std/os/causticos.cst`
`thread_start` does both). Only ring 3 reads it; the kernel loads each
thread's fs base when the thread is switched in.

**Keyboard event** (2 B per event; `READ` on a `DEV_KEYBOARD` fd returns a
multiple of 2): byte 0 = scancode (PS/2 set-1, `0..0x7F`); byte 1 = flags —
**bit0 = pressed** (1) / released (0), **bit1 = extended** (was `0xE0`-prefixed).
The kernel applies **no keymap** — scancode→char/layout is your job
(`userspace/lib/keymap` does it, in the layout `/var/keymap` or `/etc/keymap`
names). `WRITE` of one byte sets the keyboard's LEDs: bit 0 Scroll Lock, bit 1
Num Lock, bit 2 Caps Lock; `E_AGAIN` when another holder has the keyboard,
`E_IO` when it does not acknowledge.

---

## 6. Usage patterns (what the terminal/shell actually do)

**Draw on screen (fullscreen app or compositor):**
```
fd  = DEV_OPEN(DEV_FB, 0, 0)
SURFACE_INFO(fd, &info)                           # {w,h,pitch,bpp,fmt} (5×i64)
va  = MMAP(0, 0, MMAP_PROT_WRITE | MMAP_FD, fd)   # backbuffer, len ignored
... write 32bpp pixels at va + y*info.pitch + x*info.bpp ...
PRESENT(fd, x, y, w, h)                            # blit damage to the scanout
```

**Read the keyboard (raw):**
```
kfd = DEV_OPEN(DEV_KEYBOARD, 0, 0)
READ(kfd, &ev, 2)        # ev[0]=scancode, ev[1]=flags; blocks for an event
# apply your keymap + modifier tracking here (userspace: lib/keymap key())
WRITE(kfd, &leds, 1)     # light CapsLock/NumLock when they change (lib/keymap locks())
```

**IPC / give a child its console (the founding pattern):**
```
CHANNEL_CREATE(&fds)                 # fds[0]=fd_a (keep), fds[1]=fd_b (hand off)
acts = [ {label: KEY_STDIN, src_fd: fd_b} ]
sp   = { src_kind: SPAWN_SRC_PATH, path: "/cat.cse", path_len: 8,
         fdacts: acts, n_acts: 1 }
pid  = SPAWN(&sp)                       # child gets the endpoint as its stdin key
WRITE(fd_a, buf, n)  /  READ(fd_a, buf, n)   # talk to the child; child reads KEY(KEY_STDIN)
WAIT(pid, &status)
```
A console **is** a channel: the terminal keeps one end (renders the bytes the
shell writes, feeds the keys it typed), the shell holds the other as stdio.
For a pipe `a | b`, mint a pair and hand the write end to `a`, the read end to `b`.

**Run a program (the shell):** name it, do not carry it.
```
argv = [{ "cat",3 }, { "foo.txt",7 }]               # parsed from the command line
sp   = { src_kind: SPAWN_SRC_PATH, path: "/cat.cse", path_len: 8,
         fdacts: console_acts, n_acts: n, argv: argv, argc: 2 }
pid  = SPAWN(&sp)                                   # console = capability, argv = data
WAIT(pid, &status)
```
This used to be six lines — open, lseek to the end, mmap, read, spawn, munmap —
because SPAWN took the bytes. Every one of them cost a full eager-committed copy
of the program in the caller, and no two processes running it shared anything.

**Run an image you built in memory** (a compiler that never wrote its output to
disk). A segment is a key, so this stays inside the model:
```
sfd = SEG_CREATE(npages, 0)                   # shareable RAM behind an fd
SEG_COPY(sfd, 0, img, len, 1)                 # 1 = write into the segment
sp  = { src_kind: SPAWN_SRC_FD, src_fd: sfd, argv: argv, argc: 1 }
pid = SPAWN(&sp)
CLOSE(sfd)                                    # the image was read at spawn
```

---

## 7. Where the detail lives

This file is the shape of the ABI. For the exact byte layout of a struct a call
fills — `PollEntry`, `ProcInfo`, `DevInfo`, `NetInfo`, `AudioInfo`, `Statx` —
read the comment at that number in `kernel/abi.cst`, which is what the handlers
are written against and therefore cannot drift from them.

## 8. The userspace side

All of it exists. The syscall wrappers live in the Caustic stdlib
(`std/os/causticos.cst`) — `spawn_path`, `spawn_fd`, `open_read`, `dev_open`,
`poll`, and the rest — and the keymap, the 8x8 font, the terminal and the shell
are ordinary programs under `userspace/`. This section used to be a to-do list
addressed to whoever was writing them.
