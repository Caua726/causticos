#!/usr/bin/env python3
"""svgicon.py — the SVG the icons are drawn in, made into smooth RGBA pixels.

The application icons are vector drawings (assets/icons/*.svg). mkroot runs on
every build with Python's standard library alone, so this reads the part of
SVG those drawings use and rasterises it itself:

  <svg viewBox="0 0 W H">   the drawing's coordinates
  <linearGradient id x1 y1 x2 y2> with <stop offset stop-color stop-opacity>
                            (objectBoundingBox units, as SVG's default)
  <rect x y width height rx>, <circle cx cy r>, <line x1 y1 x2 y2>,
  <polyline points>, <polygon points>, <path d>  (M L H V Q C Z, absolute
                            and relative)
  fill (#rgb, #rrggbb, none, url(#id)), fill-opacity, stroke, stroke-width,
  stroke-opacity, opacity — on a shape or inherited from a <g>

Strokes have round caps and joins. Everything is turned into polygons —
a stroke into a quadrilateral per segment and a disc per joint, a curve into
straight pieces — filled by scanline with the nonzero rule at SS times the
size asked for, and averaged down SS x SS: edges are antialiased, and the
pixels come out the same on every machine.
"""
import math
import re
import xml.etree.ElementTree as ET   # only the repository's own drawings are read

SS = 4          # samples per pixel, each way
CURVE_STEPS = 16
DISC_STEPS = 24


def _color(s):
    s = s.strip()
    if s.startswith('#'):
        h = s[1:]
        if len(h) == 3:
            h = ''.join(c * 2 for c in h)
        return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)
    named = {'white': (1.0, 1.0, 1.0), 'black': (0.0, 0.0, 0.0)}
    if s in named:
        return named[s]
    raise ValueError('colour %r' % s)


def _nums(s):
    return [float(v) for v in re.findall(r'-?\d*\.?\d+(?:[eE][-+]?\d+)?', s)]


def _disc(cx, cy, r, steps=DISC_STEPS, ccw=True):
    pts = []
    for i in range(steps):
        a = 2 * math.pi * i / steps
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts if ccw else pts[::-1]


def _area(poly):
    a = 0.0
    for i in range(len(poly)):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % len(poly)]
        a += x0 * y1 - x1 * y0
    return a / 2.0


def _oriented(poly):
    """Every piece of a stroke the same way round, so nonzero is their union."""
    return poly if _area(poly) >= 0 else poly[::-1]


def _stroke(points, width, closed=False):
    """A polyline stroked with round caps and joins, as polygons."""
    hw = width / 2.0
    polys = []
    pts = list(points)
    if closed and len(pts) > 1:
        pts = pts + [pts[0]]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        dx, dy = x1 - x0, y1 - y0
        ln = math.hypot(dx, dy)
        if ln == 0:
            continue
        nx, ny = -dy / ln * hw, dx / ln * hw
        polys.append(_oriented([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)]))
    for (x, y) in pts:
        polys.append(_disc(x, y, hw, max(12, int(hw * 6))))
    return polys


def _path(d):
    """Subpaths of path data, curves made straight."""
    toks = re.findall(r'[MmLlHhVvQqCcZz]|-?\d*\.?\d+(?:[eE][-+]?\d+)?', d)
    subs, cur = [], []
    x = y = sx = sy = 0.0
    i, cmd = 0, None
    while i < len(toks):
        t = toks[i]
        if re.match(r'[A-Za-z]', t):
            cmd = t
            i += 1
            if cmd in 'Zz':
                if cur:
                    subs.append((cur, True))
                cur = []
                x, y = sx, sy
                continue
        rel = cmd.islower()
        c = cmd.upper()
        def num():
            nonlocal i
            v = float(toks[i])
            i += 1
            return v
        if c == 'M':
            nx, ny = num(), num()
            if rel:
                nx, ny = x + nx, y + ny
            if cur:
                subs.append((cur, False))
            cur = [(nx, ny)]
            x, y, sx, sy = nx, ny, nx, ny
            cmd = 'l' if rel else 'L'
        elif c == 'L':
            nx, ny = num(), num()
            if rel:
                nx, ny = x + nx, y + ny
            cur.append((nx, ny))
            x, y = nx, ny
        elif c == 'H':
            nx = num()
            x = x + nx if rel else nx
            cur.append((x, y))
        elif c == 'V':
            ny = num()
            y = y + ny if rel else ny
            cur.append((x, y))
        elif c == 'Q':
            cx, cy, nx, ny = num(), num(), num(), num()
            if rel:
                cx, cy, nx, ny = x + cx, y + cy, x + nx, y + ny
            for k in range(1, CURVE_STEPS + 1):
                t2 = k / CURVE_STEPS
                a, b, cc = (1 - t2) ** 2, 2 * (1 - t2) * t2, t2 * t2
                cur.append((a * x + b * cx + cc * nx, a * y + b * cy + cc * ny))
            x, y = nx, ny
        elif c == 'C':
            c1x, c1y, c2x, c2y, nx, ny = num(), num(), num(), num(), num(), num()
            if rel:
                c1x, c1y, c2x, c2y, nx, ny = x + c1x, y + c1y, x + c2x, y + c2y, x + nx, y + ny
            for k in range(1, CURVE_STEPS + 1):
                t2 = k / CURVE_STEPS
                a, b = (1 - t2) ** 3, 3 * (1 - t2) ** 2 * t2
                cc, dd = 3 * (1 - t2) * t2 * t2, t2 ** 3
                cur.append((a * x + b * c1x + cc * c2x + dd * nx, a * y + b * c1y + cc * c2y + dd * ny))
            x, y = nx, ny
        else:
            raise ValueError('path command %r' % cmd)
    if cur:
        subs.append((cur, False))
    return subs


