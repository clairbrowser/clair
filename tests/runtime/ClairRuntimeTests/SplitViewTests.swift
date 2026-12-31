// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// The split rows' labels, each "leading, trailing", from one snapshot.
  var splitRows: [String] { titles(of: "clair.splitRow") }

  func splitRow(_ label: String) -> XCUIElement {
    nativeWindow.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'clair.splitRow' AND label == %@", label)).firstMatch
  }

  func waitForSplitRows(_ seconds: TimeInterval = 15, _ condition: @escaping ([String]) -> Bool) async -> Bool {
    await Harness.wait(for: seconds) { condition(self.splitRows) }
  }

  var viewMenu: XCUIElement { ui.menuBars.menuBarItems["View"] }

  /// Chooses an item of the View menu.
  func chooseViewItem(_ title: String) throws {
    try require(viewMenu.appears(within: 30), "The menu bar has no View menu")
    viewMenu.click()
    let item = viewMenu.menuItems[title]
    try require(item.appears(within: 5), "The View menu has no \(title)")
    try choose(item)
  }

  /// Chooses `title` in Tabs › Split with Tab ›.
  func splitWithTabFromMenuBar(_ title: String) throws {
    let submenu = try tabMenuItem("Split with Tab")
    try require(submenu.isEnabled, "Tabs › Split with Tab is off")
    submenu.hover()
    let item = submenu.menuItems[title]
    try require(item.appears(within: 5), "Tabs › Split with Tab has no \(title)")
    try choose(item)
  }

  /// Chooses `title` in a row's Split with Tab › menu: the context menu's,
  /// not the Tabs menu's item of the same title.
  func splitWithTab(_ title: String, inMenuOf row: XCUIElement) throws {
    row.rightClick()
    let found = visibleMenuItem("Split with Tab")
    try require(found != nil, "The row's menu has no Split with Tab")
    guard let submenu = found else { return }
    submenu.hover()
    let item = submenu.menuItems[title]
    try require(item.appears(within: 5), "Split with Tab has no \(title)")
    try choose(item)
  }

  /// Drags from `start` to `end` as a person does, with XCUITest's held
  /// click and drag, at a hand's speed, holding a moment before letting go.
  /// macOS takes it as the mouse's own events, and the runner needs no
  /// permission to post events for it, so it runs on a hosted runner too;
  /// XCUITest's `press(forDuration:thenDragTo:)` reaches Clair with no events
  /// at all.
  func heldDrag(from start: XCUICoordinate, to end: XCUICoordinate) {
    start.click(forDuration: 0.4, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.6)
  }

  /// Waits until the split's pane `index` is the focused one: its header has
  /// the split button, and the other's doesn't.
  func waitForFocusedPane(_ index: Int) async -> Bool {
    await Harness.wait(for: 15) {
      [0, 1].allSatisfy { pane in
        self.element("clair.splitButton", in: self.element("clair.paneToolbar.\(pane)")).exists == (pane == index)
      }
    }
  }

  /// How many pages are open.
  func pageCount() async throws -> Int {
    try await pageTargets().count
  }

  /// How many open pages' URLs end with `suffix`.
  func pageCount(endingWith suffix: String) async throws -> Int {
    try await pageTargets().filter { $0.url.hasSuffix(suffix) }.count
  }

  /// The named split rows' labels.
  var namedSplitRows: [String] { titles(of: "clair.namedSplitRow") }

  /// The Today rows' labels in the list's order, a tab's and a split's.
  var todayRows: [String] {
    guard let window = try? nativeWindow.snapshot() else { return [] }
    var labels: [String] = []
    func collect(_ element: any XCUIElementSnapshot) {
      if ["clair.tabRow", "clair.splitRow"].contains(element.identifier) {
        labels.append(element.label)
      }
      element.children.forEach(collect)
    }
    collect(window)
    return labels
  }

  /// Chooses `item` in the submenu `title` of `row`'s context menu.
  func choose(_ item: String, inSubmenu title: String, ofMenuOf row: XCUIElement) throws {
    row.rightClick()
    let found = visibleMenuItem(title)
    try require(found != nil, "The menu has no \(title)")
    guard let submenu = found else { return }
    submenu.hover()
    let entry = submenu.menuItems[item]
    try require(entry.appears(within: 5), "\(title) has no \(item)")
    try choose(entry)
  }
}

extension DevToolsSession {
  /// Option+clicks the element with `id` (CDP's modifier bit 1 is Alt).
  func optionClick(_ id: String) async throws {
    try await click(id, modifiers: 1)
  }

  /// Right-clicks the element with `id`, which opens the page's context menu.
  func rightClick(_ id: String) async throws {
    let center =
      try await evaluate(
        "(() => { const r = document.getElementById('\(id)').getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()"
      ) as? [Double] ?? [0, 0]
    for type in ["mousePressed", "mouseReleased"] {
      try await send(
        "Input.dispatchMouseEvent",
        ["type": type, "x": center[0], "y": center[1], "button": "right", "clickCount": 1])
    }
  }

  /// Whether the page has the keyboard.
  func isFocused() async throws -> Bool {
    try await evaluate("document.hasFocus()") as? Bool ?? false
  }
}

/// Split view: two tabs side by side as one row, made from the menus and
/// Option+click, focused, rearranged, closed, pinned and restored.
@MainActor
final class SplitViewTests: NativeWindowTestCase {
  static let links = "Clair split links"

  /// Starts Clair with Counter a, then the page of links, which is active.
  func startWithLinks() async throws -> (Browser, DevToolsSession, DevToolsSession) {
    let browser = try await startBrowser()
    let counter = try await browser.open(url("counter.html?a"))
    let links = try await browser.open(url("split.html"))
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
    let active = await browser.waitForActiveRow(Self.links)
    try require(active, "The page of links isn't active: \(browser.activeRow ?? "none")")
    return (browser, links, counter)
  }

