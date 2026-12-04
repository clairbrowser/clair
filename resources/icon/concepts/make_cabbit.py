#!/usr/bin/env python3
"""Draw the two candidate app icons of the redesign-app-icon-as-cabbit change.

Clair is a cabbit, a cat with a rabbit's ears, on a colourful tile. The two
candidates differ only in the ears:

  a   ears that end inside the tile
  b   longer ears that the tile's top edge cuts off before their tips

Each candidate is drawn five times, simpler as it gets smaller, and macOS shows
each size its own drawing (design D2):

  large   512 and 1024 px   everything
  dock    128 and 256 px    no whiskers or toes, a bolder face
  mid     64 px             the same, bolder again
  small   32 px             head only
  tiny    16 px             the outline and the eyes

Writes <candidate>-<size>.svg for all ten. Standard library only.

Usage: make_cabbit.py OUT_DIR
"""

import sys
from pathlib import Path

# The canvas is 1024 px with the tile inset 100 px, the layout macOS 11 to 15
# expect of an app icon. macOS 26 and later mask the same tile to their rounder
# corners (design D3).
CX = 512
TILE = '<rect x="100" y="100" width="824" height="824" rx="185.4"/>'

PLUM = "#3A2142"     # eyes and mouth
NOSE = "#F088AE"
STRIPE = "#E2AED6"
WHISKER = "#D2A4D8"
TOE = "#CFA9DE"

# The background: a diagonal base under seven soft blobs of colour. To recolour the
# tile, change these and nothing else. (id, centre x, centre y, radius, stops)
BASE = ("#FF4A8D", "#7B52F2")
BLOBS = [
    ("magenta", 512, 540, 330, [(0, "#E23AD2", 0.75), (1, "#E23AD2", 0)]),
    ("red", 110, 520, 360, [(0, "#FF3048", 1), (1, "#FF3048", 0)]),
    ("pink", 210, 190, 430, [(0, "#FF2C9C", 1), (1, "#FF2C9C", 0)]),
    ("violet", 910, 610, 430, [(0, "#A44BFF", 1), (1, "#A44BFF", 0)]),
    ("orange", 800, 210, 520, [(0, "#FFAE12", 1), (0.45, "#FF8A1C", 0.85), (1, "#FF7A2A", 0)]),
    ("indigo", 170, 910, 440, [(0, "#4338C4", 1), (1, "#4338C4", 0)]),
    ("sky", 860, 900, 400, [(0, "#1FB2F0", 1), (1, "#1FB2F0", 0)]),
]


def background_defs():
    out = [f'<linearGradient id="base" x1="0" y1="0" x2="1" y2="1">'
           f'<stop offset="0" stop-color="{BASE[0]}"/><stop offset="1" stop-color="{BASE[1]}"/></linearGradient>']
    for name, cx, cy, r, stops in BLOBS:
        marks = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
        out.append(f'<radialGradient id="b-{name}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r}">'
                   f"{marks}</radialGradient>")
    return "".join(out)


DEFS = background_defs() + f"""
<linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#fff" stop-opacity="0.22"/><stop offset="0.35" stop-color="#fff" stop-opacity="0"/>
</linearGradient>
<linearGradient id="fur" gradientUnits="userSpaceOnUse" x1="0" y1="440" x2="0" y2="830">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="0.55" stop-color="#F6ECFC"/><stop offset="1" stop-color="#DCC8F2"/>
</linearGradient>
<linearGradient id="earin-a" gradientUnits="userSpaceOnUse" x1="0" y1="188" x2="0" y2="488">
  <stop offset="0" stop-color="#F9BFD8"/><stop offset="1" stop-color="#EE8FB4"/>
</linearGradient>
<linearGradient id="earin-b" gradientUnits="userSpaceOnUse" x1="0" y1="-320" x2="0" y2="-80">
  <stop offset="0" stop-color="#F9BFD8"/><stop offset="1" stop-color="#EE8FB4"/>
</linearGradient>
<linearGradient id="bodyfur" gradientUnits="userSpaceOnUse" x1="0" y1="740" x2="0" y2="930">
  <stop offset="0" stop-color="#DFCDF3"/><stop offset="1" stop-color="#CDB5EA"/>
</linearGradient>
<linearGradient id="pawfur" gradientUnits="userSpaceOnUse" x1="0" y1="840" x2="0" y2="930">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#EADCF8"/>
</linearGradient>
<clipPath id="tile">{TILE}</clipPath>
<filter id="drop" x="-20%" y="-20%" width="140%" height="150%">
  <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#3A0F55" flood-opacity="0.30"/>
</filter>
<filter id="soft" x="-20%" y="-20%" width="140%" height="150%">
  <feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="#5A2A78" flood-opacity="0.28"/>
</filter>
"""