def _round_rect(x, y, w, h, r):
    r = max(0.0, min(r, w / 2, h / 2))
    if r == 0:
        return [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
    pts = []
    for (cx, cy, a0) in ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)):
        for k in range(9):
            a = math.radians(a0 + k * 90 / 8)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def _fill_mask(polys, W, H, scale):
    """Nonzero coverage of polys at W x H samples (coordinates times scale)."""
    edges = []
    for poly in polys:
        n = len(poly)
        for i in range(n):
            x0, y0 = poly[i]
            x1, y1 = poly[(i + 1) % n]
            if y0 == y1:
                continue
            w = 1 if y1 > y0 else -1
            if y0 > y1:
                x0, y0, x1, y1 = x1, y1, x0, y0
            edges.append((y0 * scale, y1 * scale, x0 * scale, (x1 - x0) / (y1 - y0), w))
    mask = bytearray(W * H)
    if not edges:
        return mask
    ylo = max(0, int(min(e[0] for e in edges)))
    yhi = min(H, int(max(e[1] for e in edges)) + 1)
    for row in range(ylo, yhi):
        yc = row + 0.5
        xs = []
        for (ey0, ey1, ex0, slope, w) in edges:
            if ey0 <= yc < ey1:
                xs.append((ex0 + (yc - ey0) * slope, w))
        if not xs:
            continue
        xs.sort()
        wind = 0
        base = row * W
        for k in range(len(xs) - 1):
            wind += xs[k][1]
            if wind != 0:
                a = max(0, int(math.ceil(xs[k][0] - 0.5)))
                b = min(W, int(math.ceil(xs[k + 1][0] - 0.5)))
                if b > a:
                    mask[base + a:base + b] = b'\x01' * (b - a)
    return mask


class _Style:
    def __init__(self, parent=None):
        self.fill = parent.fill if parent else (0.0, 0.0, 0.0)
        self.fill_opacity = parent.fill_opacity if parent else 1.0
        self.stroke = parent.stroke if parent else None
        self.stroke_width = parent.stroke_width if parent else 1.0
        self.stroke_opacity = parent.stroke_opacity if parent else 1.0
        self.opacity = parent.opacity if parent else 1.0


def _apply(st, el, grads):
    a = el.attrib
    if 'fill' in a:
        v = a['fill']
        if v == 'none':
            st.fill = None
        elif v.startswith('url('):
            st.fill = grads[v[5:-1]]
        else:
            st.fill = _color(v)
    if 'stroke' in a:
        v = a['stroke']
        if v == 'none':
            st.stroke = None
        elif v.startswith('url('):
            st.stroke = grads[v[5:-1]]
        else:
            st.stroke = _color(v)
    if 'stroke-width' in a:
        st.stroke_width = float(a['stroke-width'])
    if 'fill-opacity' in a:
        st.fill_opacity = float(a['fill-opacity'])
    if 'stroke-opacity' in a:
        st.stroke_opacity = float(a['stroke-opacity'])
    if 'opacity' in a:
        st.opacity *= float(a['opacity'])


def _tag(el):
    return el.tag.split('}')[-1]


