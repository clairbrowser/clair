#!/usr/bin/env python3
"""Generate every vector form of the Clair mark from one geometry.

The mark is the twilight sun: a twilight disc cut into the letter C, with a
whole sun, half the disc's size, in the C's counter, and below the sun the sea,
two lines across the disc. Small forms of the mark draw one line, or none.

Writes, relative to resources/icon/:
  AppIcon.icon/Assets/disc.svg, sun.svg     Icon Composer layers (design D1, D2)
  logo.svg, logo-one-line.svg,              in-app product logos at 48 px and up,
    logo-no-lines.svg                         22 to 32 px, and 16 px (design D5)
  logo-mono.svg, logo-mono-white.svg        one-colour logo and WebUI's dark-mode logo (design D5)
  webui-product-icon.svg                    WebUI's inline chrome-product icon (design D6)
  vector_icons/<chromium path>.icon         Chromium vector icons (design D6)

Every shape is a circle cut into horizontal slabs, drawn with exact arcs.
Standard library only.

Usage: make_layers.py [--preview OUT_DIR]
  --preview also writes each .icon back out as an SVG, for checking by eye.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# Geometry in units of the disc's radius, centred on (0, 0), y down; keep in step
# with geometry.svg. The sun is a whole circle in the disc's centre.
SUN = 0.5
# The sea, by number of lines: (horizon, bands). The horizon is the top of the first
# line, below the centre; each band is (the line above it, its height), and the
# last band ends at the disc's bottom edge.
#   2: the mark at 48 px and up, and the app icon at every size. Both lines are
#      LINE thick, and the first is LINE below the sun, so it never touches it.
#   1: 20 to 32 px, one wider line, SMALL_LINE below the sun.
#   0: 16 px and below, no line: the disc is whole below the C's opening.
LINE, SMALL_LINE = 0.065, 0.11
SEAS = {
    2: (SUN + LINE, ((LINE, 0.165), (LINE, 0.14))),
    1: (SUN + SMALL_LINE, ((SMALL_LINE, 1 - SUN - 2 * SMALL_LINE),)),
    0: (1.0, ()),
}
# In one colour the sun is set apart from the sky by a ring-shaped gap out to this radius.
HALO, SMALL_HALO = 0.58, 0.63
# The C's opening: the sky is cut away right of SLOT_X, from SLOT_TOP above the
# centre to as far below it, so the C is mirrored about the sun's centre. SLOT_X lies
# inside the sun at every height of the opening, so no sky shows between the sun and
# the opening.
SLOT_X, SLOT_TOP = 0.0, -0.29


def lines_for(size):
    """How many lines the sea has when the mark is drawn size px wide (at 1x)."""
    return 2 if size >= 48 else 1 if size >= 20 else 0

DISC_STOPS = ((0, "#5567CF"), (0.3, "#6F7BDE"), (0.5, "#908DDF"), (0.72, "#CBA6C4"), (1, "#E8B69C"))
SUN_TOP, SUN_BOTTOM = "#FFE059", "#FAA814"
MONO = "#222222"
MONO_WHITE = "#FFFFFF"
DISC_ARGB = (0xFF, 0x80, 0x84, 0xDE)
SUN_ARGB = (0xFF, 0xF8, 0xB4, 0x2C)

# Icon Composer's 1024 px canvas is the tile: the disc is 78% of it, centred.
ICON_MAPPING = (400, 512, 512)

# Chromium vector icons (Chromium 156.0.8078.47): path -> (canvas sizes, coloured)
VECTOR_ICONS = {
    "chrome/app/vector_icons/browser_logo_old.icon": ((16,), False),
    "chrome/app/vector_icons/chrome_product.icon": ((16,), False),
    "components/omnibox/browser/vector_icons/chrome_product.icon": ((24,), False),
    "components/omnibox/browser/vector_icons/product_chrome_refresh_old.icon": ((15,), False),
    "components/omnibox/browser/vector_icons/product_old.icon": ((32, 16), False),
    "components/vector_icons/chromium/product.icon": ((24,), False),
    "components/vector_icons/chromium/product_refresh.icon": ((24,), True),
    "ui/message_center/vector_icons/chrome_product.icon": ((24,), False),
    "ui/message_center/vector_icons/product_old.icon": ((96,), False),
}


def fitted(canvas, fill=1.0):
    """Mapping (scale, x, y) that centres the disc on a square canvas, diameter = fill * canvas."""
    return canvas * fill / 2, canvas / 2, canvas / 2


def slabs(lines):
    """The solid horizontal slabs, as (top, bottom) in disc radii: the sky, then each band."""
    horizon, bands = SEAS[lines]
    out, y = [(-1.0, horizon)], horizon
    for gap, height in bands:
        out.append((y + gap, y + gap + height))
        y += gap + height
    return out


# A path is a list of commands: ("M", x, y), ("L", x, y),
# ("A", r, large, sweep, x, y) for circular arcs, and ("Z",).

def slab_path(m, radius, top, bottom):
    """The part of a circle of the given radius between two horizontal lines."""
    scale, cx, cy = m
    top, bottom = max(top, -radius), min(bottom, radius)

    def edge(y, side):
        return cx + side * scale * math.sqrt(max(radius * radius - y * y, 0.0)), cy + scale * y

    r = radius * scale
    tl, tr, br, bl = edge(top, -1), edge(top, 1), edge(bottom, 1), edge(bottom, -1)
    # Down the right side and up the left side both turn clockwise, sweep 1 in y-down space.
    path = [("M",) + tl]
    if tr != tl:
        path.append(("L",) + tr)
    path.append(("A", r, 0, 1) + br)
    if bl != br:
        path.append(("L",) + bl)
    path += [("A", r, 0, 1) + tl, ("Z",)]
    return path


def c_sky_path(m, radius, horizon):
    """The sky (the circle above the horizon) with the C's opening cut out of its right side."""
    scale, cx, cy = m

    def edge(y, side):
        return cx + side * scale * math.sqrt(radius * radius - y * y), cy + scale * y

    r = radius * scale
    # Clockwise from the top of the circle: round to the opening, in to SLOT_X, down
    # to its mirrored bottom, out to the edge, round to the horizon (or, with no
    # horizon inside the circle, to the bottom), and back up the left side.
    path = [("M", cx, cy - r), ("A", r, 0, 1) + edge(SLOT_TOP, 1),
            ("L", cx + scale * SLOT_X, cy + scale * SLOT_TOP), ("L", cx + scale * SLOT_X, cy - scale * SLOT_TOP),
            ("L",) + edge(-SLOT_TOP, 1)]
    if horizon < radius:
        path += [("A", r, 0, 1) + edge(horizon, 1), ("L",) + edge(horizon, -1)]
    else:
        path.append(("A", r, 0, 1, cx, cy + r))
    return path + [("A", r, 0, 1, cx, cy - r), ("Z",)]