  /// A Today tab's row dragged onto the page's trailing half makes a split
  /// of the page and the tab, the tab trailing (split-view, "Dragging a tab
  /// onto the page"). A third tab's row dragged onto a pane of the split on
  /// screen takes that pane: the press opens nothing (sidebar, "Opening on
  /// the release"), so the split is still there. Dropped on the middle of
  /// another tab's row, in the sidebar's trailing half, a tab makes a split
  /// of the two there, itself trailing; and on a pinned tab's, a pinned split
  /// in that tab's place, with its page, which the engine makes, or refuses
  /// for a tab it can't pin, whose drop leaves the pinned tab. With
  /// XCUITest's own drag, so it runs where the runner may not post events.
  ///
  /// Dragging the selected row onto the page is PageDragTests', a row let go
  /// in its own place TabListCellTests' and testPinnedSplits', and a reorder
  /// TabListTests'.
  func testDraggingARowOntoThePageAndOntoRows() async throws {
    executionTimeAllowance = 240
    let browser = try await startBrowser()
    var pages: [DevToolsSession] = []
    for name in ["c", "a", "b"] {
      pages.append(try await browser.open(url("counter.html?\(name)")))
    }
    defer { pages.forEach { $0.close() } }
    browser.ui.activate()
    let names = ["Counter a", "Counter b", "Counter c"]
    let listed = await browser.waitForTabs { titles in names.allSatisfy(titles.contains) }
    try require(listed, "The counters didn't open: \(browser.tabTitles)")
    let shown = await browser.waitForActiveRow("Counter b")
    try require(shown, "Counter b isn't shown: \(browser.activeRow ?? "none")")
    func middle(ofRow title: String) throws -> XCUICoordinate {
      try XCTUnwrap(browser.tabRow(title), "There's no row \(title)")
        .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    // A row that isn't selected, onto the page.
    browser.heldDrag(
      from: try middle(ofRow: "Counter a"),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    var split = await browser.waitForSplitRows { $0 == ["Counter b, Counter a"] }
    try require(split, "Dropping a row that isn't selected made no split, it trailing: \(browser.splitRows)")
    XCTAssertTrue(
      browser.element("clair.pane.1").appears(within: 10), "Dropping a row on the page shows no second pane")

    // Another tab's row onto the trailing pane: the split stays on the page
    // under the drag, and the tab takes that pane.
    browser.heldDrag(
      from: try middle(ofRow: "Counter c"),
      to: browser.element("clair.pane.1").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
    split = await browser.waitForSplitRows { $0 == ["Counter b, Counter c"] }
    try require(split, "Dropping a row on the trailing pane didn't put its tab there: \(browser.splitRows)")
    XCTAssertEqual(
      browser.todayRows, ["Counter b, Counter c", "Counter a"], "The tab replaced has no row below the split's")

    // The middle of a row, in the trailing half: a split, where the row was,
    // though the dropped tab is listed first.
    pages.append(try await browser.open(url("counter.html?d")))
    let above = await Harness.wait(for: 15) {
      browser.todayRows == ["Counter d", "Counter b, Counter c", "Counter a"]
    }
    try require(above, "Counter d didn't open first: \(browser.todayRows)")
    browser.heldDrag(
      from: try middle(ofRow: "Counter d"),
      to: try XCTUnwrap(browser.tabRow("Counter a")).coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    let onRow = await Harness.wait(for: 15) {
      browser.todayRows == ["Counter b, Counter c", "Counter a, Counter d"]
    }
    XCTAssertTrue(onRow, "The drop made no split of A and D, D trailing, where A was: \(browser.todayRows)")
    let focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "The dropped tab's pane isn't the focused one, or not alone")

    // Counter e, pinned, then a blank tab and the tab "f" on the middle of its
    // row.
    let e = try await browser.open(url("counter.html?e"))
    pages.append(e)
    let active = await browser.waitForActiveRow("Counter e")
    try require(active, "Counter e isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["Counter e"] }
    try require(pinned, "Cmd+D didn't pin Counter e: \(browser.pinTitles)")
    let rows = browser.splitRows.count
    let blank = try await browser.open("about:blank")
    defer { blank.close() }
    let blankOpened = await browser.waitForTabs { $0.contains("about:blank") }
    try require(blankOpened, "The blank tab didn't open: \(browser.tabTitles)")
    let onPin = CGVector(dx: 0.2, dy: 0.5)
    browser.heldDrag(
      from: try middle(ofRow: "about:blank"), to: browser.pinRow("Counter e").coordinate(withNormalizedOffset: onPin))
    let refused = await browser.waitForSplitRows { $0.count == rows + 1 }
    XCTAssertTrue(refused, "The blank tab made no Today split: \(browser.splitRows)")
    XCTAssertEqual(browser.pinnedSection, ["Counter e"], "A split the engine can't pin took the pinned tab away")
    let f = try await browser.open(url("counter.html?f"))
    pages.append(f)
    let opened = await browser.waitForTabs { $0.contains("Counter f") }
    try require(opened, "Counter f didn't open: \(browser.tabTitles)")
    let before = try await browser.pageCount()
    browser.heldDrag(
      from: try middle(ofRow: "Counter f"), to: browser.pinRow("Counter e").coordinate(withNormalizedOffset: onPin))
    let pinnedSplit = await browser.waitForPinnedSection { $0 == ["Counter f, Counter e"] }
    XCTAssertTrue(pinnedSplit, "The drop made no pinned split of F and E: \(browser.pinnedSection)")
    let unlisted = await browser.waitForTabs { !$0.contains("Counter f") }
    XCTAssertTrue(unlisted, "Counter f is still a Today tab: \(browser.tabTitles)")
    let after = try await browser.pageCount()
    XCTAssertEqual(after, before, "The pinned tab's page was opened again or closed")
    let bothShown = await Harness.wait(for: 10) {
      let states = [try await browser.visibility(of: e), try await browser.visibility(of: f)]
      return states == ["visible", "visible"]
    }
    XCTAssertTrue(bothShown, "The window doesn't show both pages of the pinned split")
  }

  /// A split's new pane (split-view spec, "Splitting with a new tab"): it opens
  /// on a new tab page, which alone shows the logo and the shortcuts, with the
  /// command bar, and is a tab beside the split one. Esc closes the pane with
  /// the command bar; so does selecting another tab; and a page chosen loads in
  /// place of the new tab page, so the pane can't go back, while Cmd+L on that
  /// tab then adds to its history as anywhere.
  ///
  /// A runtime test for the engine: it makes the pane's tab, closes it, and
  /// writes its history.
  func testTheNewPaneGoesWithItsCommandBar() async throws {
    let (browser, news) = try await startWithPage("counter.html?news")
    let mail = try await browser.open(url("counter.html?mail"))
    defer {
      news.close()
      mail.close()
    }
    _ = await browser.waitForActiveRow("Counter mail")
    browser.tabRow("Counter news")?.click()
    _ = await browser.waitForActiveRow("Counter news")
    let rows = browser.tabTitles
    let commandBar = browser.element("clair.commandBarField")

    func addSplitView(_ when: String) async throws {
      browser.ui.typeKey("=", modifierFlags: [.control, .shift])
      let split = await browser.waitForSplitRows { $0 == ["Counter news, New Tab"] }
      try require(split, "Add Split View made no split \(when): \(browser.splitRows)")
      try require(commandBar.takesKeyboard(within: 10), "The new pane opened no command bar \(when)")
    }
    func assertNoSplit(_ active: String, _ when: String) async {
      let alone = await Harness.wait(for: 15) { browser.splitRows.isEmpty && browser.tabTitles == rows }
      XCTAssertTrue(alone, "The new pane stayed \(when): \(browser.splitRows), \(browser.tabTitles)")
      let shown = await browser.waitForActiveRow(active)
      XCTAssertTrue(shown, "The window shows \(browser.activeRow ?? "none") \(when)")
      XCTAssertFalse(commandBar.exists, "The command bar stayed open \(when)")
      let pages = try? await browser.newTabPageCount()
      XCTAssertEqual(pages, 0, "The new pane's page stayed open \(when)")
    }

    try await addSplitView("at first")
    let view = { (pane: String) in browser.element("new-tab-page", in: browser.element(pane)) }
    XCTAssertTrue(view("clair.pane.1").appears(within: 10), "The trailing pane shows no new tab page view")
    XCTAssertFalse(view("clair.pane.0").exists, "The leading pane, on a visited page, shows the view")
    browser.ui.typeKey(.escape, modifierFlags: [])
    await assertNoSplit("Counter news", "after Esc")

    try await addSplitView("the second time")
    browser.tabRow("Counter mail")?.click()
    await assertNoSplit("Counter mail", "after selecting another tab")

    browser.tabRow("Counter news")?.click()
    _ = await browser.waitForActiveRow("Counter news")
    try await addSplitView("the third time")
    commandBar.paste(url("counter.html?chosen"))
    commandBar.typeText("\n")
    let loaded = await browser.waitForSplitRows { $0 == ["Counter news, Counter chosen"] }
    try require(loaded, "The page chosen didn't load in the new pane: \(browser.splitRows)")
    let chosen = try await browser.session(endingWith: "?chosen")
    defer { chosen.close() }
    let length = try await chosen.evaluate("history.length") as? Double
    XCTAssertEqual(length, 1, "The new tab page stayed in the pane's history")
    let back = browser.element("clair.back", in: browser.element("clair.pane.1"))
    XCTAssertTrue(back.appears(within: 5), "The focused pane has no back button")
    XCTAssertFalse(back.isEnabled, "The new pane goes back to its new tab page")

    // Cmd+L on it adds to its history.
    browser.ui.typeKey("l", modifierFlags: .command)
    try require(commandBar.takesKeyboard(within: 10), "Cmd+L didn't open the command bar")
    commandBar.paste(url("counter.html?second"))
    commandBar.typeText("\n")
    let second = await browser.waitForSplitRows { $0 == ["Counter news, Counter second"] }
    try require(second, "Cmd+L didn't load the page in the pane: \(browser.splitRows)")
    let enabled = await Harness.wait(for: 10) { back.isEnabled }
    XCTAssertTrue(enabled, "Cmd+L's page replaced the one before it")
  }

  /// A split from a row's menu: both pages visible, one row, focus by click,
  /// Move Right, "Cannot Add New Pane", Ctrl+Tab and Separate Tabs. Then a
  /// pane of the shown split whose page closes itself (window.close()): the
  /// other pane shows by itself, in the same Space (spaces spec, "A pane of
  /// the shown split"). Cmd+W on a pane is testOptionClickAndTheContextMenu's.
  func testMakingAndRearrangingASplit() async throws {
    executionTimeAllowance = 300
    let (browser, links, counter) = try await startWithLinks()
    let closing = try await browser.openAlone(url("close-self.html?T"))
    defer {
      links.close()
      counter.close()
      closing.close()
    }
    let opened = await browser.waitForActiveRow("Close T")
    try require(opened, "The page that closes itself isn't active: \(browser.activeRow ?? "none")")
    browser.tabRow(Self.links)?.click()
    _ = await browser.waitForActiveRow(Self.links)

    // Split with Tab › from the row's menu: the chosen tab trails, focused.
    try browser.splitWithTab("Counter a", inMenuOf: try XCTUnwrap(browser.tabRow(Self.links)))
    let split = "\(Self.links), Counter a"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split row: \(browser.splitRows)")
    XCTAssertFalse(browser.tabTitles.contains(Self.links), "The split's tab kept a row of its own")
    XCTAssertTrue(browser.element("clair.pane.0").exists && browser.element("clair.pane.1").exists, "No two panes")
    XCTAssertTrue(browser.element("clair.splitDivider").exists, "The split shows no divider")
    let linksVisibility = try await browser.visibility(of: links)
    let counterVisibility = try await browser.visibility(of: counter)
    XCTAssertEqual(linksVisibility, "visible", "The leading pane's page isn't visible")
    XCTAssertEqual(counterVisibility, "visible", "The trailing pane's page isn't visible")

    // A click in the other pane focuses it.
    browser.element("clair.pane.0").click()
    let focused = await Harness.wait(for: 10) { try await links.isFocused() }
    XCTAssertTrue(focused, "A click in the leading pane didn't focus it")

    // Move Right from the leading pane's split button swaps the panes.
    let header = browser.element("clair.paneToolbar.0")
    let button = browser.element("clair.splitButton", in: header)
    try require(button.appears(within: 5), "The focused pane's header has no split button")
    button.click()
    let moveLeft = browser.visibleMenuItem("Move Left")
    try require(moveLeft != nil, "The pane's split menu has no Move Left")
    XCTAssertFalse(moveLeft?.isEnabled ?? true, "Move Left is on in the leading pane")
    let moveRight = browser.visibleMenuItem("Move Right")
    try require(moveRight != nil, "The pane's split menu has no Move Right")
    moveRight?.click()
    let swapped = await browser.waitForSplitRows { $0 == ["Counter a, \(Self.links)"] }
    XCTAssertTrue(swapped, "Move Right didn't swap the panes: \(browser.splitRows)")

    // Add Split View while split: a toast, and no third pane.
    let pages = try await browser.pageCount()
    browser.ui.typeKey("=", modifierFlags: [.control, .shift])
    let toast = browser.element("clair.toast")
    XCTAssertTrue(toast.appears(within: 5), "Add Split View showed no toast while split")
    XCTAssertEqual(toast.value as? String, "Cannot Add New Pane")
    let pagesAfter = try await browser.pageCount()
    XCTAssertEqual(pagesAfter, pages, "Add Split View opened a page while split")

    // Ctrl+Tab leaves the split for the tab shown before it, both pages
    // hidden, and Ctrl+Tab again comes back to it in one stop, both visible
    // (split-view, "Tab commands treat a split as one row").
    browser.ui.typeKey(.tab, modifierFlags: .control)
    let left = await Harness.wait(for: 15) {
      let leading = try await browser.visibility(of: links)
      let trailing = try await browser.visibility(of: counter)
      return leading == "hidden" && trailing == "hidden"
    }
    XCTAssertTrue(left, "Ctrl+Tab didn't leave the split, or left a pane visible")
    browser.ui.typeKey(.tab, modifierFlags: .control)
    let back = await Harness.wait(for: 15) {
      let leading = try await browser.visibility(of: links)
      let trailing = try await browser.visibility(of: counter)
      return leading == "visible" && trailing == "visible"
    }
    XCTAssertTrue(back, "Ctrl+Tab didn't come back to the split in one stop")

    // Separate Tabs from the View menu: two rows in pane order.
    try browser.chooseViewItem("Separate Tabs")
    let separated = await browser.waitForSplitRows { $0.isEmpty }
    XCTAssertTrue(separated, "Separate Tabs left a split row")
    let rows = await browser.waitForTabs {
      guard let a = $0.firstIndex(of: "Counter a"), let l = $0.firstIndex(of: Self.links) else { return false }
      return l == a + 1
    }
    XCTAssertTrue(rows, "Separate Tabs didn't leave both rows in pane order: \(browser.tabTitles)")

    // A pane whose page closes itself.
    let space = browser.spaceName
    try browser.splitWithTab("Counter a", inMenuOf: try XCTUnwrap(browser.tabRow("Close T")))
    let closingSplit = "Close T, Counter a"
    let madeAgain = await browser.waitForSplitRows { $0 == [closingSplit] }
    try require(madeAgain, "Split with Tab made no split of the page that closes itself: \(browser.splitRows)")
    let others = browser.tabTitles
    try await closing.click("close")
    let ended = await browser.waitForSplitRows { $0.isEmpty }
    XCTAssertTrue(ended, "The split stayed after its page closed itself: \(browser.splitRows)")
    let alone = await browser.waitForActiveRow("Counter a")
    XCTAssertTrue(alone, "The other pane isn't the active row: \(browser.activeRow ?? "none")")
    let shown = try await browser.visibility(of: counter)
    XCTAssertEqual(shown, "visible", "The other pane's page isn't shown")
    XCTAssertFalse(browser.element("clair.pane.1").exists, "The window still shows two panes")
    XCTAssertEqual(browser.spaceName, space, "The pane's close left the Space")
    let remaining = browser.tabTitles
    XCTAssertEqual(remaining.filter { $0 != "Counter a" }, others, "The pane's close changed the other rows: \(remaining)")
    XCTAssertEqual(remaining.filter { $0 == "Counter a" }.count, 1, "The other pane has no row of its own: \(remaining)")
  }

  /// Option+click: on a single page it splits with the link; in a split it
  /// loads in the other pane, with Back; from a pinned tab it splits instead
  /// of a Peek; inside a Peek it closes the Peek and splits its tab, as the
  /// Peek's Open in Split View does with its own page, which a Peek in a split
  /// doesn't offer; the context menu's Open Link in Split View does the same.
  /// None downloads. Between them, Cmd+W and Close Split Pane close the
  /// focused pane only.
  func testOptionClickAndTheContextMenu() async throws {
    executionTimeAllowance = 240
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    /// Close Split Pane (Ctrl+Shift+-) on the trailing pane, whose page's URL
    /// ends with `suffix`: the leading page shows alone.
    func closeTrailingPane(_ suffix: String) async throws {
      let trailing = await browser.waitForFocusedPane(1)
      try require(trailing, "The pane of \(suffix) isn't the focused one")
      browser.ui.typeKey("-", modifierFlags: [.control, .shift])
      let closed = await browser.waitForTarget(suffix, open: false)
      try require(closed, "Close Split Pane didn't close \(suffix)")
      let alone = await browser.waitForSplitRows { $0.isEmpty }
      try require(alone, "Close Split Pane on \(suffix) left the split: \(browser.splitRows)")
    }
    let downloads = FileManager.default.temporaryDirectory.appending(path: "clair-split-downloads-\(UUID())")
    let allow = try await browser.allowDownloads(to: downloads)
    defer { allow.close() }

    // A single page: the link opens beside it, trailing and focused.
    var pages = try await browser.pageCount()
    try await links.optionClick("same")
    let opened = await browser.waitForTarget("?split-same")
    try require(opened, "Option+click opened nothing")
    let made = await browser.waitForSplitRows { $0 == ["\(Self.links), Counter split-same"] }
    try require(made, "Option+click made no split: \(browser.splitRows)")
    var pagesAfter = try await browser.pageCount()
    XCTAssertEqual(pagesAfter, pages + 1, "Option+click opened more than one page")

    // In a split: the other pane navigates, no tab opens, and Back returns.
    pages = pagesAfter
    try await links.optionClick("second")
    let loaded = await browser.waitForTarget("?split-second")
    XCTAssertTrue(loaded, "Option+click in a split didn't load the link")
    let gone = await browser.waitForTarget("?split-same", open: false)
    XCTAssertTrue(gone, "Option+click in a split didn't load in the other pane")
    pagesAfter = try await browser.pageCount()
    XCTAssertEqual(pagesAfter, pages, "Option+click in a split opened a tab")
    let partner = try await browser.session(endingWith: "?split-second")
    _ = try await partner.evaluate("history.back(); 1")
    let returned = await browser.waitForTarget("?split-same")
    XCTAssertTrue(returned, "Back in the other pane didn't return")
    partner.close()

    // Cmd+W closes the focused pane, the one that took the link, only.
    let otherFocused = await browser.waitForFocusedPane(1)
    try require(otherFocused, "Option+click in a split didn't focus the other pane")
    browser.ui.typeKey("w", modifierFlags: .command)
    let paneClosed = await browser.waitForTarget("?split-same", open: false)
    XCTAssertTrue(paneClosed, "Cmd+W didn't close the focused pane")
    let kept = await browser.waitForActiveRow(Self.links)
    try require(kept, "The other pane didn't show alone, active: \(browser.activeRow ?? "none")")
    XCTAssertTrue(browser.splitRows.isEmpty, "Closing a pane left a split row: \(browser.splitRows)")

    // From the context menu, on a single page.
    try await links.rightClick("other")
    let item = browser.ui.menuItems["Open Link in Split View"]
    try require(item.appears(within: 10), "The link's context menu has no Open Link in Split View")
    try browser.choose(item)
    let fromMenu = await browser.waitForTarget("?split-other")
    XCTAssertTrue(fromMenu, "Open Link in Split View opened nothing")
    let menuSplit = await browser.waitForSplitRows { $0 == ["\(Self.links), Clair Peek target"] }
    try require(menuSplit, "Open Link in Split View made no split: \(browser.splitRows)")
    try await closeTrailingPane("?split-other")

    // Inside a Peek, Option+click closes it and opens the link beside its
    // tab's page, once its page has agreed to be left.
    let peekTarget = try await browser.open(url("peek.html"))
    defer { peekTarget.close() }
    _ = await browser.waitForActiveRow("Clair Peek links")
    try await peekTarget.shiftClick("plain")
    try require(browser.peek.appears(within: 15), "Shift+click showed no Peek")
    let inPeek = try await browser.session(endingWith: "?plain")
    _ = try await inPeek.evaluate(
      """
      document.body.insertAdjacentHTML('beforeend', '<a id="go" href="/pages/counter.html?in-peek">go</a>');
      window.guard = true;
      addEventListener('beforeunload', (event) => { if (window.guard) event.preventDefault(); });
      1
      """)
    try await inPeek.optionClick("go")
    let stay = browser.ui.buttons["Cancel"]
    try require(stay.appears(within: 15), "Option+click in the Peek didn't ask about its page")
    XCTAssertTrue(browser.splitRows.isEmpty, "Option+click made a split before the Peek's page was left")
    stay.click()
    _ = try await inPeek.evaluate("window.guard = false; 1")
    XCTAssertTrue(browser.peek.appears(within: 10), "Staying on the Peek's page lost the Peek")
    XCTAssertTrue(browser.splitRows.isEmpty, "Staying on the Peek's page made a split")
    try await inPeek.optionClick("go")
    let peekSplit = await browser.waitForSplitRows { $0 == ["Clair Peek links, Counter in-peek"] }
    XCTAssertTrue(peekSplit, "Option+click inside a Peek didn't split its tab: \(browser.splitRows)")
    let peekClosed = await browser.waitForTarget("?plain", open: false)
    XCTAssertTrue(peekClosed, "Option+click inside a Peek left it open")
    XCTAssertFalse(browser.peek.exists, "Option+click inside a Peek still shows it")
    inPeek.close()

    // A Peek from a pane: no Open in Split View. A click in the other pane,
    // beside the Peek centred over both, closes it.
    // Below the page's links, one of which is at the pane's middle.
    browser.element("clair.pane.0").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).click()
    let leading = await browser.waitForFocusedPane(0)
    try require(leading, "A click in the leading pane didn't focus it")
    try await peekTarget.shiftClick("blank")
    try require(browser.peek.appears(within: 15), "Shift+click in a pane showed no Peek")
    XCTAssertFalse(browser.element("clair.peekSplit").exists, "A Peek in a split offers Open in Split View")
    browser.element("clair.pane.1").coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).click()
    let clickedAway = await browser.waitForTarget("?blank", open: false)
    XCTAssertTrue(clickedAway, "A click in the other pane didn't close the Peek")
    browser.element("clair.pane.1").click()
    try await closeTrailingPane("?in-peek")

    // Over a page that isn't split, the Peek's button puts its page beside it.
    try await peekTarget.shiftClick("plain")
    try require(browser.peek.appears(within: 15), "Shift+click showed no Peek once the split was gone")
    let button = browser.element("clair.peekSplit")
    try require(button.appears(within: 5), "The Peek has no Open in Split View")
    button.click()
    let buttonSplit = await browser.waitForSplitRows { $0 == ["Clair Peek links, Clair Peek target"] }
    try require(buttonSplit, "Open in Split View made no split: \(browser.splitRows)")
    XCTAssertFalse(browser.peek.exists, "The Peek stayed after Open in Split View")
    let peekPage = try await browser.session(endingWith: "?plain")
    defer { peekPage.close() }
    let visible = try await browser.visibility(of: peekPage)
    XCTAssertEqual(visible, "visible", "The Peek's page isn't visible in its pane")

    // From a pinned tab, a link to another site splits rather than Peeks.
    let pins = try await browser.open(url("pins.html"))
    defer { pins.close() }
    _ = await browser.waitForActiveRow("Clair pins page")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["Clair pins page"] }
    try require(pinned, "Cmd+D didn't pin the page")
    try await pins.optionClick("other")
    let fromPin = await browser.waitForTarget("?other")
    XCTAssertTrue(fromPin, "Option+click on the pinned tab opened nothing")
    XCTAssertFalse(browser.peek.exists, "Option+click on the pinned tab opened a Peek")
    let pinSplit = await browser.waitForSplitRows { $0.contains("Clair pins page, Clair Peek target") }
    XCTAssertTrue(pinSplit, "Option+click on the pinned tab made no split: \(browser.splitRows)")

    // Nothing downloaded.
    let files = (try? FileManager.default.contentsOfDirectory(atPath: downloads.path)) ?? []
    XCTAssertTrue(files.isEmpty, "Option+click downloaded \(files)")
  }

  /// Bug: a split came back with either pane focused, so a Peek over the
  /// other one stayed hidden. It comes back with the pane focused last, and
  /// its Peek, from either pane; and once the Peek is closed, that pane's page
  /// has the keyboard.
  func testASplitComesBackWithItsFocusedPaneAndPeek() async throws {
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    try await links.optionClick("other")
    let split = "\(Self.links), Clair Peek target"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click made no split: \(browser.splitRows)")
    let target = try await browser.session(endingWith: "?split-other")
    defer { target.close() }
    _ = try await target.evaluate(
      "document.body.insertAdjacentHTML('beforeend', '<a id=\"go\" href=\"/pages/counter.html?from-target\">go</a>'); 1")

    func leaveAndComeBack() async throws {
      browser.tabRow("Counter a")?.click()
      let left = await browser.waitForActiveRow("Counter a")
      try require(left, "Counter a didn't show")
      browser.splitRow(split).click()
      try require(
        browser.element("clair.pane.1").appears(within: 10), "The split didn't come back")
    }
    for (index, page, link, suffix) in [
      (0, links, "second", "?split-second"), (1, target, "go", "?from-target"),
    ] {
      browser.element("clair.pane.\(index)").click()
      let focused = await Harness.wait(for: 10) { (try? await page.isFocused()) == true }
      try require(focused, "A click didn't focus pane \(index)")
      try await page.shiftClick(link)
      let opened = await browser.waitForTarget(suffix)
      try require(opened && browser.peek.appears(within: 15), "Pane \(index) showed no Peek")
      try await leaveAndComeBack()
      XCTAssertTrue(browser.peek.appears(within: 10), "Pane \(index)'s Peek didn't come back")
      browser.ui.typeKey(.escape, modifierFlags: [])
      let closed = await browser.waitForTarget(suffix, open: false)
      try require(closed, "Esc didn't close pane \(index)'s Peek")
      let pane = await browser.waitForFocusedPane(index)
      XCTAssertTrue(pane, "The split came back without pane \(index) focused")
      let again = await Harness.wait(for: 10) { (try? await page.isFocused()) == true }
      XCTAssertTrue(again, "Pane \(index)'s page has no keyboard once its Peek is closed")
    }
  }

  /// A chip's × closes its page only; a split survives a relaunch with its
  /// ratio, and the last window's close, reopened with Cmd+Shift+T, as one
  /// row. testPinnedSplits reopens a Today split from the Dock.
  func testASplitComesBack() async throws {
    try Harness.setRestoreWindows(true)
    let (browser, links, counter) = try await startWithLinks()
    try await links.optionClick("same")
    let split = "\(Self.links), Counter split-same"
    var made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click made no split")
    links.close()
    counter.close()

    // Hovering the row shows a × on each chip; one closes its page only,
    // and the other shows alone.
    browser.element("clair.splitChip.0", in: browser.splitRow(split)).hover()
    let close = browser.element("clair.splitClose.1", in: browser.splitRow(split))
    try require(close.appears(within: 5), "Hovering the split row shows no × on the other chip")
    XCTAssertTrue(
      browser.element("clair.splitClose.0", in: browser.splitRow(split)).exists,
      "Hovering the split row shows no × on the hovered chip")
    close.click()
    let closed = await browser.waitForTarget("?split-same", open: false)
    XCTAssertTrue(closed, "The chip's × didn't close its page")
    let alone = await browser.waitForSplitRows { $0.isEmpty }
    XCTAssertTrue(alone, "The split row stayed after closing a page: \(browser.splitRows)")
    let linksOpen = await browser.waitForTarget("split.html")
    XCTAssertTrue(linksOpen, "The chip's × closed the other page too")

    // Split again for the rest.
    let again = try await browser.session(endingWith: "split.html")
    try await again.optionClick("same")
    again.close()
    made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click didn't make the split again")

    // A new ratio, from the divider. With XCUITest's own drag, so it runs
    // where the runner may not post events.
    let divider = browser.element("clair.splitDivider")
    try require(divider.appears(within: 10), "The split shows no divider")
    let start = divider.frame
    let middle = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    browser.heldDrag(from: middle, to: middle.withOffset(CGVector(dx: -120, dy: 0)))
    let dragged = await Harness.wait(for: 10) { divider.frame.midX < start.midX - 60 }
    try require(dragged, "Dragging the divider didn't move it: \(start.midX) to \(divider.frame.midX)")
    let moved = divider.frame

    // Relaunching keeps the split and its ratio.
    try await browser.relaunch()
    made = await browser.waitForSplitRows(30) { $0 == [split] }
    XCTAssertTrue(made, "The split didn't come back after a relaunch: \(browser.splitRows)")
    browser.splitRow(split).click()
    let shown = browser.element("clair.splitDivider")
    XCTAssertTrue(shown.appears(within: 15), "The restored split shows no divider")
    XCTAssertEqual(shown.frame.midX, moved.midX, accuracy: 3, "The ratio changed across a relaunch")

    // The last window's close keeps the Today split, which comes back with
    // the window. With another window open, its tabs would move there.
    try await browser.closeLastWindow()
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    for page in ["split.html", "?split-same"] {
      let reopened = await browser.waitForTarget(page, seconds: 30)
      XCTAssertTrue(reopened, "Reopening the window didn't bring \(page) back")
    }
    // As the split: one row, once, and both panes with the divider between
    // them.
    made = await browser.waitForSplitRows(30) { $0 == [split] }
    XCTAssertTrue(made, "The window reopened doesn't list the split once: \(browser.splitRows)")
    browser.splitRow(split).click()
    XCTAssertTrue(
      browser.element("clair.splitDivider").appears(within: 15), "The split reopened shows no divider")
    for pane in 0..<2 {
      XCTAssertTrue(
        browser.element("clair.paneToolbar.\(pane)").appears(within: 10), "The split reopened shows no pane \(pane)")
    }
  }

  /// A pinned split: Cmd+D pins both as one item, closing one pane takes it
  /// out and Restore brings it back, the last window's close leaves it
  /// listed and not open, favoriting and a relaunch keep it, and Separate
  /// Tabs leaves two pins in its place. Closed, it opens with the pane focused
  /// last focused, from its row or its tile, and after a relaunch, which the
  /// engine keeps in Local State. A Today split with a favorite's page
  /// comes back from the last window's close as its Today tab alone.
  func testPinnedSplits() async throws {
    executionTimeAllowance = 420
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    try await links.optionClick("same")
    let split = "\(Self.links), Counter split-same"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click made no split")

    // Cmd+D pins the split as one item.
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await Harness.wait(for: 15) { browser.pinTitles.isEmpty && browser.splitRows == [split] }
    XCTAssertTrue(pinned, "Cmd+D didn't pin the split as one row")
    try await browser.relaunch()

    // After the relaunch: the row is back; Cmd+1, the first row, opens both
    // pages.
    var back = await browser.waitForSplitRows(30) { $0 == [split] }
    try require(back, "The pinned split didn't come back: \(browser.splitRows)")
    browser.ui.typeKey("1", modifierFlags: .command)
    let both = await Harness.wait(for: 20) {
      let leading = try await browser.target(endingWith: "split.html")
      let trailing = try await browser.target(endingWith: "?split-same")
      return leading != nil && trailing != nil
    }
    XCTAssertTrue(both, "Selecting the pinned split didn't open both pages")
    var focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "The relaunch didn't keep the pinned split's trailing pane focused")

    // Cmd+W closes both pages and keeps the pinned split, as its − does, as
    // in Arc.
    browser.element("clair.pane.1").click()
    try await Task.sleep(for: .seconds(1))
    browser.ui.typeKey("w", modifierFlags: .command)
    let bothClosed = await Harness.wait(for: 15) {
      let leading = try await browser.target(endingWith: "split.html")
      let trailing = try await browser.target(endingWith: "?split-same")
      return leading == nil && trailing == nil
    }
    XCTAssertTrue(bothClosed, "Cmd+W didn't close both pages of the pinned split")
    XCTAssertEqual(browser.splitRows, [split], "Cmd+W took the pinned split's row away")
    browser.splitRow(split).click()
    let openAgain = await Harness.wait(for: 20) {
      let leading = try await browser.target(endingWith: "split.html")
      let trailing = try await browser.target(endingWith: "?split-same")
      return leading != nil && trailing != nil
    }
    try require(openAgain, "Selecting the pinned split didn't open its pages again")
    focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "The closed pinned split didn't open with its trailing pane, focused last, focused")

