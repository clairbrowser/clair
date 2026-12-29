#!/usr/bin/env python3
"""Draw every vector form of the Clair mark from one description of it.

The mark is Clair the cabbit, a cat with a rabbit's ears, on a colourful tile.
The app icon is drawn five times, simpler as it gets smaller, and macOS shows
each size its own drawing:

  large   256 to 1024 px    everything
  dock    128 px            no whiskers or toes, a bolder face
  mid     64 px             the same, bolder again
  small   32 px             head only
  tiny    16 px             the outline and the eyes

Writes, relative to resources/icon/:
  drawings/<size>.svg                    the five drawings, on the app icon's 1024 px canvas,
                                           with the tile's shadow that macOS 15 shows
  logo-large.svg, logo.svg,              in-app colour logo: the large, dock, mid, small and
    logo-mid.svg, logo-small.svg,          tiny drawings, cropped to the tile
    logo-tiny.svg
  logo-mono.svg, logo-mono-white.svg     one-colour logo and WebUI's dark-mode logo: the
                                           head and ears as a silhouette, the eyes cut out
  logo-mono-large.svg                    the large drawing in one colour, without its tile:
                                           its details cut out, for the new tab page in Dark Mode
  logo-mono-tile.svg                     the same the other way round: the tile in one colour
                                           with the character cut out, for it in Light Mode
  logo-mono-sunglasses.svg               logo-mono-large.svg with sunglasses over the eyes, for the
                                           new tab page in an incognito window, which is always dark
  webui-product-icon.svg                 WebUI's inline chrome-product icon
  vector_icons/<chromium path>.icon      Chromium vector icons

This script is the only source of the mark's geometry. Standard library only.

Usage: make_icon.py [--preview OUT_DIR]
  --preview also writes each .icon back out as an SVG, for checking by eye.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# The canvas is 1024 px with the tile inset 100 px, the layout macOS 11 to 15
# expect of an app icon. macOS 26 and later mask the same tile to their rounder
# corners.
CX = 512
TILE_INSET, TILE_SIDE, TILE_RADIUS = 100, 824, 185.4
TILE = '<rect x="%d" y="%d" width="%d" height="%d" rx="%s"/>' % (
    TILE_INSET, TILE_INSET, TILE_SIDE, TILE_SIDE, TILE_RADIUS)

PLUM = "#3A2142"     # eyes and mouth
NOSE = "#F088AE"
STRIPE = "#E2AED6"
WHISKER = "#D2A4D8"
TOE = "#CFA9DE"
MONO = "#222222"
MONO_WHITE = "#FFFFFF"

# The background: a pale base under five soft blobs of colour, which shows where they
# thin out. Later blobs cover earlier ones. To recolour the tile, change these and
# nothing else.
# (id, centre x, centre y, radius, stops)
BASE = "#F6B4E4"
BLOBS = [
    ("pink", 210, 190, 560, [(0, "#FF2063", 1), (1, "#FF2063", 0)]),
    ("violet", 910, 610, 480, [(0, "#EF7AFF", 1), (1, "#EF7AFF", 0)]),
    ("orange", 800, 210, 620, [(0, "#FE9F1B", 1), (1, "#FE9F1B", 0)]),
    ("indigo", 170, 910, 520, [(0, "#6C63FF", 1), (1, "#6C63FF", 0)]),
    ("sky", 860, 900, 520, [(0, "#02A4FD", 1), (1, "#02A4FD", 0)]),
]
# A vector icon has no gradients: its tile is one flat colour, the pink of the top left.
FLAT_TILE_ARGB = (0xFF, 0xFF, 0x4D, 0x82)
WHITE_ARGB = (0xFF, 0xFF, 0xFF, 0xFF)

# The head, in head coordinates: its top is at y = 448 and it is symmetric about
# x = CX. Each list is the right half, from the top of the axis to the bottom:
# ("C", control, control, end) or ("Q", control, end).
HEAD_TOP = (CX, 448)
HEAD_BROW = [("C", (628, 448), (716, 498), (750, 588))]
HEAD_TUFTS = {
    2: [("Q", (768, 644), (816, 666)), ("Q", (790, 682), (778, 696)),
        ("Q", (788, 716), (806, 736)), ("Q", (780, 744), (758, 750))],
    1: [("Q", (772, 646), (838, 674)), ("Q", (792, 712), (760, 748))],
}
HEAD_CHIN = [("C", (728, 804), (622, 824), (CX, 824))]

# The right ear, in head coordinates before EAR_PLACING: a leaf about 100 px wide
# where it meets the head. Its pink follows its outline and ends in a soft point
# above the head.
EAR_OUTLINE = [("M", (616, 545)), ("C", (588, 380), (640, 150), (700, 150)),
               ("C", (764, 150), (776, 390), (716, 565)), ("Z",)]
EAR_PINK = ("M678 488C650 454 630 402 634 352C640 282 668 188 700 188"
            "C726 188 734 272 732 332C730 402 712 458 678 488Z")
EAR_LENGTH = 0.95     # the ear's length, as a share of EAR_OUTLINE's
EAR_PIVOT = (666, 560)   # the ear is stretched from here, and leans about a point 5 px above

EYE_Y = 664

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


def num(value, places):
    text = ("%." + str(places) + "f") % value
    text = text.rstrip("0").rstrip(".") if "." in text else text
    return "0" if text in ("-0", "") else text


# --- transforms and paths ---------------------------------------------------
# A transform is SVG's matrix (a, b, c, d, e, f). A path is a list of commands on
# absolute points: ("M", p), ("C", c1, c2, p), ("Q", c, p), ("Z",), and
# ("A", rx, ry, large, sweep, p) for an arc of an upright ellipse.

def translate(x, y):
    return (1, 0, 0, 1, x, y)


def scale(sx, sy=None):
    return (sx, 0, 0, sx if sy is None else sy, 0, 0)


def rotate(degrees, cx, cy):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return (c, s, -s, c, cx - c * cx + s * cy, cy - s * cx - c * cy)


def compose(*transforms):
    """One transform that applies the given ones from last to first, as SVG's transform list does."""
    a, b, c, d, e, f = 1, 0, 0, 1, 0, 0
    for a2, b2, c2, d2, e2, f2 in transforms:
        a, b, c, d, e, f = (a * a2 + c * b2, b * a2 + d * b2, a * c2 + c * d2, b * c2 + d * d2,
                            a * e2 + c * f2 + e, b * e2 + d * f2 + f)
    return (a, b, c, d, e, f)


