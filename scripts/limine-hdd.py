#!/usr/bin/env python3
"""limine-hdd.py — Limine's BIOS hard-disk boot code, as the installer writes it.

`limine bios-install` puts two things on a disk: a 512-byte boot sector at LBA 0
and "stage 2" in the GPT's BIOS boot partition. Limine ships them as one file,
limine-bios-hdd.bin, but packaged Limine (this host's /usr/share/limine) does not
install it: it lives inside the `limine` program. The causticos installer runs on
causticos, where there is no `limine` to run, so it needs the bytes themselves.

They are taken from the host's `limine`, the same one that made the ISO, by letting
it install onto two scratch GPT images whose BIOS boot partition is filled with
0x00 in one and 0xFF in the other. What `limine` wrote is identical in both; what
it did not write differs. Stage 2 is therefore every byte of the partition up to
the first byte that differs, and the boot sector is LBA 0. (The fields it patches
in that sector — where stage 2 is, and the disk's own timestamp and partition
table — the installer patches again for the disk it installs to, exactly as
`limine bios-install` does: limine.c, bios_install.)

    limine-hdd.py OUT [--limine PATH]
writes OUT: the 512-byte boot sector followed by stage 2 — the layout of
limine-bios-hdd.bin itself.
"""
import os, struct, subprocess, sys, tempfile, uuid, zlib

SS = 512
SECTORS = 16384                 # 8 MiB: room for stage 2, which is well under 1 MiB
PART_FIRST, PART_LAST = 34, 8191
BIOS_BOOT = uuid.UUID("21686148-6449-6e6f-744e-656564454649")


def gpt_image(path, fill):
    img = bytearray(SECTORS * SS)
    # protective MBR
    img[446 + 4] = 0xEE
    struct.pack_into("<II", img, 446 + 8, 1, SECTORS - 1)
    img[446 + 1:446 + 4] = b"\x00\x02\x00"
    img[446 + 5:446 + 8] = b"\xff\xff\xff"
    img[510:512] = b"\x55\xaa"
    entries = bytearray(128 * 128)
    entries[0:16] = BIOS_BOOT.bytes_le
    entries[16:32] = uuid.uuid4().bytes_le
    struct.pack_into("<QQ", entries, 32, PART_FIRST, PART_LAST)
    ecrc = zlib.crc32(entries)
    last_usable = SECTORS - 34
    disk = uuid.uuid4().bytes_le

    def header(my, alt, ent_lba):
        h = bytearray(92)
        h[0:8] = b"EFI PART"
        struct.pack_into("<IIIIQQQQ", h, 8, 0x10000, 92, 0, 0, my, alt, 34, last_usable)
        h[56:72] = disk
        struct.pack_into("<QIII", h, 72, ent_lba, 128, 128, ecrc)
        struct.pack_into("<I", h, 16, zlib.crc32(h))
        return h

    img[SS:SS + 92] = header(1, SECTORS - 1, 2)
    img[2 * SS:2 * SS + len(entries)] = entries
    bk = (SECTORS - 33) * SS
    img[bk:bk + len(entries)] = entries
    img[(SECTORS - 1) * SS:(SECTORS - 1) * SS + 92] = header(SECTORS - 1, 1, SECTORS - 33)
    img[PART_FIRST * SS:(PART_LAST + 1) * SS] = bytes([fill]) * ((PART_LAST + 1 - PART_FIRST) * SS)
    with open(path, "wb") as f:
        f.write(img)


def main():
    args = sys.argv[1:]
    limine = "limine"
    if "--limine" in args:
        i = args.index("--limine")
        limine = args[i + 1]
        del args[i:i + 2]
    if len(args) != 1:
        sys.exit(__doc__)
    out = args[0]
    with tempfile.TemporaryDirectory() as td:
        imgs = []
        for fill in (0x00, 0xFF):
            p = os.path.join(td, "d%02x.img" % fill)
            gpt_image(p, fill)
            r = subprocess.run([limine, "bios-install", "--quiet", p], capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit("limine-hdd: limine bios-install failed:\n" + r.stderr)
            imgs.append(open(p, "rb").read())
    a, b = imgs
    base = PART_FIRST * SS
    n = 0
    end = (PART_LAST + 1) * SS
    while base + n < end and a[base + n] == b[base + n]:
        n += 1
    if n == 0 or base + n == end:
        sys.exit("limine-hdd: could not find where stage 2 ends")
    if a[:512] != b[:512] or a[510:512] != b"\x55\xaa":
        sys.exit("limine-hdd: the boot sectors differ")
    loc = struct.unpack_from("<Q", a, 0x1A4)[0]
    if loc != base:
        sys.exit("limine-hdd: stage 2 is not where the boot sector says (%#x)" % loc)
    with open(out + ".tmp", "wb") as f:
        f.write(a[:512] + a[base:base + n])
    os.replace(out + ".tmp", out)


if __name__ == "__main__":
    main()