def render(svg_text, size):
    """svg_text drawn size x size: RGBA bytes, rows top first, not premultiplied."""
    root = ET.fromstring(svg_text)
    vb = _nums(root.attrib.get('viewBox', '0 0 %s %s' % (root.attrib.get('width', size), root.attrib.get('height', size))))
    vx, vy, vw, vh = vb
    W = H = size * SS
    scale = W / vw
    # The gradients first: they are referred to by id.
    grads = {}
    for el in root.iter():
        if _tag(el) == 'linearGradient':
            stops = []
            for s in el:
                if _tag(s) == 'stop':
                    off = s.attrib.get('offset', '0').strip()
                    off = float(off[:-1]) / 100 if off.endswith('%') else float(off)
                    stops.append((off, _color(s.attrib.get('stop-color', '#000')), float(s.attrib.get('stop-opacity', '1'))))
            g = tuple(float(el.attrib.get(k, d)) for k, d in (('x1', 0), ('y1', 0), ('x2', 0), ('y2', 1)))
            grads[el.attrib['id']] = ('grad', g, stops)
    acc = [0.0] * (W * H * 4)        # premultiplied RGBA at sample size

    def paint(polys, color, alpha):
        if color is None or alpha <= 0:
            return
        shifted = [[((px - vx), (py - vy)) for (px, py) in p] for p in polys]
        mask = _fill_mask(shifted, W, H, scale)
        if isinstance(color[0], str):
            _, (x1, y1, x2, y2), stops = color
            xs = [px for p in shifted for (px, _) in p]
            ys = [py for p in shifted for (_, py) in p]
            bx0, bx1, by0, by1 = min(xs) * scale, max(xs) * scale, min(ys) * scale, max(ys) * scale
            gx0, gy0 = bx0 + x1 * (bx1 - bx0), by0 + y1 * (by1 - by0)
            gx1, gy1 = bx0 + x2 * (bx1 - bx0), by0 + y2 * (by1 - by0)
            gdx, gdy = gx1 - gx0, gy1 - gy0
            gl = gdx * gdx + gdy * gdy or 1.0

            def at(px, py):
                t = ((px - gx0) * gdx + (py - gy0) * gdy) / gl
                t = min(1.0, max(0.0, t))
                for k in range(len(stops) - 1):
                    o0, c0, a0 = stops[k]
                    o1, c1, a1 = stops[k + 1]
                    if t <= o1:
                        f = 0.0 if o1 == o0 else (t - o0) / (o1 - o0)
                        return tuple(c0[j] + (c1[j] - c0[j]) * f for j in range(3)), a0 + (a1 - a0) * f
                return stops[-1][1], stops[-1][2]
        else:
            at = None
        for i in range(W * H):
            if mask[i]:
                if at is None:
                    c, a = color, alpha
                else:
                    c, ga = at(i % W + 0.5, i // W + 0.5)
                    a = alpha * ga
                o = i * 4
                k = 1.0 - a
                acc[o] = c[0] * a + acc[o] * k
                acc[o + 1] = c[1] * a + acc[o + 1] * k
                acc[o + 2] = c[2] * a + acc[o + 2] * k
                acc[o + 3] = a + acc[o + 3] * k

    def walk(el, parent):
        st = _Style(parent)
        _apply(st, el, grads)
        t = _tag(el)
        a = el.attrib
        fills, strokes = [], []
        if t == 'rect':
            x, y = float(a.get('x', 0)), float(a.get('y', 0))
            w, h = float(a['width']), float(a['height'])
            r = float(a.get('rx', a.get('ry', 0)))
            outline = _round_rect(x, y, w, h, r)
            fills = [outline]
            strokes = _stroke(outline, st.stroke_width, True) if st.stroke else []
        elif t == 'circle':
            cx, cy, r = float(a.get('cx', 0)), float(a.get('cy', 0)), float(a['r'])
            fills = [_disc(cx, cy, r, 64)]
            if st.stroke:
                hw = st.stroke_width / 2
                strokes = [_disc(cx, cy, r + hw, 64), _disc(cx, cy, max(0.0, r - hw), 64, ccw=False)]
        elif t == 'line':
            pts = [(float(a['x1']), float(a['y1'])), (float(a['x2']), float(a['y2']))]
            strokes = _stroke(pts, st.stroke_width) if st.stroke else []
        elif t in ('polyline', 'polygon'):
            v = _nums(a['points'])
            pts = list(zip(v[0::2], v[1::2]))
            if t == 'polygon':
                fills = [pts]
            strokes = _stroke(pts, st.stroke_width, t == 'polygon') if st.stroke else []
            if t == 'polyline' and st.fill is not None and 'fill' in a:
                fills = [pts]
        elif t == 'path':
            subs = _path(a['d'])
            fills = [s for s, _ in subs]
            if st.stroke:
                for s, closed in subs:
                    strokes += _stroke(s, st.stroke_width, closed)
        if fills and st.fill is not None and t != 'line':
            paint(fills, st.fill, st.fill_opacity * st.opacity)
        if strokes:
            paint(strokes, st.stroke, st.stroke_opacity * st.opacity)
        for ch in el:
            if _tag(ch) in ('g', 'rect', 'circle', 'line', 'polyline', 'polygon', 'path'):
                walk(ch, st)

    base = _Style()
    base.fill = (0.0, 0.0, 0.0)
    for ch in root:
        if _tag(ch) in ('g', 'rect', 'circle', 'line', 'polyline', 'polygon', 'path'):
            walk(ch, base)
    # SS x SS samples into a pixel, premultiplied, then the alpha taken out.
    out = bytearray(size * size * 4)
    n = SS * SS
    for py in range(size):
        for px in range(size):
            r = g = b = al = 0.0
            for sy in range(SS):
                row = ((py * SS + sy) * W + px * SS) * 4
                for sx in range(SS):
                    o = row + sx * 4
                    r += acc[o]; g += acc[o + 1]; b += acc[o + 2]; al += acc[o + 3]
            o = (py * size + px) * 4
            al /= n
            if al > 0:
                out[o] = min(255, int(r / n / al * 255 + 0.5))
                out[o + 1] = min(255, int(g / n / al * 255 + 0.5))
                out[o + 2] = min(255, int(b / n / al * 255 + 0.5))
                out[o + 3] = min(255, int(al * 255 + 0.5))
    return bytes(out)