def placing(steps):
    """A list of ("translate", x, y), ("rotate", degrees, cx, cy) and ("scale", sx, sy) steps,
    as SVG's transform attribute and as one transform. The drawings carry the steps, not the
    product, so a renderer rounds them the same way whatever made the list."""
    made = {"translate": translate, "rotate": rotate, "scale": scale}
    text = " ".join("%s(%s)" % (step[0], " ".join(num(v, 4) for v in step[1:])) for step in steps)
    return text, compose(*(made[step[0]](*step[1:]) for step in steps))


def moved(path, m):
    """The path under transform m. Arcs survive only a uniform scale and a move."""
    a, b, c, d, e, f = m

    def at(p):
        return (a * p[0] + c * p[1] + e, b * p[0] + d * p[1] + f)

    out = []
    for cmd in path:
        if cmd[0] == "A":
            assert b == 0 and c == 0 and abs(a - d) < 1e-9, "arcs can't be rotated or stretched"
            out.append(("A", cmd[1] * a, cmd[2] * a, cmd[3], cmd[4], at(cmd[5])))
        else:
            out.append((cmd[0],) + tuple(at(p) for p in cmd[1:]))
    return out


def reversed_path(path):
    """A closed path of curves, drawn the other way round."""
    points = [cmd[-1] for cmd in path if cmd[0] != "Z"]
    out = [("M", points[-1])]
    for i in range(len(points) - 1, 0, -1):
        out.append((path[i][0],) + tuple(reversed(path[i][1:-1])) + (points[i - 1],))
    return out + [("Z",)]


def mirrored(path):
    """The path's mirror image about x = CX, drawn the same way round as the original."""
    return reversed_path(moved(path, (-1, 0, 0, 1, 2 * CX, 0)))


def symmetric(start, half):
    """A closed path from the right half of a shape symmetric about x = CX."""
    right = [("M", start)] + list(half)
    left = reversed_path(moved(right, (-1, 0, 0, 1, 2 * CX, 0)))
    return right + left[1:]


def cubics(path):
    """The path with its quadratic curves written as cubic ones."""
    out, here = [], None
    for cmd in path:
        if cmd[0] == "Q":
            q, p = cmd[1], cmd[2]
            out.append(("C", (here[0] + 2 / 3 * (q[0] - here[0]), here[1] + 2 / 3 * (q[1] - here[1])),
                        (p[0] + 2 / 3 * (q[0] - p[0]), p[1] + 2 / 3 * (q[1] - p[1])), p))
        else:
            out.append(cmd)
        if cmd[0] != "Z":
            here = cmd[-1]
    return out