def c_disc(m, radius, lines):
    """A circle cut into the C-shaped sky and the bands below it."""
    paths = [slab_path(m, radius, top, bottom) for top, bottom in slabs(lines) if top < radius]
    paths[0] = c_sky_path(m, radius, SEAS[lines][0])
    return paths


def mark(m, lines=2):
    """The mark's two shapes, each a list of paths: the C-shaped disc and the sun."""
    return c_disc(m, 1.0, lines), [slab_path(m, SUN, -SUN, SUN)]


def silhouette(m, lines=2):
    """The one-colour mark: filled even-odd, the halo's slabs cut a gap round the sun.

    The halo is cut like the disc, so the C's opening stays empty where they overlap."""
    disc, sun = mark(m, lines)
    return disc + c_disc(m, HALO if lines == 2 else SMALL_HALO, lines) + sun


def num(value, places):
    text = ("%." + str(places) + "f") % value
    text = text.rstrip("0").rstrip(".") if "." in text else text
    return "0" if text in ("-0", "") else text


def svg_d(path):
    out = []
    for c in path:
        if c[0] in "ML":
            out.append("%s%s %s" % (c[0], num(c[1], 2), num(c[2], 2)))
        elif c[0] == "A":
            out.append("A%s %s 0 %d %d %s %s" % (num(c[1], 2), num(c[1], 2), c[2], c[3], num(c[4], 2), num(c[5], 2)))
        else:
            out.append("Z")
    return "".join(out)


def shape_svg(paths, fill, evenodd=False):
    rule = ' fill-rule="evenodd"' if evenodd else ""
    return '  <path fill="%s"%s d="%s"/>' % (fill, rule, "".join(svg_d(p) for p in paths))


def svg(size, body, defs=""):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">\n%s%s\n</svg>\n'
            % (size, size, size, size, defs, body))


def gradient(name, m, radius, stops):
    """A vertical gradient spanning a circle of the given radius under mapping m."""
    scale, _, cy = m
    stop_tags = "".join('<stop offset="%s" stop-color="%s"/>' % (num(o, 2), c) for o, c in stops)
    return ('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="0" y1="%s" x2="0" y2="%s">%s</linearGradient>'
            % (name, num(cy - scale * radius, 2), num(cy + scale * radius, 2), stop_tags))


def colour_defs(m):
    return "  <defs>%s%s</defs>\n" % (gradient("disc", m, 1.0, DISC_STOPS),
                                      gradient("sun", m, SUN, ((0, SUN_TOP), (1, SUN_BOTTOM))))


def colour_mark(m, lines=2):
    """SVG defs and body for the full-colour mark under mapping m."""
    disc, sun = mark(m, lines)
    return colour_defs(m), shape_svg(disc, "url(#disc)") + "\n" + shape_svg(sun, "url(#sun)")


