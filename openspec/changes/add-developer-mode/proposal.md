# Proposal

## Why

Someone building a website in Clair has to open DevTools from a menu or a shortcut, and sees only `localhost` in the toolbar, not the port and path they're working on. Arc had a Developer Mode for this, on by itself for local pages: a striped bar with the whole URL and the developer tools one click away. Clair has none of it.

## What Changes

- **Developer mode, kept by site.** On by default for local pages (`localhost` and its subdomains, loopback addresses), off for every other site. The user can turn it on or off for any website.
- **A developer bar** takes the place of the toolbar, or of a split pane's header, over a developer mode page, whether or not the toolbar is on. It's striped, with the page's full URL in a monospaced font.
- **Console, Network and Inspect Element buttons** in the bar, beside copy link, the pinned extensions, the site-controls button and the split button.
- **The URL is edited in the bar,** on a click, with Chromium's suggestions in a dropdown under it, not in the command bar.
- **A button before the URL** that opens Chromium's page info, as the Site Control Center's Site Info does.
- **Back, forward, reload and the sidebar toggle** stay in the sidebar's top row over a developer mode page, as in Arc, and lead the bar only while the sidebar is hidden.
- **A "Developer Mode" switch** in the Site Control Center, first under "Settings", as in Arc.
- **View › Developer › Turn On Developer Mode for This Site,** on Ctrl+D, as in Arc.
- **Tab rows** of developer mode pages show the host and port under the title, and the open tab's has Arc's dashed yellow and black outline.

Left out: Arc's capture buttons and its Extensions button, since Clair has no captures and keeps its extensions in the Site Control Center; Arc's ⌄ menu beside reload; and the JSON formatter extension.

## Capabilities

### New Capabilities

- `developer-mode`: which sites are in developer mode and how that's changed, the developer bar and what it holds in each state of the window, its DevTools buttons, and how a developer mode tab's row looks.

### Modified Capabilities

- `site-control-center`: the "Settings" section gains the "Developer Mode" switch, before "Block Ads & Trackers".
- `sidebar`: with the toolbar on, the top row holds the toggle, back, forward and reload over a developer mode page.
- `page-toolbar`: the sidebar toggle leaves the toolbar's place over a developer mode page while the sidebar is shown.
- `browser-window`: the top row holds buttons with the toolbar on, over a developer mode page.
- `split-view`: a pane that shows a developer mode page has the developer bar for a header.

## Impact

- **`ClairUI`:** the page header, the sidebar's top row, the tab rows, the Site Control Center, the View menu, and a new preference.
- **`ClairHost.h` and the overlay:** whether a URL is local, opening DevTools on a panel, and an anchor for page info. It needs an engine build, and no new patch.
- **Runtime tests:** their pages come from `127.0.0.1`, so the harness has to turn developer mode off for it.
- **Docs:** `docs/reference/arc-toolbar.md` has the measurements this copies, and `docs/product.md` gets where Clair differs from Arc.