def bounds(paths):
    """The box (left, top, right, bottom) around paths made of cubic curves."""
    xs, ys, here = [], [], None
    for path in paths:
        for cmd in path:
            if cmd[0] == "C":
                for i in range(1, 41):
                    t = i / 40
                    w = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
                    pts = (here,) + cmd[1:]
                    xs.append(sum(k * p[0] for k, p in zip(w, pts)))
                    ys.append(sum(k * p[1] for k, p in zip(w, pts)))
            elif cmd[0] == "M":
                xs.append(cmd[1][0])
                ys.append(cmd[1][1])
            if cmd[0] != "Z":
                here = cmd[-1]
    return min(xs), min(ys), max(xs), max(ys)


def svg_d(path, places=2):
    out = []
    for cmd in path:
        if cmd[0] == "A":
            out.append("A%s %s 0 %d %d %s %s" % (num(cmd[1], places), num(cmd[2], places), cmd[3], cmd[4],
                                                  num(cmd[5][0], places), num(cmd[5][1], places)))
        else:
            out.append(cmd[0] + " ".join("%s %s" % (num(p[0], places), num(p[1], places)) for p in cmd[1:]))
    return "".join(out)


# --- the character ----------------------------------------------------------

def head_outline(tufts):
    """The head: a wide cat's face with cheek tufts, two a side, or one at the small sizes."""
    return symmetric(HEAD_TOP, HEAD_BROW + HEAD_TUFTS[tufts] + HEAD_CHIN)


def ear_placing(width):
    """Where the right ear sits on the head: stretched to its length and to `width`, leaning
    12 degrees outward in all, so the pair makes a V. Returns placing()'s pair."""
    px, py = EAR_PIVOT
    return placing([("translate", -20, 0), ("rotate", 7.3, px, py - 5), ("translate", px, py),
                    ("scale", width, EAR_LENGTH), ("translate", -px, -py)])


def eye_outline(x, rx, ry):
    """An eye, drawn anticlockwise: the opposite way round to the head and the ears."""
    return [("M", (x, EYE_Y - ry)), ("A", rx, ry, 0, 0, (x, EYE_Y + ry)), ("A", rx, ry, 0, 0, (x, EYE_Y - ry)),
            ("Z",)]


def background_defs():
    out = []
    for name, cx, cy, r, stops in BLOBS:
        marks = "".join('<stop offset="%s" stop-color="%s" stop-opacity="%s"/>' % stop for stop in stops)
        out.append('<radialGradient id="b-%s" gradientUnits="userSpaceOnUse" cx="%d" cy="%d" r="%d">%s</radialGradient>'
                   % (name, cx, cy, r, marks))
    return "".join(out)


DEFS = background_defs() + """
<linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#fff" stop-opacity="0.22"/><stop offset="0.35" stop-color="#fff" stop-opacity="0"/>
</linearGradient>
<linearGradient id="fur" gradientUnits="userSpaceOnUse" x1="0" y1="440" x2="0" y2="830">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="0.55" stop-color="#F6ECFC"/><stop offset="1" stop-color="#DCC8F2"/>
</linearGradient>
<linearGradient id="earin" gradientUnits="userSpaceOnUse" x1="0" y1="188" x2="0" y2="488">
  <stop offset="0" stop-color="#F9BFD8"/><stop offset="1" stop-color="#EE8FB4"/>
</linearGradient>
<linearGradient id="bodyfur" gradientUnits="userSpaceOnUse" x1="0" y1="740" x2="0" y2="930">
  <stop offset="0" stop-color="#DFCDF3"/><stop offset="1" stop-color="#CDB5EA"/>
</linearGradient>
<linearGradient id="pawfur" gradientUnits="userSpaceOnUse" x1="0" y1="840" x2="0" y2="930">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#EADCF8"/>
</linearGradient>
<clipPath id="tile">%s</clipPath>
<filter id="drop" x="-20%%" y="-20%%" width="140%%" height="150%%">
  <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#3A0F55" flood-opacity="0.30"/>
</filter>
<filter id="soft" x="-20%%" y="-20%%" width="140%%" height="150%%">
  <feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="#5A2A78" flood-opacity="0.28"/>
</filter>
<filter id="under" x="-10%%" y="-10%%" width="120%%" height="120%%"><feGaussianBlur stdDeviation="5"/></filter>
""" % TILE