BACKGROUND = '<g clip-path="url(#tile)">' + "".join(
    f'<rect x="100" y="100" width="824" height="824" fill="url(#{g})"/>'
    for g in ["base"] + [f"b-{blob[0]}" for blob in BLOBS] + ["gloss"]) + "</g>"


def mirror(p):
    return (2 * CX - p[0], p[1])


def half_to_path(start, segs):
    """Closed path from the right half of a shape symmetric about x = CX.

    segs run from `start`, on the axis, to another point on it: ("C", c1, c2, end)
    or ("Q", c, end).
    """
    out = [f"M{start[0]:.1f} {start[1]:.1f}"]
    for s in segs:
        out.append(s[0] + " ".join(f"{p[0]:.1f} {p[1]:.1f}" for p in s[1:]))
    starts = [start] + [s[-1] for s in segs[:-1]]
    for s, st in zip(reversed(segs), reversed(starts)):
        ctrl = [mirror(p) for p in reversed(s[1:-1])]
        out.append(s[0] + " ".join(f"{p[0]:.1f} {p[1]:.1f}" for p in ctrl + [mirror(st)]))
    return " ".join(out) + "Z"


def flip(svg):
    return f'<g transform="matrix(-1 0 0 1 {2 * CX} 0)">{svg}</g>'


def both(svg):
    """A right-side drawing and its mirror image."""
    return svg + flip(svg)


def ear_a(*, inner, length, width):
    """Candidate a's right ear, in head coordinates (the head's top is at y = 448).

    A leaf about 100 px wide where it meets the head, leaning 12 degrees outward
    in all. The pink follows its outline and ends in a soft point above the head.
    """
    svg = '<path fill="#fff" d="M616 545C588 380 640 150 700 150C764 150 776 390 716 565Z"/>'
    if inner:
        svg += ('<path fill="url(#earin-a)" d="M678 488C650 454 630 402 634 352C640 282 668 188 700 188'
                'C726 188 734 272 732 332C730 402 712 458 678 488Z"/>')
    return (f'<g transform="translate(-20 0) rotate(7.3 666 555) translate(666 560) scale({width} {length}) '
            f'translate(-666 -560)">{svg}</g>')


B_EAR_LENGTH = 372    # base to tip, before `length` stretches it
B_EAR_BASE = (96, 520)   # the base's centre: distance from the head's axis, and y in head coordinates
B_EAR_TILT = 12       # degrees outward, so the pair makes a V


def ear_b(*, inner, length, width):
    """Candidate b's right ear: a blade with a narrow base, widest a little above the middle."""
    h = B_EAR_LENGTH

    def blade(base, wide, top, low=0):
        """Outline from `low` (a soft point when above the base) up to a softly pointed tip at `top`."""
        a, b, c, d = 0.30 * top, 0.40 * top, 0.58 * top, 0.82 * top
        k = 0.20 * wide
        foot = f"M{-base} 0C{-base - 8} {-a:.0f}" if not low else f"M0 {-low}C-20 {-low - 12}"
        back = f"{base + 8} {-a:.0f} {base} 0Z" if not low else f"20 {-low - 12} 0 {-low}Z"
        return (f"{foot} {-wide} {-b:.0f} {-wide} {-c:.0f}C{-wide} {-d:.0f} {-k:.0f} {-0.975 * top:.0f} 0 {-top:.0f}"
                f"C{k:.0f} {-0.975 * top:.0f} {wide} {-d:.0f} {wide} {-c:.0f}C{wide} {-b:.0f} {back}")

    svg = f'<path fill="#fff" d="{blade(38, 84, h)}"/>'
    if inner:
        # The pink ends the same short distance above the head however far the ear is stretched.
        svg += f'<path fill="url(#earin-b)" d="{blade(0, 52, 0.86 * h, low=62 / length)}"/>'
    x, y = CX + B_EAR_BASE[0], B_EAR_BASE[1]
    return f'<g transform="translate({x} {y}) rotate({B_EAR_TILT}) scale({width} {length})">{svg}</g>'


