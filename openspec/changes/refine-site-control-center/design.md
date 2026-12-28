## Context

`ClairTab.isNotSecure` is true for Chromium's WARNING and DANGEROUS levels. Its other levels, SECURE and NONE, look the same to `ClairUI`. NONE covers a plain HTTP page from this Mac, an error page and a page still loading.

## Decisions

- **Secure is an encrypted connection Chromium doesn't rate as not secure.** The pill says "Secure" for an `https:` page with `isNotSecure` false, and for an extension's own page, which no connection carries. Every other page is "Not Secure", `http://localhost` among them: "Secure" there would contradict the page info the pill opens, which calls any plain HTTP connection not secure. Telling SECURE from NONE in `ClairHost.h` would need an engine and change only `https:` pages that failed to load.
- **"Site Info" stays as VoiceOver's hint,** since the pill's text no longer says what its click does.
- **The badge is in the toolbar's 24 pt box,** centred on the tile, so it ends 1 pt short of the pin badge.
- **The filled puzzle piece is the grid's alone.** The sidebar's and the toolbar's stay outlined.
- **No scroll view.** The grid is laid out in the content itself, reaching 3 pt past its tiles for the pin badges. AppKit keeps the popover on the screen.

## Risks / Trade-offs

- A popover with a great many extensions can be taller than a small display. The author chose growing over scrolling.
