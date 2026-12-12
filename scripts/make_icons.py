#!/usr/bin/env python3
"""Generate the 56x56 RGBA CSIF application icons from their SVG drawings.

Each application's catalogue row (assets/apps.tsv) names its family — terminal,
file, folder, image, network… — and assets/icons/<family>.svg is the drawing:
a rounded tile in the family's colours with its pictogram in white.
scripts/svgicon.py rasterises it, antialiased, with Python's standard library
alone (mkroot runs on every build and needs nothing installed). Each family is
drawn once and its pixels shared by every application in it.

The badge column is still read and checked: it is the short name a terminal
shows where there is no picture. The icons used to carry it, in pixel letters
under a pixel pictogram; the launcher writes the name under each tile now.
Every family is also shipped alone, by its own name, under /icons/kind (build_kinds):
what a program shows for a kind of thing — a folder, a picture — rather than an
application. mkroot imports both; the CLI writes the same assets to a chosen directory.
"""
import hashlib
import pathlib
import sys

import png2csif
import svgicon

SIZE = 56
ROOT = pathlib.Path(__file__).resolve().parent.parent
ICONS = ROOT / 'assets' / 'icons'
# Pixels already drawn, by the drawing's and the rasteriser's hash: a build
# that changed neither reads them back instead of drawing 25 families again.
CACHE = ROOT / 'build' / 'icon-cache'
BADGE_CHARS = set('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-')

_drawn = {}


def family_pixels(symbol):
    """The family's drawing as SIZE x SIZE RGBA, rendered once."""
    if symbol not in _drawn:
        path = ICONS / (symbol + '.svg')
        if not path.is_file():
            raise ValueError(f'no icon drawing for family {symbol!r} ({path})')
        text = path.read_text(encoding='utf-8')
        key = hashlib.sha256((text + str(SIZE) + str(svgicon.SS)).encode()
                             + pathlib.Path(svgicon.__file__).read_bytes()).hexdigest()
        cached = CACHE / (key + '.rgba')
        if cached.is_file() and cached.stat().st_size == SIZE * SIZE * 4:
            _drawn[symbol] = bytearray(cached.read_bytes())
        else:
            _drawn[symbol] = bytearray(svgicon.render(text, SIZE))
            try:
                CACHE.mkdir(parents=True, exist_ok=True)
                cached.write_bytes(bytes(_drawn[symbol]))
            except OSError:
                pass
    return _drawn[symbol]


def build_icons(catalog):
    seen = set()
    with open(catalog, encoding='utf-8') as source:
        for number, line in enumerate(source, 1):
            if line.startswith('#') or not line.strip():
                continue
            fields = line.rstrip('\n').split('\t')
            if len(fields) != 4:
                raise ValueError(f'{catalog}:{number}: expected name, symbol, badge and description')
            name, symbol, badge, description = fields
            if not name or name.strip() != name or '/' in name or name in seen:
                raise ValueError(f'{catalog}:{number}: invalid or repeated application name')
            if not 1 <= len(badge) <= 4 or any(ch not in BADGE_CHARS for ch in badge) or not description:
                raise ValueError(f'{catalog}:{number}: invalid badge or missing description')
            seen.add(name)
            png2csif.PIXELS = family_pixels(symbol)
            yield name, png2csif.build_csif(SIZE, SIZE, 4, 1)


def build_kinds():
    """Every family's drawing on its own, by family name: the icons a program
    shows for a kind of thing rather than for an application — the file manager
    a folder, a picture or a text by them (/icons/kind/<family>.csif)."""
    for path in sorted(ICONS.glob('*.svg')):
        png2csif.PIXELS = family_pixels(path.stem)
        yield path.stem, png2csif.build_csif(SIZE, SIZE, 4, 1)


def main():
    if len(sys.argv) != 2:
        sys.exit('usage: make_icons.py OUT_DIRECTORY')
    out = pathlib.Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    catalog = pathlib.Path(__file__).resolve().parent.parent / 'assets' / 'apps.tsv'
    count = 0
    for name, data in build_icons(catalog):
        (out / (name + '.csif')).write_bytes(data)
        count += 1
    print(f'icons: {count} RGBA/QOI images, drawn from assets/icons, written to {out}')


if __name__ == '__main__':
    main()
