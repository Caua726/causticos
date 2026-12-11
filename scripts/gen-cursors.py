#!/usr/bin/env python3
# gen-cursors.py — the compositor's cursor shapes, as row bitmasks.
#
# Each shape is drawn here as its FILL (the white part); the black outline is
# worked out from it, one pixel round every filled one, so every shape has the
# same edge. Black marks inside a shape ('#') stay black: an hourglass's sand,
# a magnifier's sign. The output is userspace/wm/comp_cursors.cst, a table the
# compositor draws from: per shape its size and hotspot, then per row an
# outline mask and a fill mask (bit c = column c).
#
#   python3 scripts/gen-cursors.py
#
# Shapes are numbered as wmp.CURSOR_* (CSS's names, in Wayland cursor-shape-v1
# order). Several CSS shapes draw the same (n-resize and s-resize are the
# vertical double arrow); those share a table entry.
import math, os

W = H = 24          # the largest a shape may be

def blank():
    return [[0] * W for _ in range(H)]

def from_rows(rows):
    g = blank()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch == 'o': g[y][x] = 1
            elif ch == '#': g[y][x] = 2
    return g

def disc(g, cx, cy, r, v=1):
    for y in range(H):
        for x in range(W):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r: g[y][x] = v

def ring(g, cx, cy, r0, r1, v=1):
    for y in range(H):
        for x in range(W):
            d = math.hypot(x - cx, y - cy)
            if r0 <= d <= r1: g[y][x] = v

def rect(g, x0, y0, w, h, v=1):
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w):
            if 0 <= x < W and 0 <= y < H: g[y][x] = v

def line(g, x0, y0, x1, y1, t, v=1):
    for y in range(H):
        for x in range(W):
            # distance from (x,y) to the segment
            dx, dy = x1 - x0, y1 - y0
            l = dx * dx + dy * dy
            u = max(0, min(1, ((x - x0) * dx + (y - y0) * dy) / l)) if l else 0
            px, py = x0 + u * dx, y0 + u * dy
            if math.hypot(x - px, y - py) <= t / 2: g[y][x] = v

def tri(g, pts, v=1):
    (ax, ay), (bx, by), (cx, cy) = pts
    def s(px, py, qx, qy, rx, ry): return (px - rx) * (qy - ry) - (qx - rx) * (py - ry)
    for y in range(H):
        for x in range(W):
            d1 = s(x + .5, y + .5, ax, ay, bx, by)
            d2 = s(x + .5, y + .5, bx, by, cx, cy)
            d3 = s(x + .5, y + .5, cx, cy, ax, ay)
            if not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0)): g[y][x] = v

def paste(dst, src, ox, oy):
    for y in range(H):
        for x in range(W):
            if src[y][x] and 0 <= x + ox < W and 0 <= y + oy < H:
                dst[y + oy][x + ox] = src[y][x]

ARROW = from_rows([
    "o",
    "oo",
    "ooo",
    "oooo",
    "ooooo",
    "oooooo",
    "ooooooo",
    "oooooooo",
    "ooooooooo",
    "oooooo",
    "ooooo",
    "oo.oo",
    "o..oo",
    "....oo",
    "....oo",
])

def arrow_with(badge, bx=8, by=10):
    g = blank()
    paste(g, ARROW, 1, 1)
    paste(g, badge, bx, by)
    return g

def badge_plus():
    g = blank(); rect(g, 1, 1, 7, 7); rect(g, 4, 2, 1, 5, 2); rect(g, 2, 4, 5, 1, 2); return g

def badge_q():
    return from_rows([
        "",
        ".ooooo",
        ".o###o",
        ".ooo#o",
        "..o#oo",
        "..o#o",
        "..ooo",
        "..o#o",
        "..ooo",
    ])

def badge_menu():
    g = blank(); rect(g, 1, 1, 8, 7); rect(g, 2, 2, 6, 1, 2); rect(g, 2, 4, 6, 1, 2); rect(g, 2, 6, 6, 1, 2); return g

def badge_hourglass():
    return from_rows([
        "",
        ".ooooooo",
        "..o###o",
        "...o#o",
        "....o",
        "...o#o",
        "..o###o",
        ".ooooooo",
    ])

def badge_link():
    g = blank()
    rect(g, 1, 1, 8, 8)
    line(g, 3, 6, 6, 3, 1.2, 2); rect(g, 4, 3, 3, 1, 2); rect(g, 6, 3, 1, 3, 2)
    return g