# The tile's own shadow, in the canvas's margin: macOS 15 shows the icon as drawn and
# expects one. macOS 26 and later mask the icon to the tile and cast their own.
TILE_SHADOW = '<rect x="%d" y="%d" width="%d" height="%d" rx="%s" fill="#000" fill-opacity="0.3" filter="url(#under)"/>' % (
    TILE_INSET, TILE_INSET + 10, TILE_SIDE, TILE_SIDE, TILE_RADIUS)

BACKGROUND = '<g clip-path="url(#tile)">' + "".join(
    '<rect x="%d" y="%d" width="%d" height="%d" fill="%s"/>' % (TILE_INSET, TILE_INSET, TILE_SIDE, TILE_SIDE, fill)
    for fill in [BASE] + ["url(#b-%s)" % blob[0] for blob in BLOBS] + ["url(#gloss)"]) + "</g>"


def both(svg):
    """A right-side drawing and its mirror image."""
    return svg + '<g transform="matrix(-1 0 0 1 %d 0)">%s</g>' % (2 * CX, svg)


# The pieces of the character, on the 1024 px canvas. The head's pieces are in head
# coordinates, which cabbit() moves up by HEAD_DY.
HEAD_DY = -20
BODY_D = "M372 790C338 822 320 876 316 980H708C704 876 686 822 652 790Z"
WHISKERS = '<path d="M690 742L856 714"/><path d="M696 762L866 764"/><path d="M688 782L846 810"/>'
WHISKER_W = 6
PAW = dict(cx=646, cy=886, rx=70, ry=50)
TOES = '<path d="M626 892V916"/><path d="M666 892V916"/>'
TOE_W = 7
NOSE_Y = 728


def stripe_paths(w):
    """The three forehead stripes, `w` px wide at the top: the centre one and the right one."""
    centre = f'<path d="M{CX - w} 420H{CX + w}Q{CX + w * 0.7:.1f} 505 {CX} 552Q{CX - w * 0.7:.1f} 505 {CX - w} 420Z"/>'
    side = (f'<path transform="rotate(-13 580 440)" d="M{580 - w} 420H{580 + w}'
            f'Q{580 + w * 0.7:.1f} 492 580 532Q{580 - w * 0.7:.1f} 492 {580 - w} 420Z"/>')
    return centre, side


def highlight_circles(eye, eye_dx, highlights):
    """The eyes' highlights, lit from the top left: (x, y, r, opacity) each."""
    rx, ry = eye
    out = []
    for x in (CX - eye_dx, CX + eye_dx) if highlights else ():
        out.append((f"{x - rx * 0.30:.1f}", f"{EYE_Y - ry * 0.36:.1f}", f"{rx * 0.32:.1f}", None))
        if highlights > 1:
            out.append((f"{x + rx * 0.34:.1f}", f"{EYE_Y + ry * 0.38:.1f}", f"{rx * 0.15:.1f}", "0.85"))
    return out


def nose_d(s):
    ny = NOSE_Y
    return (f'M{CX - 20 * s:.1f} {ny - 10 * s:.1f}Q{CX} {ny - 17 * s:.1f} {CX + 20 * s:.1f} {ny - 10 * s:.1f}'
            f'Q{CX + 17 * s:.1f} {ny + 6 * s:.1f} {CX} {ny + 13 * s:.1f}Q{CX - 17 * s:.1f} {ny + 6 * s:.1f} {CX - 20 * s:.1f} {ny - 10 * s:.1f}Z')


def mouth_paths(s):
    """The mouth's three strokes, under a nose of scale `s`."""
    my = NOSE_Y + 13 * s
    return (f'<path d="M{CX} {my:.1f}V{my + 12:.1f}"/>'
            f'<path d="M{CX} {my + 12:.1f}C{CX + 6} {my + 34:.1f} {CX + 34} {my + 36:.1f} {CX + 42} {my + 16:.1f}"/>'
            f'<path d="M{CX} {my + 12:.1f}C{CX - 6} {my + 34:.1f} {CX - 34} {my + 36:.1f} {CX - 42} {my + 16:.1f}"/>')


