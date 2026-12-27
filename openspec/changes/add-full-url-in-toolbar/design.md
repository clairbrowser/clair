## Context

`PageHeaderView` centres the host between two groups of controls. As it narrows, it leaves out the pinned extensions, and reload with the link icon, before it cuts the host's text.

## Decisions

- **The preference** is a second value of `ToolbarPreference`, `ClairShowsFullURLInToolbar`, off when nothing is stored. Windows already read that preference again whenever the defaults change, so a change reaches every open window.
- **Only while the toolbar is on,** as the label says. A split's pane headers also show with the toolbar off, and then keep to the host.
- **The whole URL,** scheme and `www.` included, from the tab's `urlText`, but without a user name and password, which Chromium leaves out of its address bar too: they are private, and `https://bank.example@evil.example/` reads as the bank's. The host keeps its colour and the rest is dimmed, so the site still stands out.
- **The controls make way for the host, not the URL.** With the existing rule a long URL would leave out every pinned extension, reload and the link icon on most pages. Instead the part up to the end of the host resists being cut as the host does today, and what follows it gives way before any control. Rejected: letting the whole URL push controls out.
- **Pages without a host** (`chrome://`, files) already show their full URL and don't change.

## Risks

- A URL that fills the toolbar leaves no blank space there to drag the window by. The top of the page still moves it.
