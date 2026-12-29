#!/usr/bin/env bash
# build.sh — the Linux desktop guest's initramfs, from this machine's own
# weston: weston + desktop-shell (pixman renderer, DRM on bochs), udev, seatd,
# and keylat autolaunched. Every binary with the libraries ldd says it needs.
#
#   bench/linux/desktop/build.sh <out.cpio>
#
# Uncompressed, so the guest's boot does not include unpacking it.
set -euo pipefail
OUT="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
KVER="$(uname -r)"
WORK="$(dirname "$OUT")/desk-root"
GEN="$(dirname "$OUT")/desk-gen"
rm -rf "$WORK" "$GEN"
mkdir -p "$WORK"/{proc,sys,dev,run,tmp,root,etc,lib/modules,usr/bin,usr/lib} "$GEN"
ln -s usr/bin "$WORK/bin"
ln -s usr/lib "$WORK/lib64"
ln -s ../usr/lib "$WORK/usr/lib64"

# keylat, against the protocols as this machine's wayland-protocols has them.
P=/usr/share/wayland-protocols/stable
for x in xdg-shell/xdg-shell presentation-time/presentation-time; do
    n="$(basename "$x")"
    wayland-scanner client-header "$P/$x.xml" "$GEN/$n-client-protocol.h"
    wayland-scanner private-code "$P/$x.xml" "$GEN/$n-protocol.c"
done
gcc -O2 -I"$GEN" -o "$WORK/usr/bin/keylat" "$HERE/keylat.c" \
    "$GEN/xdg-shell-protocol.c" "$GEN/presentation-time-protocol.c" -lwayland-client
musl-gcc -static -O2 -o "$WORK/init" "$HERE/init.c"

# The display driver, uncompressed for finit_module.
zstd -q -d -f "/usr/lib/modules/$KVER/kernel/drivers/gpu/drm/tiny/bochs.ko.zst" -o "$WORK/lib/modules/bochs.ko"

BINS=(/usr/bin/weston /usr/bin/seatd /usr/bin/udevadm /usr/lib/systemd/systemd-udevd
      "$WORK/usr/bin/keylat")
# What weston loads by name rather than links: the DRM backend, desktop-shell
# and the client it runs for the panel and background. Not the remote and
# capture backends, which bring a video codec stack with them.
MODS=(/usr/lib/libweston-15/drm-backend.so /usr/lib/weston/desktop-shell.so
      /usr/lib/weston/weston-desktop-shell)
copy() {   # copy <path> into the image at the same path
    local f="$1"
    [ -e "$WORK$f" ] && return 0
    mkdir -p "$WORK$(dirname "$f")"
    cp -aL "$f" "$WORK$f"
}
for b in "${BINS[@]}"; do [ "$b" = "$WORK/usr/bin/keylat" ] || copy "$b"; done
for m in "${MODS[@]}"; do copy "$m"; done
# Every library of every one of them, and the loader.
LIBS=$( { for f in "${BINS[@]}" "${MODS[@]}"; do ldd "$f" 2>/dev/null || true; done; } \
        | grep -oE '/[^ ]+\.so[^ ]*' | sort -u)
for l in $LIBS; do copy "$l"; done
# Libraries those libraries open at run time.
for l in /usr/lib/libnss_files.so.2 /usr/lib/libgcc_s.so.1; do [ -e "$l" ] && copy "$l"; done
copy /usr/lib/ld-linux-x86-64.so.2

# Data: keymaps, libinput's device quirks, the shell's images, a font for its
# panel, udev's rules.
mkdir -p "$WORK/usr/share"
cp -a /usr/share/X11 "$WORK/usr/share/" 2>/dev/null || true
cp -a /usr/share/xkeyboard-config-2 /usr/share/libinput "$WORK/usr/share/"
cp -a /usr/share/weston "$WORK/usr/share/"
mkdir -p "$WORK/usr/share/fonts" "$WORK/etc/fonts"
cp -a /etc/fonts/. "$WORK/etc/fonts/"
for f in $(fc-match -f '%{file}\n' sans monospace); do copy "$f"; done
mkdir -p "$WORK/usr/lib/udev/rules.d"
for r in 50-udev-default 60-drm 60-input-id 60-persistent-input 70-mouse 99-systemd; do
    [ -e "/usr/lib/udev/rules.d/$r.rules" ] && cp "/usr/lib/udev/rules.d/$r.rules" "$WORK/usr/lib/udev/rules.d/"
done
printf 'root:x:0:0:root:/root:/bin/sh\n' > "$WORK/etc/passwd"
printf 'root:x:0:\nvideo:x:985:\ninput:x:984:\nseat:x:983:\n' > "$WORK/etc/group"

cat > "$WORK/etc/weston.ini" <<'INI'
[core]
idle-time=0
require-input=false

[shell]
background-color=0xff202830
locking=false
animation=none
startup-animation=none

[keyboard]
keymap_layout=us

[input-method]
path=

[autolaunch]
path=/usr/bin/keylat
INI

(cd "$WORK" && find . | cpio -o -H newc --quiet) > "$OUT"
echo "build.sh: $(du -h "$OUT" | cut -f1) in $OUT"
