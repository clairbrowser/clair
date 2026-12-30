# Tasks

## 1. Engine

- [x] 1.1 Add `-isLocalURL:` to `ClairHost` (D2), `-toggleDevToolsPanel:` with its enum to `ClairBrowser` (D5) and `ClairAnchorKindSiteInfo` (D6) to `native/ClairHost.h`, with `FakeHost` and `FakeBrowser` following. Verify that `ClairUI` builds and `ClairHostObjCxxTests` passes.
- [x] 1.2 Implement them in the overlay, page info's anchor kind included. Check `DevToolsWindow` and `net::IsLocalhost` against the source on the runner. Verify with `./build.sh -c fetch prepare`'s job, the pull request's patch check, passing.
- [x] 1.3 Push the branch and start its engine build (`gh workflow run engine.yml -f ref=<branch>`). Verify that the build and its smoke test pass and the engine is published.

## 2. The setting

- [x] 2.1 Add `DeveloperModePreference` and `DeveloperModeModel` (D1), shared by every window from `NativeLayer`. Verify with a new `DeveloperModeTests` suite: the defaults, a site turned on, a local one turned off and back, pages that aren't websites, and the stored keys.
- [x] 2.2 Add the "Developer Mode" row to the Site Control Center, first under "Settings". Verify with `SiteControlCenterTests`: the rows' order, the row on and off, no row on the new tab page, and sound layout with three rows.
- [x] 2.3 Add View › Developer › "Turn On Developer Mode for This Site" with Ctrl+D (D7). Verify the item's place, title, shortcut and validation with a unit test.
- [x] 2.4 Check that resetting Clair's data removes both keys, since `DataResetTests` reads the preferences. Verify by reading what the reset deletes.

## 3. The developer bar

- [x] 3.1 Split `sidebarShowsControls` in two and extend `PageHeaderPolicy` with developer mode and the hidden sidebar (D4), with no change yet to what shows. Verify with `ToolbarTests` covering each row of D4's table and the split.
- [x] 3.2 Add the developer content to `PageHeaderView` (D3): the site info button, the leading monospaced URL, copy link, the three DevTools buttons, the lines and the stripes. Verify with `PageHeaderTests`: what each state holds, no not-secure icon on an insecure page, no user name or password in the URL, and `expectSoundLayout(of:sizes:)` at the smallest and largest sizes.
- [x] 3.3 Leave controls out in the order "The developer bar in little room" gives. Verify with a narrowing test in `PageHeaderTests`, in a pane too.
- [x] 3.4 Show the bar over developer mode pages with the toolbar on or off, in the page's card and in panes, never in a Peek. Verify with an observation test that changes the tab's URL and then the setting, and finds the header changed after a layout pass.
- [x] 3.5 Give the sidebar's top row its buttons with the toolbar on, at the stripped row's height. Verify with `SidebarTopTests`: shown, revealed and in a split, at 164 pt and wider, and that nothing below the row moves.
- [x] 3.6 Add the bar's menu, and anchor page info, the Site Control Center and Chromium's bubbles to the bar. Verify with a unit test of `AnchorResolver` for the new kind and for the sidebar's controls with the toolbar off.
- [x] 3.8 Edit the URL in the bar with its own suggestions (D10). Verify with `DeveloperAddressTests`, `CommandBarPanelTests` for the shared rows, and the runtime launch of 5.2.
- [x] 3.7 Run `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh` with the toolbar and split states, and compare the bar with `docs/reference/pictures/developer-mode.jpg`, in Light and Dark Mode. Verify that the walk reports no layout fault and that regular pages look as before.

## 4. Tab rows

- [x] 4.1 Show the host and port under the title on developer mode rows (D8), in Today, pinned and in folders, with VoiceOver reading it. Verify with `TabListRowTests`: an open tab, a pinned tab that isn't open, Back to Pinned URL, and an unchanged row height.
- [x] 4.2 Add the dashed outline to the active row, giving way to the shared tab's ring. Verify with `TabListRowTests` for which row has it, and by eye beside the reference picture.
- [x] 4.3 Run `TabListPerformanceTests`. Verify that they pass, or keep the local answers by URL as the design says.

## 5. The whole app

- [ ] 5.1 Have the runtime harness turn developer mode off for `127.0.0.1` and `localhost` (D9). Verify that `build-for-testing` passes and that `NativeWindowTests`' toolbar test passes locally.
- [ ] 5.2 Add developer mode to an existing runtime launch: a local page shows the bar by default, Network opens DevTools on its Network panel and closes it, and Ctrl+D turns the mode off. Verify that it passes locally with the published engine.
- [x] 5.3 Sync the string catalog. Verify with `scripts/check-localization.sh`.
- [x] 5.4 Update the docs: `docs/product.md` for the split's navigation, the hidden sidebar's, page info behind "i" and the site rather than the host; `docs/native-window.md` for the policy and the runtime suite's setting; and a Changie fragment (`New`). Verify that their links resolve.
- [x] 5.5 Sync the delta specs into `openspec/specs/`. Verify with `openspec validate --specs --strict`.

## Workflow follow-up

- Delete this change's folder once its specs are synced, before the pull request, rather than archiving it (`docs/CONTRIBUTING.md`).
- Open one pull request with the whole change: `feat(native): add a developer mode for local pages and chosen sites`.
