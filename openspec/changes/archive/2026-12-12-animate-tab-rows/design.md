# Design

## Context

`TabListChange` compares the tab list's rows before and after an update and picks how the table shows the difference: a slide for a folder or the pinned section, at once for everything else (`migrate-sidebar-to-appkit` D3). Arc, recorded at 60 fps with `tests/probe/record.sh` on 2026-12-12 (Arc 1.170), animates a tab's row as the tab opens and closes:

- **Opening** (Cmd+T, a URL, Return): the new row appears in its place at low opacity and fades in, while the rows below slide down from where they were; both end about 100 ms after they start, ease-out (the row below at 23 %, 65 % and 100 % of its 35.5 pt move in successive captured frames).
- **Closing** (Cmd+W): the closed row fades out in place while the row below slides up over it into its place, about 100 to 115 ms, ease-out (26 %, 78 %, 89 %, 96 %, 100 %).

## Decisions

### D1. A fade style for tabs that only come or only go

`TabListChange.Style` gains `.fade(opening:)`. It applies when the change would otherwise be at once, animations are on (not Reduce Motion, not out of a window, not the page sliding between Spaces), the Space is the same, no row moved, no folder toggled, the pinned section didn't collapse or expand, and the rows that change are all tabs' or splits' rows (`TabListRow.isTab`: pinned, in a folder or Today) that either all come or all go. Anything mixed stays at once, as before, so a row under a press, a drag or a rename keeps its view.

### D2. Closing uses the table's fade; opening animates the layers

Closing removes the rows with `NSTableView`'s `.effectFade` in an animation group of `fadeDuration`, 0.1 s, ease-out: the table fades the row out and slides the rows below up, as in Arc.

Opening can't use the table's own insertion animations: recorded in Clair, `.effectFade` showed the new row only once the slide ended, and `.effectGap` and `.slideDown` blanked it for a few frames when the table swapped in its final view. So the rows go in at once, as before, and once the table has laid them out, so their views exist, `fadeIn` adds Core Animation animations to the row views' layers: opacity from 0 for the new rows, and a translation from where they were for the rows below them. The model values never change, so nothing is left behind if an update comes mid-animation. A layer animation is the place for this, not a layout pass (ADR 005: animation transforms).

*Alternative:* a spring, as the sidebar's other motion. Rejected: Arc's recording is a plain ease-out of about 100 ms.

## Risks / Trade-offs

- [Several tabs closed at once, as Clear, fade together] → the same as one tab: each row fades in place and the rows below close the gap.
- [The first Today tab also shows the divider, whose height changes at once] → as in Arc, where "New Tab" moves down with the divider at once.