def badge_noentry():
    g = blank(); disc(g, 5, 5, 4.4); ring(g, 5, 5, 2.4, 3.5, 2); line(g, 3, 7, 7, 3, 1.3, 2); return g

def hand_pointer():
    return from_rows([
        "",
        "......o",
        ".....ooo",
        ".....ooo",
        ".....ooo",
        ".....ooo",
        ".....oooooo",
        ".....oooooooooo",
        ".....ooooooooooo",
        "..oo.ooooooooooo",
        "..ooooooooooooooo",
        "...oooooooooooooo",
        "....ooooooooooooo",
        "....oooooooooooo",
        ".....ooooooooooo",
        ".....oooooooooo",
        "......ooooooooo",
        "......ooooooooo",
    ])

def hand_open():
    return from_rows([
        "",
        "........oo.oo",
        "......o.oo.oo.o",
        "......o.oo.oo.o",
        "......oooooooooo",
        "...o..oooooooooo",
        "...oo.oooooooooo",
        "....ooooooooooooo",
        "....oooooooooooo",
        ".....ooooooooooo",
        ".....oooooooooo",
        "......ooooooooo",
        "......oooooooo",
    ])

def hand_closed():
    return from_rows([
        "",
        "",
        "",
        "......oo.oo.oo",
        ".....oooooooooo",
        "....ooooooooooo",
        "....ooooooooooo",
        ".....oooooooooo",
        ".....ooooooooo",
        "......oooooooo",
        "......ooooooo",
    ])

def hourglass():
    g = blank()
    rect(g, 3, 1, 13, 2); rect(g, 3, 19, 13, 2)
    tri(g, [(4, 3), (15, 3), (9.5, 11)]); tri(g, [(4, 19), (15, 19), (9.5, 11)])
    rect(g, 9, 9, 2, 4)
    tri(g, [(6.5, 5), (12.5, 5), (9.5, 9.5)], 2)
    tri(g, [(5.5, 18), (13.5, 18), (9.5, 15)], 2)
    return g

def cross_thin():
    g = blank(); rect(g, 10, 1, 1, 19); rect(g, 1, 10, 19, 1)
    rect(g, 9, 9, 3, 3, 0); return g

def cross_thick():
    g = blank(); rect(g, 7, 2, 5, 15); rect(g, 2, 7, 15, 5); return g

def ibeam_h():
    g = blank(); rect(g, 3, 7, 13, 2); rect(g, 2, 4, 2, 8); rect(g, 15, 4, 2, 8); return g

def not_allowed():
    g = blank(); ring(g, 10, 10, 5.5, 8.5); line(g, 5, 15, 15, 5, 3); return g

def magnifier(sign):
    g = blank()
    ring(g, 8, 8, 4.5, 7.5); disc(g, 8, 8, 4.4, 1)
    rect(g, 5, 8, 7, 1, 2)
    if sign == '+': rect(g, 8, 5, 1, 7, 2)
    line(g, 13, 13, 18, 18, 3.4)
    return g

def bars(vertical):
    g = blank()
    if vertical:
        rect(g, 9, 2, 1, 17, 2); rect(g, 11, 2, 1, 17, 2); rect(g, 8, 2, 5, 17)
        rect(g, 9, 2, 1, 17, 2); rect(g, 11, 2, 1, 17, 2)
        tri(g, [(7, 7), (7, 14), (2.5, 10.5)]); tri(g, [(13, 7), (13, 14), (17.5, 10.5)])
        rect(g, 5, 10, 3, 1); rect(g, 13, 10, 3, 1)
    else:
        rect(g, 2, 8, 17, 5); rect(g, 2, 9, 17, 1, 2); rect(g, 2, 11, 17, 1, 2)
        tri(g, [(7, 7), (14, 7), (10.5, 2.5)]); tri(g, [(7, 13), (14, 13), (10.5, 17.5)])
    return g

def outline(g):
    o = blank()
    for y in range(H):
        for x in range(W):
            if g[y][x] == 2: o[y][x] = 1; continue
            if g[y][x]: continue
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < H and 0 <= xx < W and g[yy][xx] == 1:
                        o[y][x] = 1
    return o