def cabbit(*, ear_w=1.0, inner_ear=True, tufts=2, stripes=True, stripe_w=15, whiskers=False, body=True, toes=True,
           eye=(42, 50), eye_dx=110, highlights=2, mouth=True, mouth_w=8, nose_scale=1.0, grow=1.0, dy=0):
    """The character on the 1024 px canvas. `grow` and `dy` enlarge and move it about the canvas centre."""
    head_dy = HEAD_DY    # the head and ears sit this far above where their coordinates put them
    back, head_parts, front = [], [], []

    # A cat's body, standing: it starts under the chin and runs off the bottom of the tile.
    if body:
        back.append('<path fill="url(#bodyfur)" d="%s"/>' % BODY_D)

    head = svg_d(head_outline(tufts), 1)

    # Ears and head are one piece of fur. The head's shadow is drawn first, the ears
    # over it, then the head again without a shadow, so nothing falls on the ears.
    ear = '<path fill="#fff" d="%s"/>' % svg_d(EAR_OUTLINE)
    if inner_ear:
        ear += '<path fill="url(#earin)" d="%s"/>' % EAR_PINK
    ear = '<g transform="%s">%s</g>' % (ear_placing(ear_w)[0], ear)
    head_parts.append('<clipPath id="head"><path d="%s"/></clipPath>' % head)
    head_parts.append('<path filter="url(#soft)" fill="url(#fur)" d="%s"/>' % head)
    head_parts.append(both(ear))
    head_parts.append('<path fill="url(#fur)" d="%s"/>' % head)

    # Three tabby stripes on the forehead.
    if stripes:
        centre, side = stripe_paths(stripe_w)
        head_parts.append(f'<g clip-path="url(#head)" fill="{STRIPE}">{centre}{both(side)}</g>')

    # Eyes. The light comes from the top left for both, so the highlights aren't mirrored.
    rx, ry = eye
    head_parts.append(both(f'<ellipse cx="{CX + eye_dx}" cy="{EYE_Y}" rx="{rx}" ry="{ry}" fill="{PLUM}"/>'))
    for x, y, r, opacity in highlight_circles(eye, eye_dx, highlights):
        head_parts.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff"' +
                          (f' opacity="{opacity}"/>' if opacity else '/>'))

    s = nose_scale
    if s:
        head_parts.append(f'<path fill="{NOSE}" d="{nose_d(s)}"/>')
    if mouth:
        head_parts.append(
            f'<g fill="none" stroke="{PLUM}" stroke-width="{mouth_w}" stroke-linecap="round" stroke-linejoin="round">'
            f'{mouth_paths(s)}</g>')
    if whiskers:
        head_parts.append(f'<g fill="none" stroke="{WHISKER}" stroke-width="{WHISKER_W}" stroke-linecap="round">'
                          f'{both(WHISKERS)}</g>')

    # Front paws on the tile's bottom edge, which cuts their undersides flat.
    if body:
        paw = '<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"'.format(**PAW) + ' fill="url(#pawfur)" filter="url(#soft)"/>'
        if toes:
            paw += (f'<g fill="none" stroke="{TOE}" stroke-width="{TOE_W}" stroke-linecap="round">{TOES}</g>')
        front.append(both(paw))

    inner = "".join(back) + f'<g transform="translate(0 {head_dy})">{"".join(head_parts)}</g>' + "".join(front)
    t = f"translate({CX} {CX + dy}) scale({grow}) translate({-CX} {-CX})"
    # Everything is clipped to the tile: macOS 26 and later shrink an icon that draws
    # outside it onto a grey tile.
    return f'<g clip-path="url(#tile)"><g filter="url(#drop)" transform="{t}">{inner}</g></g>'


# The head-only drawings leave out the body and grow the head to fill the tile.
HEAD_ONLY = dict(body=False, tufts=1, whiskers=False, grow=1.12, dy=47)
TINY_EYE, TINY_EYE_DX, TINY_EAR_W = (56, 64), 118, 1.15
DRAWINGS = {
    "large": dict(whiskers=True),
    "dock": dict(highlights=1, eye=(46, 54), mouth_w=10, stripe_w=20, toes=False, nose_scale=1.15, ear_w=1.04),
    "mid": dict(highlights=1, eye=(50, 58), mouth_w=13, stripe_w=24, toes=False, nose_scale=1.35, ear_w=1.08),
    "small": dict(HEAD_ONLY, highlights=0, stripes=False, eye=(52, 60), mouth=False, nose_scale=1.6, ear_w=1.08),
    "tiny": dict(HEAD_ONLY, highlights=0, stripes=False, eye=TINY_EYE, eye_dx=TINY_EYE_DX, mouth=False, nose_scale=0,
                 inner_ear=False, ear_w=TINY_EAR_W),
}
# The colour logo is a drawing cropped to the tile; product-logos.txt gives each
# rendered size the drawing nearest to it.
LOGOS = {"logo-large.svg": "large", "logo.svg": "dock", "logo-mid.svg": "mid", "logo-small.svg": "small", "logo-tiny.svg": "tiny"}


