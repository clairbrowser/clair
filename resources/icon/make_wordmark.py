#!/usr/bin/env python3
"""Write the Clair wordmark: the colour logo followed by "Clair" in Albert Sans.

Writes wordmark.svg (dark text) and wordmark-white.svg (white text) on the
171 x 32 canvas of Chromium's wordmark. The logo is the cabbit on its tile, in the
"small" drawing that make_icon.py draws for this size. The text is converted to
outlines, so the SVGs contain no <text> and render the same everywhere.

Needs fontTools (pip install fonttools). The Albert Sans font (SIL Open Font
License 1.1) is downloaded from a pinned google/fonts commit into a cache
directory and is not committed.

Usage: make_wordmark.py [--font-cache DIR]
"""

import os
import sys
import urllib.request

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

sys.dont_write_bytecode = True    # importing make_icon would otherwise leave __pycache__ here
import make_icon  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))

FONT_COMMIT = "fffdadf0f0c9cc1ec8b407063424a8bfbee05611"
FONT_URL = ("https://raw.githubusercontent.com/google/fonts/%s/ofl/albertsans/AlbertSans%%5Bwght%%5D.ttf"
            % FONT_COMMIT)
WEIGHT = 500

WIDTH, HEIGHT = 171, 32
MARK_HEIGHT = 28        # the tile's side, in canvas pixels
MARK_LEFT = 2           # the tile's left edge
TEXT_LEFT = 38          # where "Clair" starts
CAP_HEIGHT = 17         # height of the capital C, in canvas pixels
TEXT = "Clair"
TEXT_COLOURS = {"wordmark.svg": "#4A4741", "wordmark-white.svg": "#FFFFFF"}


def font_path(cache):
    path = os.path.join(cache, "AlbertSans-%s.ttf" % FONT_COMMIT[:12])
    if not os.path.exists(path):
        os.makedirs(cache, exist_ok=True)
        urllib.request.urlretrieve(FONT_URL, path)
    return path


def text_outline(path):
    """SVG path data for TEXT, with the baseline placed so the capitals are centred vertically."""
    font = instancer.instantiateVariableFont(TTFont(path), {"wght": WEIGHT})
    scale = CAP_HEIGHT / font["OS/2"].sCapHeight
    baseline = HEIGHT / 2 + CAP_HEIGHT / 2
    glyphs = font.getGlyphSet()
    cmap = font.getBestCmap()
    pen = SVGPathPen(glyphs, lambda v: make_icon.num(v, 2))
    x = TEXT_LEFT
    for char in TEXT:
        name = cmap[ord(char)]
        # Font units are y-up; the canvas is y-down.
        glyphs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, x, baseline)))
        x += glyphs[name].width * scale
    return pen.getCommands(), x


def main(argv):
    cache = argv[argv.index("--font-cache") + 1] if "--font-cache" in argv else os.path.join(HERE, ".font-cache")
    text_d, text_right = text_outline(font_path(cache))
    if text_right > WIDTH:
        sys.exit("make_wordmark: the text runs past the %d px canvas" % WIDTH)

    mark = make_icon.drawing("small", crop=MARK_HEIGHT,
                             placing='x="%d" y="%s" ' % (MARK_LEFT, make_icon.num((HEIGHT - MARK_HEIGHT) / 2, 2)))
    for name, colour in TEXT_COLOURS.items():
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">\n%s'
               '  <path fill="%s" d="%s"/>\n</svg>\n'
               % (WIDTH, HEIGHT, WIDTH, HEIGHT, mark, colour, text_d))
        make_icon.write(os.path.join(HERE, name), svg)


if __name__ == "__main__":
    main(sys.argv[1:])
