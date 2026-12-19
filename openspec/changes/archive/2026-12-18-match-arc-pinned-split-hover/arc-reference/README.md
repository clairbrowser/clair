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

Not observed: Dark Mode, a pinned split that isn't selected under the pointer (its ×), and how much room Arc's chip needs before it shows a title.
