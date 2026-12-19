# Arc's recording dot on pinned rows: reference

The owner's screenshots of Arc, sent on 2026-12-18, in Light Mode, of a sidebar about 178 pt wide (a 162 pt pill). The tab was a Google Meet call. They are at about 2 px per point, cropped by hand, so a measurement is good to a point or so. `add-tab-recording-indicator`'s reference left a pinned tab's row unobserved; these fill that in.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| pinned-away-dot.png | A selected pinned tab away from its pinned URL, recording: the dot, the favicon, the "/" and the title. |
| pinned-split-dot.png | A selected pinned split whose leading page records, the pointer away: the dot in the leading chip, left of its favicon, and "u…" for its title. |
| pinned-split-hover-dot.png | A selected pinned split whose trailing page records, under the pointer: the leading chip as wide as before, the trailing chip narrowed to its dot and favicon, and the − after it. |
| named-pinned-split.png | A selected, named pinned split with a page recording: the badge and the name, no dot. |

## Measurements

**A pinned tab away from its URL.** The dot's leading edge is 9 pt into the pill, where the favicon's frame starts without it, and the favicon's frame 14 pt further in, as on a Today row. The "/" is centred 5 pt after the favicon's frame and the title follows it, as without the dot: the whole row after the dot moves 14 pt.

**A pinned split at rest.** The chips are equal, about 76 pt each. The dot is 5 pt into its chip and the favicon's frame 6 pt after it, as in a Today split (`add-tab-recording-indicator`).

**A pinned split under the pointer.** The leading chip keeps its place and its width, about 76 pt. The trailing chip keeps its leading edge and narrows from about 74 pt to about 45 pt, by about 29 pt: the button and the gap before it. Its dot and favicon keep their places in the chip. 45 pt is the dot's 5 pt inset, the 8 pt dot, 6 pt, the 18 pt favicon frame and 6 pt, with about 2 pt over: the chip shows no title and no ellipsis. The − is centred about 15 pt from the pill's trailing edge.

**A named split.** No dot while a page of it records.

## A pinned tab away from its pinned URL, under the pointer

Frames of the owner's recording of Arc, sent on 2026-12-18 (346 × 106 px at 2 px per point, Light Mode): a pinned tab on "Cat", away from its pinned Wikipedia page, first while another tab shows, then selected. The pill is 36 pt high and starts 8 pt into the frame.

| File | Shows |
|---|---|
| pinned-away-rest.png | Not selected, the pointer away: the favicon, the "/" and the title. |
| pinned-away-row-hover.png | The pointer on the title: a fill from after the favicon to the row's end, the row's button, and no "/". The favicon is outside the fill. |
| pinned-away-back-hover.png | The pointer on the favicon: a rounded square behind it at the row's leading end, the title moved up over "Back to Pinned URL", and neither the fill after the icon nor the row's button. |
| pinned-away-selected-hover.png | Selected, the pointer on the title: the white pill, the "/" and the −. |
| pinned-away-selected-back-hover.png | Selected, the pointer on the favicon: the pill's leading end tinted, up to a straight edge after the favicon, the title over "Back to Pinned URL", and no −. |

**The fill after the icon.** It starts 30.5 pt into the pill, 3.5 pt after the favicon's 18 pt frame, and ends with the pill, at the pill's height, its corners rounded like the pill's. Its colour is the hovered row's.

**Back to Pinned URL.** The pill's leading 36 pt, as high as the pill: the favicon's frame is centred in it. On a row that isn't selected it is a rounded square in the hovered row's colour. On the selected row it is the pill's own end, sRGB (231, 232, 238) on the pill's (242, 244, 247), about 4.5% darker, with the pill's rounding at the leading edge and a straight edge at 36 pt.

**The "/".** About 2 pt across at its middle and at about 30% of the text's colour: heavier than a regular-weight "/". It is centred 5 pt after the favicon's frame, and the title starts 10 pt after the frame, as measured before.

**The title and its line.** The title's cap top is 13.5 pt below the pill's top at rest and 6.5 pt under Back to Pinned URL, with "Back to Pinned URL" under it. Clair's are within half a point.

**The motion.** Coming onto the favicon, the title moves up over five frames at 60 fps (2, 4, 3, 3 and 2 px), while "Back to Pinned URL" fades in; leaving, it moves back over four or five. The fill changes in one frame.

**Mouse down** (the owner's screenshots, 2026-12-18): pinned-away-selected-back-press.png, and light-back-hover.png, light-back-press.png, dark-back-hover.png, dark-back-press.png, dark-selected-back-hover.png and dark-selected-back-press.png, each cropped to the button. The fill against what is behind it:

| | Not selected | Selected |
|---|---|---|
| Light, hover | 4.9% black | 4.5% black |
| Light, mouse down | 6.8% black | 6.2% black |
| Dark, hover | 10.3% white | 9.6% white |
| Dark, mouse down | 6.5% white | 6.4% white |

The button doesn't change size and the favicon doesn't move. With Cmd held, the line reads "Separate From Pinned Tab", which Clair doesn't have.

**The "/", again.** On the selected pill: 15 pt high, 2 pt across its stroke on every row, 30.5% darker than the pill, centred on the pill's height, leaning 3.5 pt over its height.

**The × and the −.** tab-hover-close.png, a hovered Today tab: the × is 10 pt across and high, its strokes 2.5 pt across, centred 18.25 pt from the pill's end, and the title could run to 7 pt before it. The − in the recording is 13 pt across and 2 pt thick.

**The row's button.** Under the pointer the row that isn't selected shows −, where `match-arc-pin-buttons` found × in Arc 1.177.0. Clair keeps ×.

Not observed: Dark Mode, a pinned split that isn't selected under the pointer (its ×), and how much room Arc's chip needs before it shows a title.
