#!/usr/bin/env python3
"""Generate every vector form of the Clair mark from one geometry.

The mark is a twilight disc holding a white letter C, open to the right, with a
small yellow sun in the C's counter. In the app icon the C and the sun are Liquid
Glass, over the flat disc.

Writes, relative to resources/icon/:
  AppIcon.icon/Assets/disc.svg, c.svg, orb.svg   Icon Composer layers (design D1, D2)
  logo.svg                                       in-app colour logo (design D3)
  logo-mono.svg, logo-mono-white.svg             one-colour logo and WebUI's dark-mode logo (design D3)
  webui-product-icon.svg                         WebUI's inline chrome-product icon (design D4)
  vector_icons/<chromium path>.icon              Chromium vector icons (design D4)

Every shape is a circle, or a ring with round ends, drawn with exact arcs.
Standard library only.

Usage: make_layers.py [--preview OUT_DIR]
  --preview also writes each .icon back out as an SVG, for checking by eye.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# Geometry in units of the disc's radius, centred on (0, 0), y down; keep in step
# with geometry.svg. The C and the sun share a centre C_DX right of the disc's, an
# optical nudge for the C's opening. The C is a ring from C_OUTER - C_STROKE to C_OUTER
# with round ends, open C_OPENING degrees either side of the right-hand horizontal.
C_DX = 0.025
C_OUTER, C_STROKE, C_OPENING = 0.7425, 0.275, 46
SUN = 0.255

DISC_STOPS = ((0, "#5567CF"), (0.3, "#6F7BDE"), (0.5, "#908DDF"), (0.72, "#CBA6C4"), (1, "#E8B69C"))
SUN_TOP, SUN_BOTTOM = "#FFE059", "#FAA814"
MONO = "#222222"
MONO_WHITE = "#FFFFFF"
DISC_ARGB = (0xFF, 0x80, 0x84, 0xDE)
C_ARGB = (0xFF, 0xFF, 0xFF, 0xFF)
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


def c_extent():
    """The C's horizontal extent (left, right), in disc radii: its back, and its round ends."""
    a = math.radians(C_OPENING)
    mid = C_OUTER - C_STROKE / 2
    return C_DX - C_OUTER, C_DX + mid * math.cos(a) + C_STROKE / 2


def fitted_c(canvas, fill=1.0):
    """Mapping that centres the C on a square canvas, its height = fill * canvas, for the
    one-colour mark, which has no disc."""
    scale = canvas * fill / 2 / C_OUTER
    left, right = c_extent()
    return scale, canvas / 2 - scale * (left + right) / 2, canvas / 2


# A path is a list of commands: ("M", x, y), ("L", x, y),
# ("A", r, large, sweep, x, y) for circular arcs, and ("Z",).

def circle_path(m, radius, dx=0.0):
    """A whole circle, as two half arcs."""
    scale, cx, cy = m
    x, r = cx + scale * dx, radius * scale
    return [("M", x, cy - r), ("A", r, 0, 1, x, cy + r), ("A", r, 0, 1, x, cy - r), ("Z",)]


def c_path(m):
    """The C: a ring with round ends, open to the right."""
    scale, cx, cy = m
    x = cx + scale * C_DX
    ro, ri, rc = C_OUTER * scale, (C_OUTER - C_STROKE) * scale, C_STROKE * scale / 2
    a = math.radians(C_OPENING)

    def at(radius, angle):
        return x + radius * math.cos(angle), cy - radius * math.sin(angle)

    # From the upper end, the long way round the outside, round the lower end's cap,
    # back the long way round the inside, and round the upper end's cap.
    return [("M",) + at(ro, a), ("A", ro, 1, 0) + at(ro, -a), ("A", rc, 0, 0) + at(ri, -a),
            ("A", ri, 1, 1) + at(ri, a), ("A", rc, 0, 0) + at(ro, a), ("Z",)]


def mark(m):
    """The mark's three shapes, each a list of paths: the disc, the C and the sun."""
    return [circle_path(m, 1.0)], [c_path(m)], [circle_path(m, SUN, C_DX)]


def silhouette(m):
    """The one-colour mark: the C and the sun, without the disc, which in one colour
    would swallow the sun."""
    _, c, sun = mark(m)
    return c + sun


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
                                      gradient("sun", (m[0], m[1], m[2]), SUN, ((0, SUN_TOP), (1, SUN_BOTTOM))))


def colour_mark(m):
    """SVG defs and body for the full-colour mark under mapping m: the disc, a white C, the sun."""
    disc, c, sun = mark(m)
    return colour_defs(m), "\n".join((shape_svg(disc, "url(#disc)"), shape_svg(c, "#FFFFFF"),
                                       shape_svg(sun, "url(#sun)")))


def icon_file(sizes, coloured):
    """A Chromium .icon file with one representation per canvas size."""
    reps = []
    for size in sizes:
        if coloured:
            disc, c, sun = mark(fitted(size, 0.92))
            shapes = [(disc, DISC_ARGB, True), (c, C_ARGB, True), (sun, SUN_ARGB, True)]
        else:
            shapes = [(silhouette(fitted_c(size, 0.92)), None, False)]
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

    # The disc's colours are drawn into its SVG; the C's and the sun's come from
    # icon.json, so they can differ by appearance.
    assets = os.path.join(HERE, "AppIcon.icon", "Assets")
    disc, c, sun = mark(ICON_MAPPING)
    write(os.path.join(assets, "disc.svg"),
          svg(1024, shape_svg(disc, "url(#disc)"),
              "  <defs>%s</defs>\n" % gradient("disc", ICON_MAPPING, 1.0, DISC_STOPS)))
    write(os.path.join(assets, "c.svg"), svg(1024, shape_svg(c, "#FFFFFF")))
    write(os.path.join(assets, "orb.svg"), svg(1024, shape_svg(sun, "#000000")))

    logo = fitted(256, 0.94)
    defs, body = colour_mark(logo)
    write(os.path.join(HERE, "logo.svg"), svg(256, body, defs))
    mono = fitted_c(256, 0.94)
    write(os.path.join(HERE, "logo-mono.svg"), svg(256, shape_svg(silhouette(mono), MONO)))
    write(os.path.join(HERE, "logo-mono-white.svg"), svg(256, shape_svg(silhouette(mono), MONO_WHITE)))
    # WebUI's inline chrome-product icons, drawn at 20 and 24 px like the 24 px .icon files.
    write(os.path.join(HERE, "webui-product-icon.svg"),
          svg(24, shape_svg(silhouette(fitted_c(24, 0.92)), MONO)))

    for rel, (sizes, coloured) in sorted(VECTOR_ICONS.items()):
        text = icon_file(sizes, coloured)
        write(os.path.join(HERE, "vector_icons", rel), text)
        if preview:
            name = rel.replace("/", "__").replace(".icon", ".svg")
            write(os.path.join(preview, name), icon_preview(text))


if __name__ == "__main__":
    main(sys.argv[1:])