def drawing(name, crop=None, placing=""):
    """One of the five drawings as an SVG document: on the app icon's canvas, or, with
    `crop` a size in pixels, cropped to the tile at that size. `placing` adds attributes,
    for setting the drawing inside another SVG."""
    if crop is None:
        frame = 'width="1024" height="1024" viewBox="0 0 1024 1024"'
        under = TILE_SHADOW
    else:
        under = ""
        frame = 'width="%s" height="%s" viewBox="%d %d %d %d"' % (crop, crop, TILE_INSET, TILE_INSET, TILE_SIDE,
                                                                   TILE_SIDE)
    return '<svg xmlns="http://www.w3.org/2000/svg" %s%s><defs>%s</defs>%s%s%s</svg>\n' % (
        placing, frame, DEFS, under, BACKGROUND, cabbit(**DRAWINGS[name]))


# --- the one-colour mark ----------------------------------------------------

def silhouette_shapes():
    """The one-colour mark in head coordinates: the "tiny" drawing's outline. The head and
    the two ears are drawn clockwise and overlap; the eyes are drawn anticlockwise, so the
    non-zero fill rule joins the first three and cuts the eyes out."""
    ear = moved(EAR_OUTLINE, ear_placing(TINY_EAR_W)[1])
    rx, ry = TINY_EYE
    return (cubics(head_outline(1)), ear, mirrored(ear),
            eye_outline(CX - TINY_EYE_DX, rx, ry), eye_outline(CX + TINY_EYE_DX, rx, ry))


def silhouette(canvas, fill=1.0, dy=0.0):
    """The one-colour mark centred on a square canvas, its longer side fill * canvas."""
    shapes = silhouette_shapes()
    left, top, right, bottom = bounds(shapes[:3])
    s = canvas * fill / max(right - left, bottom - top)
    m = compose(translate(canvas / 2 - s * (left + right) / 2, canvas / 2 + dy - s * (top + bottom) / 2), scale(s))
    return [moved(shape, m) for shape in shapes]


def rounded_square(canvas, fill):
    """The tile, flat: a square of fill * canvas with the tile's share of corner radius."""
    side = canvas * fill
    r = side * TILE_RADIUS / TILE_SIDE
    a, b = (canvas - side) / 2, (canvas + side) / 2
    return [("M", (a + r, a)), ("L", (b - r, a)), ("A", r, r, 0, 1, (b, a + r)), ("L", (b, b - r)),
            ("A", r, r, 0, 1, (b - r, b)), ("L", (a + r, b)), ("A", r, r, 0, 1, (a, b - r)), ("L", (a, a + r)),
            ("A", r, r, 0, 1, (a + r, a)), ("Z",)]


def mono_svg(size, fill, colour):
    d = "".join(svg_d(shape) for shape in silhouette(size, fill))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">\n'
            '  <path fill="%s" d="%s"/>\n</svg>\n' % (size, size, size, size, colour, d))


# The one-colour large mark: the "large" drawing's character in one colour, without its
# tile. Its outline is the body, the paws, the head, the ears and the whiskers that
# reach past the cheeks; its details are cut out of it: the ears' insides, the
# stripes, the eyes (with their highlights left in), the nose, the mouth, the
# whiskers across the cheeks, the toes, a thin gap where the chin meets the body, and
# a gap in the body around each paw. The tile's bottom edge still cuts the body and the paws flat.
MONO_GAP = 12

# The sunglasses, in head coordinates: the right lens, with its arm out to the cheek's
# edge, half of the bridge, and the glints left in each lens. The light comes from the
# top left for both lenses, so the glints are moved to the left lens, not mirrored.
LENS_D = ("M548 606C600 596 680 596 728 608Q742 612 740 628C736 696 704 738 646 738"
          "C584 738 546 700 536 632Q533 610 548 606Z")
LENS_ARM_D = "M724 607L800 596V624L734 640Z"
BRIDGE_D = "M511 612H552V636H540Q528 628 511 628Z"
GLINTS = '<path d="M598 622H628L596 690Q580 676 573 658Z"/><path d="M646 622H658L620 704Q613 702 607 698Z"/>'
LENS_DX = 252    # from the left lens's glints to the right one's