def cabbit(*, ear, ear_len, ear_w=1.0, inner_ear=True, tufts=2, stripes=True, stripe_w=15, whiskers=False,
           body=True, toes=True, eye=(42, 50), eye_dx=110, highlights=2, mouth=True, mouth_w=8, nose_scale=1.0,
           scale=1.0, dy=0):
    """The character on the 1024 px canvas. `scale` and `dy` grow and move it about the canvas centre."""
    head_dy = -20    # the head and ears sit this far above where their coordinates put them
    back, head_parts, front = [], [], []

    # A cat's body, standing: it starts under the chin and runs off the bottom of the tile.
    if body:
        back.append('<path fill="url(#bodyfur)" d="M372 790C338 822 320 876 316 980H708C704 876 686 822 652 790Z"/>')

    # The head: a wide cat's face with cheek tufts, two a side, or one at the small sizes.
    start = (CX, 448)
    segs = [("C", (628, 448), (716, 498), (750, 588))]
    if tufts == 2:
        segs += [("Q", (768, 644), (816, 666)), ("Q", (790, 682), (778, 696)),
                 ("Q", (788, 716), (806, 736)), ("Q", (780, 744), (758, 750))]
    else:
        segs += [("Q", (772, 646), (838, 674)), ("Q", (792, 712), (760, 748))]
    segs += [("C", (728, 804), (622, 824), (CX, 824))]
    head = half_to_path(start, segs)

    # Ears and head are one piece of fur. The head's shadow is drawn first, the ears
    # over it, then the head again without a shadow, so nothing falls on the ears.
    right = ear(inner=inner_ear, length=ear_len, width=ear_w)
    head_parts.append(f'<clipPath id="head"><path d="{head}"/></clipPath>')
    head_parts.append(f'<path filter="url(#soft)" fill="url(#fur)" d="{head}"/>')
    head_parts.append(both(right))
    head_parts.append(f'<path fill="url(#fur)" d="{head}"/>')

    # Three tabby stripes on the forehead.
    if stripes:
        w = stripe_w
        centre = f'<path d="M{CX - w} 420H{CX + w}Q{CX + w * 0.7:.1f} 505 {CX} 552Q{CX - w * 0.7:.1f} 505 {CX - w} 420Z"/>'
        side = (f'<path transform="rotate(-13 580 440)" d="M{580 - w} 420H{580 + w}'
                f'Q{580 + w * 0.7:.1f} 492 580 532Q{580 - w * 0.7:.1f} 492 {580 - w} 420Z"/>')
        head_parts.append(f'<g clip-path="url(#head)" fill="{STRIPE}">{centre}{both(side)}</g>')

    # Eyes. The light comes from the top left for both, so the highlights aren't mirrored.
    rx, ry = eye
    head_parts.append(both(f'<ellipse cx="{CX + eye_dx}" cy="664" rx="{rx}" ry="{ry}" fill="{PLUM}"/>'))
    for x in (CX - eye_dx, CX + eye_dx) if highlights else ():
        head_parts.append(f'<circle cx="{x - rx * 0.30:.1f}" cy="{664 - ry * 0.36:.1f}" r="{rx * 0.32:.1f}" fill="#fff"/>')
        if highlights > 1:
            head_parts.append(f'<circle cx="{x + rx * 0.34:.1f}" cy="{664 + ry * 0.38:.1f}" r="{rx * 0.15:.1f}" '
                              f'fill="#fff" opacity="0.85"/>')

    ny, s = 728, nose_scale
    if s:
        head_parts.append(
            f'<path fill="{NOSE}" d="M{CX - 20 * s:.1f} {ny - 10 * s:.1f}Q{CX} {ny - 17 * s:.1f} {CX + 20 * s:.1f} {ny - 10 * s:.1f}'
            f'Q{CX + 17 * s:.1f} {ny + 6 * s:.1f} {CX} {ny + 13 * s:.1f}Q{CX - 17 * s:.1f} {ny + 6 * s:.1f} {CX - 20 * s:.1f} {ny - 10 * s:.1f}Z"/>')
    if mouth:
        my = ny + 13 * s
        head_parts.append(
            f'<g fill="none" stroke="{PLUM}" stroke-width="{mouth_w}" stroke-linecap="round" stroke-linejoin="round">'
            f'<path d="M{CX} {my:.1f}V{my + 12:.1f}"/>'
            f'<path d="M{CX} {my + 12:.1f}C{CX + 6} {my + 34:.1f} {CX + 34} {my + 36:.1f} {CX + 42} {my + 16:.1f}"/>'
            f'<path d="M{CX} {my + 12:.1f}C{CX - 6} {my + 34:.1f} {CX - 34} {my + 36:.1f} {CX - 42} {my + 16:.1f}"/></g>')
    if whiskers:
        w = '<path d="M690 742L856 714"/><path d="M696 762L866 764"/><path d="M688 782L846 810"/>'
        head_parts.append(f'<g fill="none" stroke="{WHISKER}" stroke-width="6" stroke-linecap="round">{both(w)}</g>')

    # Front paws on the tile's bottom edge, which cuts their undersides flat.
    if body:
        paw = '<ellipse cx="646" cy="886" rx="70" ry="50" fill="url(#pawfur)" filter="url(#soft)"/>'
        if toes:
            paw += (f'<g fill="none" stroke="{TOE}" stroke-width="7" stroke-linecap="round">'
                    '<path d="M626 892V916"/><path d="M666 892V916"/></g>')
        front.append(both(paw))

    inner = "".join(back) + f'<g transform="translate(0 {head_dy})">{"".join(head_parts)}</g>' + "".join(front)
    t = f"translate({CX} {CX + dy}) scale({scale}) translate({-CX} {-CX})"
    # Everything is clipped to the tile: macOS 26 and later shrink an icon that draws
    # outside it onto a grey tile (design D3).
    return f'<g clip-path="url(#tile)"><g filter="url(#drop)" transform="{t}">{inner}</g></g>'