    // Closing one pane with its × takes its pin out; Restore Last Closed Tab
    // brings the split back.
    let paneClose = browser.element("clair.closePane", in: browser.element("clair.paneToolbar.1"))
    browser.element("clair.pane.1").hover()
    try require(paneClose.appears(within: 10), "The trailing pane's header has no ×")
    paneClose.click()
    let out = await Harness.wait(for: 15) { browser.splitRows.isEmpty && browser.pinTitles.count == 1 }
    XCTAssertTrue(out, "Closing a pane didn't leave one pin: \(browser.pinTitles), \(browser.splitRows)")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    back = await browser.waitForSplitRows { $0 == [split] }
    XCTAssertTrue(back, "Restore Last Closed Tab didn't bring the pinned split back: \(browser.splitRows)")

    // The last window's close leaves the open pinned split listed, not open.
    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    back = await browser.waitForSplitRows(60) { $0 == [split] }
    XCTAssertTrue(back, "The pinned split isn't listed after the reopen: \(browser.splitRows)")

    // Move to › Favorites makes one tile, which a relaunch keeps. The pages
    // have had the menus' time to come back open.
    try browser.moveToFavorites(browser.element("clair.splitChip.0"))
    let tile = browser.element("clair.favoriteSplitTile")
    XCTAssertTrue(tile.appears(within: 15), "Move to › Favorites made no split tile")
    for page in ["split.html", "?split-same"] {
      let open = try await browser.target(endingWith: page) != nil
      XCTAssertFalse(open, "The pinned split's page \(page) came back open")
    }
    // Let go in its own place, the tile is clicked: the split, closed since
    // the reopen, shows, the pane focused as the window closed focused.
    browser.heldDrag(
      from: tile.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4)),
      to: tile.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.6)))
    let tileOpened = await browser.waitForTarget("?split-same", seconds: 20)
    XCTAssertTrue(tileOpened, "The favorited split let go in its own place didn't open")
    focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "The favorited split's tile didn't open it with its trailing pane focused")
    // Closed before the relaunch: only its record has the focus.
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTarget("?split-same", open: false)
    XCTAssertTrue(closed, "Cmd+W didn't close the favorited split's pages")
    try await browser.relaunch()
    XCTAssertTrue(browser.element("clair.favoriteSplitTile").appears(within: 30), "The tile didn't come back")
    tile.click()
    focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "After the relaunch, the closed split didn't open with its trailing pane focused")
    let records = try Array(browser.pinRecords().values)
    let splits = records.filter { $0["kind"] as? String == "split" }
    XCTAssertEqual(splits.count, 1, "Local State holds \(splits.count) split records")
    XCTAssertEqual(splits.first?["focus"] as? Int, 1, "The split's record doesn't name its focused pane")
    XCTAssertEqual(
      records.filter { $0["split"] != nil }.count, 2, "Local State's pins don't name their split")

    // Separate Tabs leaves two favorites in its place.
    try browser.chooseOnScreen("Separate Tabs", inMenuOf: browser.element("clair.splitChip.0", in: tile))
    let separated = await browser.waitForFavorites { $0.count == 2 }
    XCTAssertTrue(separated, "Separate Tabs didn't leave two favorites: \(browser.favoriteTitles)")
    XCTAssertFalse(browser.element("clair.favoriteSplitTile").exists, "The split tile stayed")

    // Option+click in the links favorite's page makes a Today split of a
    // copy of it, which comes back from the last window's close as a split,
    // the favorite not open.
    browser.favoriteTile(Self.links).click()
    let favoriteOpen = await browser.waitForTarget("split.html")
    try require(favoriteOpen, "The links favorite didn't open")
    let favorite = try await browser.session(endingWith: "split.html")
    defer { favorite.close() }
    try await favorite.optionClick("second")
    let todaySplit = "\(Self.links), Counter split-second"
    let today = await browser.waitForSplitRows { $0.contains(todaySplit) }
    try require(today, "Option+click in the favorite made no split of a copy: \(browser.splitRows)")
    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    let reopened = await browser.waitForSplitRows(60) { $0.contains(todaySplit) }
    XCTAssertTrue(reopened, "The split of the copy didn't come back: \(browser.splitRows)")
    try await Task.sleep(for: .seconds(2))
    let copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 1, "The favorite's page came back open beside its copy")
  }

  // MARK: Splits hold a copy of a pinned page

  /// A pinned tab's page is never a Today split's pane: Option+click in it
  /// splits a copy, the pinned row isn't selected, and selecting it shows its
  /// page alone; its Split with Tab › splits another copy, in the Today
  /// tab's place. As a favorite, its Peek's Open in Split View, Open Link in
  /// Split View in its page, and its tile dragged onto the page while it's
  /// closed each split a copy too, and it stays with its tile, still closed.
  /// Dragging an open one is SplitTests'.
  func testSplittingAPinnedTabOrFavoriteSplitsACopy() async throws {
    executionTimeAllowance = 300
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == [Self.links] }
    try require(pinned, "Cmd+D didn't pin the page of links: \(browser.pinTitles)")

    // Option+click: a split of a copy and the link, the first Today row.
    try await links.optionClick("same")
    let split = "\(Self.links), Counter split-same"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click in the pinned tab made no split of a copy: \(browser.splitRows)")
    var copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 2, "The pinned tab's page isn't beside its copy")
    XCTAssertTrue(browser.splitRow(split).isSelected, "The split's row isn't selected")
    XCTAssertFalse(browser.pinRow(Self.links).isSelected, "The pinned row is selected with the split's")

    // Selecting the pinned tab shows its page alone.
    browser.pinRow(Self.links).click()
    let alone = await Harness.wait(for: 15) {
      browser.pinRow(Self.links).isSelected && !browser.element("clair.pane.1").exists
    }
    XCTAssertTrue(alone, "Selecting the pinned tab didn't show its page alone")
    XCTAssertFalse(browser.splitRow(split).isSelected, "The split's row stayed selected")
    let visible = try await browser.visibility(of: links)
    XCTAssertEqual(visible, "visible", "The pinned tab's own page isn't shown")

    // Its Split with Tab › Counter a: a copy beside Counter a, in its place.
    let place = try XCTUnwrap(browser.todayRows.firstIndex(of: "Counter a"))
    try browser.splitWithTab("Counter a", inMenuOf: browser.pinRow(Self.links))
    let second = "\(Self.links), Counter a"
    let withTab = await Harness.wait(for: 15) { browser.todayRows.firstIndex(of: second) == place }
    XCTAssertTrue(withTab, "Split with Tab made no split of a copy where Counter a was: \(browser.todayRows)")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 3, "Split with Tab didn't split a copy")
    XCTAssertEqual(browser.pinTitles, [Self.links], "The pinned tab left the pinned section")

    // As a favorite, its Peek's Open in Split View: a copy leads, and the
    // Peek's page trails; the favorite keeps its page, without the Peek.
    try browser.moveToFavorites(browser.pinRow(Self.links))
    let favorited = await browser.waitForFavorites { $0 == [Self.links] }
    try require(favorited, "Move to › Favorites made no favorite: \(browser.favoriteTitles)")
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    try await links.shiftClick("other")
    try require(browser.peek.appears(within: 15), "Shift+click in the favorite showed no Peek")
    let peekButton = browser.element("clair.peekSplit")
    try require(peekButton.appears(within: 5), "The favorite's Peek has no Open in Split View")
    peekButton.click()
    let fromPeek = await browser.waitForSplitRows { $0.contains("\(Self.links), Clair Peek target") }
    XCTAssertTrue(fromPeek, "Open in Split View from the favorite's Peek made no split: \(browser.splitRows)")
    XCTAssertFalse(browser.peek.exists, "The Peek stayed")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 4, "The favorite's page isn't beside the copies")

    // Open Link in Split View in its page: the first Today row.
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    try await links.rightClick("second")
    let item = browser.ui.menuItems["Open Link in Split View"]
    try require(item.appears(within: 10), "The link's context menu has no Open Link in Split View")
    try browser.choose(item)
    let linkSplit = "\(Self.links), Counter split-second"
    let fromMenu = await browser.waitForSplitRows { $0.first == linkSplit }
    XCTAssertTrue(fromMenu, "Open Link in Split View made no split of a copy first: \(browser.splitRows)")
    XCTAssertFalse(browser.favoriteTile(Self.links).isSelected, "The favorite is selected with the split")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 5, "Open Link in Split View put the favorite's own page in the split")

    // Closed, dragged onto the page: a copy at its URL, and it stays closed.
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 15) { try await browser.pageCount(endingWith: "split.html") == 4 }
    try require(closed, "Cmd+W didn't close the favorite's page")
    let single = try await browser.open(url("counter.html?single"))
    defer { single.close() }
    let singleShown = await browser.waitForActiveRow("Counter single")
    try require(singleShown, "Counter single isn't shown: \(browser.activeRow ?? "none")")
    browser.heldDrag(
      from: browser.favoriteTile(Self.links).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    let dropped = await browser.waitForSplitRows { $0.contains("Counter single, \(Self.links)") }
    XCTAssertTrue(dropped, "Dropping the closed favorite made no split of a copy: \(browser.splitRows)")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 5, "Dropping the closed favorite opened its page")
  }

  /// The split row's buttons and its one menu: one × on a Today split that
  /// isn't selected, a page's Copy Link, Rename… from a chip, Duplicate and
  /// Close Split View. Pinned, its Duplicate opens a Today split of copies, and
  /// Move to › Favorites makes a tile, whose Remove Favorite closes both its
  /// pages. What each menu lists is aSplitsMenu in ClairUITests, and the row's
  /// middle-click, which a hosted runner can't post, TabListCellTests'.
  func testTheSplitRowsButtonsAndMenu() async throws {
    executionTimeAllowance = 420
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    let other = try await browser.open(url("counter.html?other"))
    defer { other.close() }
    browser.tabRow(Self.links)?.click()
    _ = await browser.waitForActiveRow(Self.links)
    try browser.splitWithTab("Counter a", inMenuOf: try XCTUnwrap(browser.tabRow(Self.links)))
    let split = "\(Self.links), Counter a"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split: \(browser.splitRows)")

    // Not selected, hovered: one × at the row's end, none on the chips.
    browser.tabRow("Counter other")?.click()
    _ = await browser.waitForActiveRow("Counter other")
    browser.element("clair.splitChip.0", in: browser.splitRow(split)).hover()
    let rowClose = browser.element("clair.splitRowClose", in: browser.splitRow(split))
    XCTAssertTrue(rowClose.appears(within: 5), "A split that isn't selected shows no × under the pointer")
    XCTAssertFalse(
      browser.element("clair.splitClose.0", in: browser.splitRow(split)).exists,
      "A split that isn't selected shows a × on its chip")

    // A page's Copy Link. Its Mute needs a page that plays.
    NSPasteboard.general.clearContents()
    try browser.choose("Copy Link", inSubmenu: "Counter a", ofMenuOf: browser.element("clair.splitChip.0"))
    let copied = await Harness.wait(for: 5) {
      NSPasteboard.general.string(forType: .string)?.hasSuffix("counter.html?a") == true
    }
    XCTAssertTrue(copied, "Counter a › Copy Link didn't copy its URL")

    // Rename… from the trailing chip names the split.
    try browser.choose("Rename…", inMenuOf: browser.element("clair.splitChip.1"))
    let field = browser.element("clair.renameField")
    try require(field.takesKeyboard(within: 5), "Rename… showed no field")
    field.typeText("Reading\r")
    let named = await Harness.wait(for: 10) { browser.namedSplitRows == ["Reading"] }
    try require(named, "Rename… didn't name the split: \(browser.namedSplitRows)")

    /// Waits for `count` splits named Reading and as many of each of its
    /// pages, and no other split.
    func waitForReading(_ count: Int) async -> Bool {
      await Harness.wait(for: 15) {
        let leading = try await browser.pageCount(endingWith: "split.html")
        let trailing = try await browser.pageCount(endingWith: "counter.html?a")
        return leading == count && trailing == count && browser.splitRows.isEmpty
          && browser.namedSplitRows == Array(repeating: "Reading", count: count)
      }
    }
    let row = browser.element("clair.namedSplitRow")

    // Duplicate: a second split of copies below the first, shown, with its
    // name (split-view, "Duplicating a split").
    try browser.choose("Duplicate", inMenuOf: row)
    let duplicated = await waitForReading(2)
    try require(duplicated, "Duplicate made no second split of its name: \(browser.namedSplitRows), \(browser.splitRows)")

    // Close Split View on the first closes both its pages.
    try browser.choose("Close Split View", inMenuOf: row)
    let closed = await waitForReading(1)
    try require(closed, "Close Split View didn't close both pages: \(browser.namedSplitRows)")

    // The copy, pinned: above "New Tab", which Today's rows are below.
    row.click()
    browser.ui.typeKey("d", modifierFlags: .command)
    let newTab = browser.element("clair.newTabRow")
    let pinned = await Harness.wait(for: 15) { row.exists && row.frame.minY < newTab.frame.minY }
    try require(pinned, "Cmd+D didn't pin the split")
    // Duplicate: a Today split of copies, and the pinned split stays.
    try browser.choose("Duplicate", inMenuOf: row)
    let copiedToToday = await waitForReading(2)
    try require(copiedToToday, "Duplicate on the pinned split made no Today split: \(browser.namedSplitRows)")
    XCTAssertLessThan(row.frame.minY, newTab.frame.minY, "Duplicate unpinned the split")

    // Move to › Favorites, then Remove Favorite in the tile's menu: both its
    // pages close, and the Today split's copy of each stays.
    try browser.moveToFavorites(row)
    let tile = browser.element("clair.favoriteSplitTile")
    try require(tile.appears(within: 15), "Move to › Favorites made no split tile")
    try browser.choose("Remove Favorite", inMenuOf: browser.element("clair.splitChip.1", in: tile))
    let removed = await waitForReading(1)
    XCTAssertTrue(removed, "Remove Favorite didn't close both its pages, or touched the Today split: \(browser.namedSplitRows)")
    XCTAssertFalse(tile.exists, "Remove Favorite left the tile")
    XCTAssertEqual(browser.tabTitles, ["Counter other"], "A page of the removed split joined Today")
  }
}