def sunglasses():
    """The sunglasses as a cut in the one-colour mark's mask: black, with white glints."""
    right = "".join('<path d="%s"/>' % d for d in (LENS_D, LENS_ARM_D, BRIDGE_D))
    return ('<g clip-path="url(#mono-head)" fill="#000">%s</g><g fill="#fff">%s<g transform="translate(%d 0)">%s</g></g>'
            % (both(right), GLINTS, -LENS_DX, GLINTS))


def mono_large_parts(colour, shades=False):
    """The one-colour large mark's definitions, its shape (masked, in `colour`, on the
    1024 px canvas) and the square view box around it. With `shades`, it wears sunglasses,
    which hide its eyes."""
    large = dict(DRAWINGS["large"])
    eye, eye_dx, highlights = large.get("eye", (42, 50)), large.get("eye_dx", 110), large.get("highlights", 2)
    stripe_w, mouth_w = large.get("stripe_w", 15), large.get("mouth_w", 8)
    head = svg_d(head_outline(2), 1)
    ear_t, ear_m = ear_placing(1.0)
    paw = '<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/>'.format(**PAW)
    paw_gap = '<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/>'.format(
        cx=PAW["cx"], cy=PAW["cy"], rx=PAW["rx"] + MONO_GAP, ry=PAW["ry"] + MONO_GAP)
    centre, side = stripe_paths(stripe_w)
    rx, ry = eye
    head_up = f'transform="translate(0 {HEAD_DY})"'
    round_stroke = 'fill="none" stroke-linecap="round" stroke-linejoin="round"'

    # The frame: the character's outline, which ends at the tile's bottom edge, in a
    # square with a little room around it.
    ear = moved(EAR_OUTLINE, ear_m)
    left, top, right, _ = bounds([cubics(head_outline(2)), ear, mirrored(ear)])
    top += HEAD_DY
    left = min(left, 2 * CX - 866 - WHISKER_W / 2)
    right = max(right, 866 + WHISKER_W / 2)
    bottom = TILE_INSET + TILE_SIDE
    side_len = max(right - left, bottom - top) * 1.04
    box = (CX - side_len / 2, (top + bottom) / 2 - side_len / 2, side_len, side_len)

    eyes = sunglasses() if shades else "".join([
        both(f'<ellipse cx="{CX + eye_dx}" cy="{EYE_Y}" rx="{rx}" ry="{ry}" fill="#000"/>'),
        "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff"/>' for x, y, r, _ in highlight_circles(eye, eye_dx, highlights)),
    ])
    cut = "".join([
        '<rect x="0" y="0" width="1024" height="1024" fill="#fff"/>',
        f'<g {head_up}>',
        both(f'<path transform="{ear_t}" fill="#000" d="{EAR_PINK}"/>'),
        f'<g clip-path="url(#mono-head)" fill="#000">{centre}{both(side)}</g>',
        eyes,
        f'<path fill="#000" d="{nose_d(1.0)}"/>',
        f'<g {round_stroke} stroke="#000" stroke-width="{mouth_w}">{mouth_paths(1.0)}</g>',
        f'<g clip-path="url(#mono-head)" {round_stroke} stroke="#000" stroke-width="{WHISKER_W}">{both(WHISKERS)}</g>',
        '</g>',
        f'<g clip-path="url(#mono-body)"><path {head_up} fill="none" stroke="#000" stroke-width="{MONO_GAP}" d="{head}"/></g>',
        # Around each paw, a gap in the body; the paw itself keeps its whole outline.
        f'<g fill="#000">{both(paw_gap)}</g>',
        f'<g fill="#fff">{both(paw)}</g>',
        f'<g {round_stroke} stroke="#000" stroke-width="{TOE_W}">{both(TOES)}</g>',
    ])
    shape = "".join([
        f'<path d="{BODY_D}"/>',
        both(paw),
        f'<g {head_up}>',
        f'<path d="{head}"/>',
        both(f'<path transform="{ear_t}" d="{svg_d(EAR_OUTLINE)}"/>'),
        f'<g {round_stroke} stroke="{colour}" stroke-width="{WHISKER_W}">{both(WHISKERS)}</g>',
        '</g>',
    ])
    defs = "".join([
        f'<clipPath id="mono-tile">{TILE}</clipPath>',
        f'<clipPath id="mono-head"><path d="{head}"/></clipPath>',
        f'<clipPath id="mono-body"><path d="{BODY_D}"/></clipPath>',
        f'<mask id="mono-cut" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">{cut}</mask>',
    ])
    masked = '<g clip-path="url(#mono-tile)"><g mask="url(#mono-cut)" fill="%s">%s</g></g>' % (colour, shape)
    return defs, masked, box