HEAD_ONLY = dict(body=False, tufts=1, whiskers=False)
SIZES = {
    "large": dict(whiskers=True),
    "dock": dict(highlights=1, eye=(46, 54), mouth_w=10, stripe_w=20, toes=False, nose_scale=1.15, ear_w=1.04),
    "mid": dict(highlights=1, eye=(50, 58), mouth_w=13, stripe_w=24, toes=False, nose_scale=1.35, ear_w=1.08),
    "small": dict(HEAD_ONLY, highlights=0, stripes=False, eye=(52, 60), mouth=False, nose_scale=1.6, ear_w=1.08),
    "tiny": dict(HEAD_ONLY, highlights=0, stripes=False, eye=(56, 64), eye_dx=118, mouth=False, nose_scale=0,
                 inner_ear=False, ear_w=1.15),
}
# Per candidate: the ear, its length, and how the head-only sizes are grown and moved to fill the tile.
CANDIDATES = {
    "a": (dict(ear=ear_a, ear_len=0.95), dict(scale=1.12, dy=47)),
    "b": (dict(ear=ear_b, ear_len=1.35), dict(scale=1.19, dy=20)),
}


def svg(candidate, size):
    ears, head_only = CANDIDATES[candidate]
    options = {**ears, **SIZES[size]}
    if size in ("small", "tiny"):
        options.update(head_only)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
            f"<defs>{DEFS}</defs>{BACKGROUND}{cabbit(**options)}</svg>\n")


def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__.strip().splitlines()[-1])
    out = Path(argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for candidate in CANDIDATES:
        for size in SIZES:
            (out / f"{candidate}-{size}.svg").write_text(svg(candidate, size))


if __name__ == "__main__":
    main(sys.argv)