# name, shape number(s), grid, hotspot
SHAPES = [
    ("context-menu",  [2],  arrow_with(badge_menu()), (1, 1)),
    ("help",          [3],  arrow_with(badge_q()), (1, 1)),
    ("pointer",       [4],  hand_pointer(), (6, 2)),
    ("progress",      [5],  arrow_with(badge_hourglass()), (1, 1)),
    ("wait",          [6],  hourglass(), (10, 11)),
    ("cell",          [7],  cross_thick(), (9, 9)),
    ("crosshair",     [8],  cross_thin(), (10, 10)),
    ("vertical-text", [10], ibeam_h(), (9, 8)),
    ("alias",         [11], arrow_with(badge_link()), (1, 1)),
    ("copy",          [12], arrow_with(badge_plus()), (1, 1)),
    ("no-drop",       [14], arrow_with(badge_noentry()), (1, 1)),
    ("not-allowed",   [15], not_allowed(), (10, 10)),
    ("grab",          [16], hand_open(), (10, 8)),
    ("grabbing",      [17], hand_closed(), (10, 7)),
    ("col-resize",    [30], bars(True), (10, 10)),
    ("row-resize",    [31], bars(False), (10, 10)),
    ("zoom-in",       [33], magnifier('+'), (8, 8)),
    ("zoom-out",      [34], magnifier('-'), (8, 8)),
]

def emit():
    out = []
    out.append("// wm/comp_cursors.cst — cursor shapes drawn from bitmasks.")
    out.append("//")
    out.append("// GENERATED by scripts/gen-cursors.py. DO NOT EDIT: change the drawing there")
    out.append("// and run it again. Each entry: the shape number (wmp.CURSOR_*), its hotspot,")
    out.append("// how many rows, then per row the outline (black) and fill (white) masks, bit")
    out.append("// c = column c. The arrow, the I-beam and the resize and move arrows the")
    out.append("// compositor draws itself (comp_render.cst); everything else is here.")
    out.append("")
    out.append("let is i64 as N_ENTRIES with imut = %d;" % sum(len(n) for _, n, _, _ in SHAPES))
    words = []
    index = []
    for name, nums, g, (hx, hy) in SHAPES:
        o = outline(g)
        rows = H
        while rows > 0 and not any(g[rows - 1]) and not any(o[rows - 1]): rows -= 1
        for n in nums:
            index.append((n, len(words)))
        words += [hx, hy, rows]
        for y in range(rows):
            om = sum(1 << x for x in range(W) if o[y][x])
            fm = sum(1 << x for x in range(W) if g[y][x] == 1)
            words += [om, fm]
    out.append("// (shape, offset into DATA) pairs.")
    out.append("let is [%d]i64 as INDEX with mut;" % (2 * len(index)))
    out.append("let is [%d]i64 as DATA with mut;" % len(words))
    out.append("")
    out.append("fn init() as void {")
    for k, (n, off) in enumerate(index):
        out.append("    INDEX[%d] = %d; INDEX[%d] = %d;" % (2 * k, n, 2 * k + 1, off))
    for k in range(0, len(words), 4):
        part = "; ".join("DATA[%d] = %d" % (k + j, words[k + j]) for j in range(min(4, len(words) - k)))
        out.append("    " + part + ";")
    out.append("    return;")
    out.append("}")
    out.append("")
    out.append("// Where shape n's entry starts in DATA, or -1 for a shape not drawn from here.")
    out.append("fn find(n as i64) as i64 {")
    out.append("    let is i64 as k with mut = 0;")
    out.append("    while (k < N_ENTRIES) {")
    out.append("        if (INDEX[k * 2] == n) { return INDEX[k * 2 + 1]; }")
    out.append("        k = k + 1;")
    out.append("    }")
    out.append("    return 0 - 1;")
    out.append("}")
    return "\n".join(out) + "\n"

def preview():
    for name, nums, g, _ in SHAPES:
        o = outline(g)
        print(name, nums)
        for y in range(H):
            row = ''.join('o' if g[y][x] == 1 else ('X' if o[y][x] else '.') for x in range(W))
            if row.strip('.'): print('  ' + row)

if __name__ == '__main__':
    import sys
    if '--preview' in sys.argv:
        preview()
    else:
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        path = os.path.join(root, 'userspace', 'wm', 'comp_cursors.cst')
        open(path, 'w').write(emit())
        print(path)
