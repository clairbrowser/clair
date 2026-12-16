# Arc's folder popover: reference screenshots and measurements

Probed on 2026-12-15 in Arc 1.177.0 with `tests/probe/`, at 2 px per point, Light Mode, in a 1030 × 975 pt window with its sidebar at the narrowest, 164 pt. "N1" was made for the probe, with seven splits of two pages each, and deleted afterwards. "1" is the author's: seven nested folders, with two tabs in the seventh.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| popover.jpg | The pointer on the closed folder "N1": a field, "Search N1…", with the caret in it, over the folder's tabs, the first one highlighted. Each has its icon, title and the time since it was last used. The two pages of a split have a row each. |
| popover-nested-folders.jpg | "1", whose tabs are seven folders deep: they are listed flat. Hacker News comes first, used a minute after Wikipedia, though the sidebar lists it second. |
| popover-key-down.jpg | Down once: the second row is highlighted. |
| popover-search.jpg | "i" typed: the titles that hold it, the first highlighted. The popover keeps its size. |
| popover-search-pointer-left.jpg | The same with the pointer far from it: it stays. |
| popover-no-match.jpg | "No tabs matching that search" and an emoji. |
| popover-row-menu.jpg | A right click on a row: Copy URL, alone. The row under the pointer is highlighted too. |
| popover-short-window.jpg | In a window 382 pt tall: the popover moved up to stay inside the window. |

## Measurements

In points.

| What | Value |
|---|---|
| The sidebar's edge to the popover | 5 |
| Its width | 239 |
| Its height | 99 with one tab, 318 with six or more |
| The field's part | 48 |
| A row to the next | 45 |
| Its vertical place | centred on the folder's row, when the window has room |
| The row's hover to the popover's first frame | about 500 ms (one recording) |
| The pointer leaving to the fade's start | about 150 ms, and 50 ms to fade |

## What it does

- **Which folders.** Closed ones, also while they list a tab, and one just closed with the pointer still on its row. An open folder and an empty one show only the name's tooltip.
- **Order.** The most recently used first.
- **Search.** The text anywhere in the title or the URL: "8791", the port, found every tab. Case doesn't count ("WAL" finds "walnut"), and the letters have to be together ("ir" found nothing).
- **Keys.** The field takes the keyboard as the popover shows. Up and Down move the highlight and go round the ends. Return shows the tab. Esc closes the popover, also with text in the field.
- **Choosing.** Return or a click shows the tab, or the split that holds it. The folder stays closed and lists it.
- **The pointer.** With nothing typed, the popover stays while the pointer is on the row, in the popover or between them, and goes when it leaves. On another closed folder, that folder's popover shows. With text typed, it stays until Esc, a click outside or a choice.
- **No buttons** show on a row under the pointer.

## What Clair doesn't copy

- **The time since a tab was last used, and the order by it.** Clair lists the tabs in the sidebar's order, with one line each.
- **No buttons.** Clair's rows show × or − under the pointer, by the rule of Arc's sidebar: − on the selected tab, × on any other.
- The emoji.

## Not observed

- Whether the keyboard goes back to the page's field it was taken from.
- Another folder's row with text typed, Dark Mode, and the corner radius and shadow, which weren't measured.
- A drag, a rename and the folder's own menu while the popover shows.
