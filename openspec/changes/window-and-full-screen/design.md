## Decisions

- **The card's margins come from the sidebar's edge.** `CardMargins` works out the margins, the corners and the shadow from where the page area starts in the window, so in full screen they go with the sidebar's own slide and need no animation of their own. Animating the constants beside AppKit's collapse was rejected: two animations to keep in step.
- **A page's own Esc first.** With the notice's 5 seconds rather than a quarter of a second, counting an Esc before the page has it would leave full screen on two dialogs closed in a web app. So the count takes only an Esc Chromium hands back unused.
- **ClairUI says whether the notice shows.** It times the popup and other notices take its place, so the engine asks (`showsExclusiveAccessNotice`) rather than keep a clock of its own.
- **One reason for a sidebar held out.** `BrowserWindowModel.sidebarHold` says what keeps a hidden sidebar revealed: a popover, the form or the icon picker, or no tab. Only the last two bring it out.
- **A small minimum for the page area.** 20 points, the card's margin and a split's gap, so no required constraint can fail with the widest sidebar in the smallest window.
- **The opaque bar is a view in AppKit's title bar,** at its back. A window over the full-screen one, which shows another profile's Space, asks the full-screen window's controller for it.
- **The first window's size is a patch** of `WindowSizer::GetDefaultWindowBounds`, for normal browser windows only: the choice is Chromium's, after the last active window's and the saved placement.