def mono_large_svg(size, colour, shades=False):
    defs, masked, box = mono_large_parts(colour, shades)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s">'
            '<defs>%s</defs>%s</svg>\n' % (size, size, " ".join(num(v, 2) for v in box), defs, masked))


def mono_tile_svg(size, colour):
    """The one-colour large mark the other way round: the tile in `colour`, with the
    character cut out of it, so its details stay in the tile's colour."""
    defs, masked, _ = mono_large_parts("#000")
    out = ('<mask id="mono-out" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">'
           '<rect x="0" y="0" width="1024" height="1024" fill="#fff"/>%s</mask>' % masked)
    tile = '<rect x="%d" y="%d" width="%d" height="%d" rx="%s" fill="%s"/>' % (
        TILE_INSET, TILE_INSET, TILE_SIDE, TILE_SIDE, TILE_RADIUS, colour)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%d %d %d %d">'
            '<defs>%s%s</defs><g mask="url(#mono-out)">%s</g></svg>\n'
            % (size, size, TILE_INSET, TILE_INSET, TILE_SIDE, TILE_SIDE, defs, out, tile))


def icon_file(sizes, coloured):
    """A Chromium .icon file with one representation per canvas size."""
    reps = []
    for size in sizes:
        if coloured:
            # The white cabbit on the flat tile; its eyes show the tile through.
            shapes = [([rounded_square(size, 0.92)], FLAT_TILE_ARGB), (silhouette(size, 0.70, size * 0.02), WHITE_ARGB)]
        else:
            shapes = [(silhouette(size, 0.92), None)]
        lines = ["CANVAS_DIMENSIONS, %d," % size]
        for i, (paths, argb) in enumerate(shapes):
            if i:
                lines.append("NEW_PATH,")
            if argb:
                lines.append("PATH_COLOR_ARGB, %s," % ", ".join("0x%02X" % v for v in argb))
            lines.append("FILL_RULE_NONZERO,")
            for path in paths:
                for c in path:
                    if c[0] == "M":
                        lines.append("MOVE_TO, %s, %s," % (num(c[1][0], 3), num(c[1][1], 3)))
                    elif c[0] == "L":
                        lines.append("LINE_TO, %s, %s," % (num(c[1][0], 3), num(c[1][1], 3)))
                    elif c[0] == "C":
                        lines.append("CUBIC_TO, %s," % ", ".join(num(v, 3) for p in c[1:] for v in p))
                    elif c[0] == "A":
                        lines.append("ARC_TO, %s, %s, 0, %d, %d, %s, %s," % (
                            num(c[1], 3), num(c[2], 3), c[3], c[4], num(c[5][0], 3), num(c[5][1], 3)))
                    else:
                        lines.append("CLOSE,")
        reps.append("\n".join(lines))
    header = ("// Clair product mark. Generated by resources/icon/make_icon.py; do not edit.\n"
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
        elif cmd == "CUBIC_TO":
            paths[-1] += "C%s %s %s %s %s %s" % tuple(args)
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

    for name in DRAWINGS:
        write(os.path.join(HERE, "drawings", name + ".svg"), drawing(name))
    for file_name, name in LOGOS.items():
        write(os.path.join(HERE, file_name), drawing(name, crop=256))

    write(os.path.join(HERE, "logo-mono.svg"), mono_svg(256, 0.94, MONO))
    write(os.path.join(HERE, "logo-mono-white.svg"), mono_svg(256, 0.94, MONO_WHITE))
    write(os.path.join(HERE, "logo-mono-large.svg"), mono_large_svg(256, MONO))
    write(os.path.join(HERE, "logo-mono-tile.svg"), mono_tile_svg(256, MONO))
    write(os.path.join(HERE, "logo-mono-sunglasses.svg"), mono_large_svg(256, MONO, shades=True))
    # WebUI's inline chrome-product icons, drawn at 20 and 24 px like the 24 px .icon files.
    write(os.path.join(HERE, "webui-product-icon.svg"), mono_svg(24, 0.92, MONO))

    for rel, (sizes, coloured) in sorted(VECTOR_ICONS.items()):
        text = icon_file(sizes, coloured)
        write(os.path.join(HERE, "vector_icons", rel), text)
        if preview:
            name = rel.replace("/", "__").replace(".icon", ".svg")
            write(os.path.join(preview, name), icon_preview(text))


if __name__ == "__main__":
    main(sys.argv[1:])
