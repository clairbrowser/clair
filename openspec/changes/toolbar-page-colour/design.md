## Context

`PageHeaderView` draws the toolbar, a split's pane headers and the Peek's toolbar, on a fixed grey. The engine reports no colour for a page, but `-[ClairBrowser requestPreviewOfTab:size:completion:]` already copies a shown page's pixels.

## Goals / Non-Goals

**Goals:** the page's colour behind each header, with a look that suits it, and no engine build.

**Non-Goals:** following a page as it scrolls or repaints its header; new ink values; keeping colours across launches.

## Decisions

- **Read the pixels through the preview request.** It gives the top strip of a shown page at full resolution when asked for a strip as wide as the page and 12 points tall. Alternatives: `theme-color` and the page's background colour, which need an engine change and often aren't what the page shows at its top.
- **One record for the app** (`PageColors`), as a tab moves between windows. It says which pages still need a reading; each window reads the pages it shows. A hidden page can't be copied, so one that loaded in the background is read as it's first shown.
- **The header's `appearance` picks the ink.** Every colour in a header already resolves for its view's appearance, so setting Light or Dark on the header by the bar's lightness needs no second set of values. What opens from a header (menus, popovers) is given its window's appearance, or it would follow the bar.
- **A changed appearance reads again.** A page that follows Light and Dark Mode repaints with no load, and its toolbar would keep the old colour.

## Risks / Trade-offs

- A copy can fail, as while the window is covered: it's tried again a few times, and once the window or the tab shows again.
