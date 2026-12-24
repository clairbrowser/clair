# Tasks

## 1. Engine

- [x] 1.1 `ClairBrowserWindow::ClearToday()` and `-[ClairBrowser clearToday]`, in place of `clair::ClearToday()` and `-[ClairHost clearTodayInSpace:]`
- [ ] 1.2 Build the branch's engine

## 2. ClairUI

- [x] 2.1 The controller and the Tabs menu: Clear in incognito windows, not in guest ones
- [x] 2.2 Clear beside the incognito badge, following the sidebar's hover and the window's tabs
- [x] 2.3 Unit tests: the rule against the fakes, the menu's state, the badge's layout and observation

## 3. Checks

- [x] 3.1 The runtime test: the focused tab stays, then closes alone; an incognito window's only tab
- [ ] 3.2 Run the runtime test and the probe against the branch's engine
- [ ] 3.3 Sync the specs, the reference notes and the product decisions; delete the change