def icon_file(sizes, coloured):
    """A Chromium .icon file with one representation per canvas size."""
    reps = []
    for size in sizes:
        m = fitted(size, 0.92)
        if coloured:
            disc, sun = mark(m, lines_for(size))
            shapes = [(disc, DISC_ARGB, True), (sun, SUN_ARGB, True)]
        else:
            # The format fills even-odd unless a path says otherwise, which the halo needs.
            shapes = [(silhouette(m, lines_for(size)), None, False)]
        lines = ["CANVAS_DIMENSIONS, %d," % size]
        for i, (paths, argb, nonzero) in enumerate(shapes):
            if i:
                lines.append("NEW_PATH,")
            if argb:
                lines.append("PATH_COLOR_ARGB, %s," % ", ".join("0x%02X" % v for v in argb))
            if nonzero:
                lines.append("FILL_RULE_NONZERO,")
            for path in paths:
                for c in path:
                    if c[0] == "M":
                        lines.append("MOVE_TO, %s, %s," % (num(c[1], 3), num(c[2], 3)))
                    elif c[0] == "L":
                        lines.append("LINE_TO, %s, %s," % (num(c[1], 3), num(c[2], 3)))
                    elif c[0] == "A":
                        lines.append("ARC_TO, %s, %s, 0, %d, %d, %s, %s," % (
                            num(c[1], 3), num(c[1], 3), c[2], c[3], num(c[4], 3), num(c[5], 3)))
                    else:
                        lines.append("CLOSE,")
        reps.append("\n".join(lines))
    header = ("// Clair product mark. Generated by resources/icon/make_layers.py; do not edit.\n"
              "// Replaces Chromium's file of the same path.\n\n")
    return header + "\n\n".join(reps) + "\n"


def icon_preview(text):
    """Turn a generated .icon file back into an SVG of its first representation."""
    size, paths, fills, rules = None, [""], [MONO], ["evenodd"]
    for line in text.splitlines():
        parts = [p.strip() for p in line.rstrip(",").split(",")]
        cmd, args = parts[0], parts[1:]
        if cmd == "CANVAS_DIMENSIONS":
            if size is not None:
                break
            size = int(args[0])
        elif cmd == "PATH_COLOR_ARGB":
            fills[-1] = "#%02X%02X%02X" % tuple(int(a, 16) for a in args[1:])
        elif cmd == "NEW_PATH":
            paths.append("")
            fills.append(MONO)
            rules.append("evenodd")
        elif cmd == "FILL_RULE_NONZERO":
            rules[-1] = "nonzero"
        elif cmd == "MOVE_TO":
            paths[-1] += "M%s %s" % tuple(args)
        elif cmd == "LINE_TO":
            paths[-1] += "L%s %s" % tuple(args)
        elif cmd == "ARC_TO":
            paths[-1] += "A%s %s %s %s %s %s %s" % tuple(args)
        elif cmd == "CLOSE":
            paths[-1] += "Z"
    body = "".join('<path fill="%s" fill-rule="%s" d="%s"/>' % (f, r, p) for f, r, p in zip(fills, rules, paths))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">%s</svg>\n'
            % (size, size, size, size, body))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    print("wrote", os.path.relpath(path, HERE))


def main(argv):
    preview = argv[argv.index("--preview") + 1] if "--preview" in argv else None

    # The layers carry the disc's colours in the SVG; the sun's come from icon.json,
    # so they can differ by appearance.
    assets = os.path.join(HERE, "AppIcon.icon", "Assets")
    disc, sun = mark(ICON_MAPPING)
    write(os.path.join(assets, "disc.svg"),
          svg(1024, shape_svg(disc, "url(#disc)"),
              "  <defs>%s</defs>\n" % gradient("disc", ICON_MAPPING, 1.0, DISC_STOPS)))
    write(os.path.join(assets, "sun.svg"), svg(1024, shape_svg(sun, "#000000")))

    logo = fitted(256, 0.94)
    for name, lines in (("logo.svg", 2), ("logo-one-line.svg", 1), ("logo-no-lines.svg", 0)):
        defs, body = colour_mark(logo, lines)
        write(os.path.join(HERE, name), svg(256, body, defs))
    # The one-colour logos are shown at 22 to 32 px: the 22 px mono PNG, and WebUI's
    # dark-mode logo beside the 24 px inline icon below.
    write(os.path.join(HERE, "logo-mono.svg"), svg(256, shape_svg(silhouette(logo, 1), MONO, True)))
    write(os.path.join(HERE, "logo-mono-white.svg"), svg(256, shape_svg(silhouette(logo, 1), MONO_WHITE, True)))
    # WebUI's inline chrome-product icons, drawn at 20 and 24 px like the 24 px .icon files.
    write(os.path.join(HERE, "webui-product-icon.svg"),
          svg(24, shape_svg(silhouette(fitted(24, 0.92), lines_for(20)), MONO, True)))

    for rel, (sizes, coloured) in sorted(VECTOR_ICONS.items()):
        text = icon_file(sizes, coloured)
        write(os.path.join(HERE, "vector_icons", rel), text)
        if preview:
            name = rel.replace("/", "__").replace(".icon", ".svg")
            write(os.path.join(preview, name), icon_preview(text))


if __name__ == "__main__":
    main(sys.argv[1:])
