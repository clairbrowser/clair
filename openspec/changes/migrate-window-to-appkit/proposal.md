# Proposal

## Why

The browser window's root and its sidebar are AppKit, but twelve SwiftUI islands still sit in the window through hosting views: the page toolbar, the command bar, find, the overlays over the page and Peek's controls, plus the tab switcher, the tooltip, the Site Control Center and the downloads list in their own panels and popovers. Each island needs glue to live there: wrappers that show AppKit controls inside SwiftUI, empty gestures that stop clicks from firing twice, a focus loop that asks 20 times for the keyboard, a key monitor for one Delete key, and hosting views that are told to lay out again when SwiftUI changes size. The owner wants the whole browser window in AppKit, and `migrate-sidebar-to-appkit` did the first part.

## What Changes

The rest of the browser window moves to AppKit, in eight phases of one pull request each. What it shows and does stays the same, but for the four changes of behavior listed below.

- **The page toolbar, a split's pane headers and Peek's toolbar** become one AppKit view. The wrappers that let SwiftUI show the icon buttons, reload, the split button and the extension buttons go.
- **The command bar and find** become AppKit views around a plain text field. The focus loops, the hidden shortcut button and the Delete key monitor go.
- **The overlays over the page** become AppKit views: the toast, the link status, the notice popup, infobars, the crashed page and Peek's round buttons.
- **The tab switcher's cards, the tooltip and the dragged page card** become AppKit drawing.
- **The Site Control Center and the downloads list** become AppKit views in their popovers, opened one way from the sidebar and the toolbar.
- **SwiftUI's spring arithmetic and color mixing are replaced** with Clair's own, tested to give the same numbers.
- **The Site Control Center closes when its button goes away** (the toolbar hidden, the page full screen, the pane losing the focus). Today it moves to the other site-controls button.
- **A click on a blank part of the other pane's header focuses that pane,** as the split view spec already says. Today only its controls and its host do.
- **Find shows the text the engine gives it, and takes the keyboard only when asked.** Cmd+F with text selected in the page puts the selection in the find field, and switching to a tab whose find is open leaves the keyboard where that tab had it. Today the field keeps its previous text, and takes the keyboard on every such switch. This needs a small engine change, and so an engine build.
- **The keyboard returns to the page when a rename in the sidebar ends.** Today, after a tab, a folder or a Space is renamed, no view has the keyboard until the page is clicked.
- **`NSObservationTrackingEnabled` is set in the app's `Info.plist`,** so AppKit follows the model on macOS 15 as it does by default on macOS 27.
- **The merge gate fails a pull request that brings SwiftUI back into the window:** only the files of the dialogs, Settings and About may import it.

**Out of scope:**
- Dialogs, the import flow, Settings and About stay SwiftUI. So do `SpaceIconField` and `ProfilePopup`, which Manage Spaces uses.
- The menu bar. Chromium builds it and `ClairUI` edits it with `NSMenu`; nothing in it is SwiftUI.
- APIs that exist only on macOS 27 (`NSControl.Events`, drags started from a gesture, `NSTextSelectionManager`), also behind availability checks: the migrated code has one path from macOS 15.6 up.
- Rewriting the sidebar. It changes only where sharing a piece with the rest of the window needs it, and where its name fields hand the keyboard back.
- The items of the sidebar migration's second-look list that aren't about SwiftUI in the window (flaky tests, the folder's opening animation, the test groups' durations).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `site-control-center`: the Site Control Center closes when the site-controls button it hangs from stops showing, and no longer moves to another button.
- `split-view`: a click on a blank part of the other pane's header focuses that pane (a scenario for what the requirement already says).
- `browser-window`: Cmd+F puts the page's selection in the find field; switching to a tab whose find is open leaves the keyboard where it was; and Cmd+F with the field open puts the keyboard in it with its text selected, which `main` already does and the spec didn't say.
- `sidebar`: the keyboard returns to the page when a name field in the sidebar ends its edit.
- `build-pipeline`: the merge gate keeps SwiftUI out of the browser window's files.

## Impact

- **`native/ClairUI/`:** `PageToolbar.swift`, `ToolbarLayout.swift`, `OverlayViews.swift`, `NoticePopup.swift`, `PeekViews.swift`, `TabSwitcher.swift`, `Tooltip.swift`, `SiteControlCenter.swift`, `DownloadsList.swift`, `IconButton.swift`, `RowClickCatcher.swift`, `SpringValue.swift` and the parts of `SplitViews.swift`, `NavigationButtons.swift`, `PinnedExtensions.swift`, `TitleBarArea.swift` and `Fills.swift` that are SwiftUI are rewritten or deleted. `BrowserWindowController`, `BrowserRootView`, `PageCardView`, `URLFieldView` and `SidebarFooterView` lose their hosting code. About 2,250 lines of SwiftUI views go.
- **Tests:** the unit tests that build SwiftUI views are rewritten against the AppKit ones, and each phase adds unit tests for its views. The runtime suite keeps finding every element by the same identifier; it gains a class for find.
- **Tooling:** `tests/probe/compare.sh` learns to capture the page area, child panels and popovers, with states for each surface. `scripts/` gains the check that keeps SwiftUI out of the window, run by the merge gate's `Lint` job.
- **Packaging:** `package.sh` sets one more `Info.plist` key and `verify-app.sh` checks it. Neither is an engine input.
- **Engine:** phase 7 changes `ClairFindBar` in the overlay and the find calls of `native/ClairHost.h`. That changes the engine key once and needs one engine build. No other phase touches an engine input.
- **Docs:** `docs/native-window.md` and `CLAUDE.md` describe the window as part SwiftUI and are updated as each part moves.
- **Research:** `research/` holds four briefs with each surface's exact values, a proposed structure, the tests that break and the traps. `design.md` holds the decisions and answers their open questions.
