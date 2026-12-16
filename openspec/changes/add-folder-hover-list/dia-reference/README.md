# Dia's tab group list: reference screenshots and measurements

**Not what Clair copies any more.** This change was first planned from Dia's list. Arc's own folders show a popover with a search field, found on 2026-12-15, and Clair copies that (`arc-reference/`). These are kept for comparison.

Seen on 2026-12-12 in the owner's Dia 1.61.0, from screen captures and 60 fps recordings made with `tests/probe/`, at 2 px per point, Light Mode. The window was 966 × 976 pt with a 190 pt sidebar, and the collapsed group "Group 1" held seven tabs, the second one active.

The first plan took these from Dia:
- a list of a collapsed group's tabs beside the sidebar while the pointer is on the group's row, and none for an expanded group (the owner checked the expanded case);
- a × on the row under the pointer, which in Clair is the pinned row's own × ("Remove Pin"), or its − on the selected tab;
- every tab listed in order, the active one included and highlighted;
- the 300 ms rest before it shows, and its short fades;
- its place: over the page, 4 pt from the sidebar's edge.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| screenshots/group-rest.jpg | The collapsed group at rest: its row, "Group 1" with a chevron, and under it the group's active tab only. |
| screenshots/group-list.jpg | The pointer on the group's row. The row shows a × at its trailing end, and the list shows over the page: the seven tabs, the active one in a white pill, then a "New Tab" row. |
| screenshots/group-list-row-hover.jpg | The pointer in the list, on its third row: the row has a pill and a × at its trailing end. The group's row no longer shows its ×. |

## Measurements

In points, from the screenshots' pixels halved.

| What | Value |
|---|---|
| The list's leading edge | 194, so 4 from the sidebar's edge at 190 |
| Its width | 222 |
| Its top | 95 from the window's top; the group's container starts at 97 |
| Its height with eight rows | 338: rows 41 apart, and 5 above and below |
| The active row's pill | 38 tall, inset 6 from the list's edges |
| Its fill | grey 244 in Light Mode, with a 1 px border of grey 220 between two white lines |
| The pointer on the row to the list's first frame | 300 ms (two recordings: 300 and 300) |
| Fade in, and fade out | about 70 ms each |
| The pointer leaving the list to its fade | none seen: the fade starts within a frame or two |

## What the recordings show

- **Into the list.** The list stays while the pointer moves from the group's row into it, across the 4 pt between them.
- **Leaving.** With the pointer over the page, outside the list, the list fades at once.
- **Rows.** A row under the pointer shows a hover pill and a ×.

## Not measured

- How long the list waits while the pointer is between the row and the list, or moves diagonally towards it: the recorded move crossed the gap in one step.
- The corner radius and the shadow.
- Dark Mode.
- A click in the list, and its × buttons: the probe only moved the pointer in the owner's profile.
- A list taller than the window, and a group near the window's bottom.

## Not taken from Dia

- The "New Tab" row: a Clair folder holds pinned tabs only.
- The 41 pt rows and the look of the list: Clair uses its sidebar's row metrics and its popovers' surface.

## Probing Dia

The probe's `hover` hangs while the list shows: XCUITest waits for Dia to idle. Move the real pointer with `build/probe/bin/mouse move <x> <y>`, in screen points, and record with `record.sh … --run <script>`.
