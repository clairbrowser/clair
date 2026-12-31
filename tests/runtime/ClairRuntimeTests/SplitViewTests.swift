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
    try require(viewMenu.waitForExistence(timeout: 30), "The menu bar has no View menu")
    viewMenu.click()
    let item = viewMenu.menuItems[title]
    try require(item.waitForExistence(timeout: 5), "The View menu has no \(title)")
    item.click()
  }

  /// Chooses `title` in Tabs › Split with Tab ›.
  func splitWithTabFromMenuBar(_ title: String) throws {
    let submenu = try tabMenuItem("Split with Tab")
    try require(submenu.isEnabled, "Tabs › Split with Tab is off")
    submenu.hover()
    let item = submenu.menuItems[title]
    try require(item.waitForExistence(timeout: 5), "Tabs › Split with Tab has no \(title)")
    item.click()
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
    try require(item.waitForExistence(timeout: 5), "Split with Tab has no \(title)")
    item.click()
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
    try require(entry.waitForExistence(timeout: 5), "\(title) has no \(item)")
    entry.click()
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
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    let active = await browser.waitForActiveRow(Self.links)
    try require(active, "The page of links isn't active: \(browser.activeRow ?? "none")")
    return (browser, links, counter)
  }

  /// A Today tab dropped on the middle of another's row, in the sidebar's
  /// trailing half, makes a split of the two, the dropped tab trailing; on
  /// its own row, it opens; on the row's top edge, it reorders; on a pinned
  /// tab's, it makes a pinned split in that tab's place, with its page, which
  /// the engine makes, or refuses for a tab it can't pin, whose drop leaves
  /// the pinned tab. With XCUITest's own drag, so it runs where the runner
  /// may not post events.
  func testDroppingATabOnATabsRow() async throws {
    executionTimeAllowance = 240
    let browser = try await startBrowser()
    var pages: [DevToolsSession] = []
    for name in ["a", "b", "c"] {
      pages.append(try await browser.open(url("counter.html?\(name)")))
    }
    defer { pages.forEach { $0.close() } }
    browser.ui.activate()
    let names = ["Counter a", "Counter b", "Counter c"]
    let listed = await browser.waitForTabs { titles in names.allSatisfy(titles.contains) }
    try require(listed, "The counters didn't open: \(browser.tabTitles)")

    // Let go in its own place, a row that isn't active opens, as a click that
    // strayed.
    let strayed = try XCTUnwrap(names.first { $0 != browser.activeRow })
    let order = browser.tabTitles
    let row = try XCTUnwrap(browser.tabRow(strayed))
    browser.heldDrag(
      from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
      to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
    let opened = await browser.waitForActiveRow(strayed)
    XCTAssertTrue(opened, "A row let go in its own place didn't open: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.tabTitles, order, "A row let go in its own place moved")

    // The top edge of the first row: the dragged tab is listed first.
    let first = try XCTUnwrap(browser.tabTitles.first { names.contains($0) })
    let last = try XCTUnwrap(browser.tabTitles.last { names.contains($0) })
    browser.heldDrag(
      from: try XCTUnwrap(browser.tabRow(last)).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: try XCTUnwrap(browser.tabRow(first)).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
    let reordered = await browser.waitForTabs { $0.first == last }
    XCTAssertTrue(reordered, "The top edge didn't reorder: \(browser.tabTitles)")
    XCTAssertTrue(browser.splitRows.isEmpty, "The top edge made a split: \(browser.splitRows)")

    // The middle of a row, in the trailing half: a split, where the row was,
    // though the dropped tab is the older of the two, and listed above.
    let target = try XCTUnwrap(browser.tabRow("Counter b"))
    let dragged = try XCTUnwrap(browser.tabRow("Counter a"))
    browser.heldDrag(
      from: dragged.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: target.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    let split = await browser.waitForSplitRows { $0 == ["Counter b, Counter a"] }
    try require(split, "The drop made no split of B and A, A trailing: \(browser.splitRows)")
    let below = await Harness.wait(for: 10) {
      browser.splitRow("Counter b, Counter a").frame.minY > (browser.tabRow("Counter c")?.frame.minY ?? .infinity)
    }
    XCTAssertTrue(below, "The split's row isn't where B was, below C")
    // The dropped tab's pane is the focused one: its header has the split
    // button, and the other's doesn't.
    let trailing = browser.element("clair.splitButton", in: browser.element("clair.paneToolbar.1"))
    let focused = trailing.waitForExistence(timeout: 10)
    XCTAssertTrue(focused, "The dropped tab's pane isn't the focused one")
    XCTAssertFalse(
      browser.element("clair.splitButton", in: browser.element("clair.paneToolbar.0")).exists,
      "The row's pane is focused too")

    // Counter c, pinned, then a blank tab and the tab "d" on the middle of its
    // row.
    try XCTUnwrap(browser.tabRow("Counter c")).click()
    let active = await browser.waitForActiveRow("Counter c")
    try require(active, "Counter c isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["Counter c"] }
    try require(pinned, "Cmd+D didn't pin Counter c: \(browser.pinTitles)")
    let rows = browser.splitRows.count
    let blank = try await browser.open("about:blank")
    defer { blank.close() }
    let blankOpened = await browser.waitForTabs { $0.contains("about:blank") }
    try require(blankOpened, "The blank tab didn't open: \(browser.tabTitles)")
    browser.heldDrag(
      from: try XCTUnwrap(browser.tabRow("about:blank")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.pinRow("Counter c").coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
    let refused = await browser.waitForSplitRows { $0.count == rows + 1 }
    XCTAssertTrue(refused, "The blank tab made no Today split: \(browser.splitRows)")
    XCTAssertEqual(browser.pinnedSection, ["Counter c"], "A split the engine can't pin took the pinned tab away")
    pages.append(try await browser.open(url("counter.html?d")))
    let fourth = await browser.waitForTabs { $0.contains("Counter d") }
    try require(fourth, "Counter d didn't open: \(browser.tabTitles)")
    let before = try await browser.pageCount()
    browser.heldDrag(
      from: try XCTUnwrap(browser.tabRow("Counter d")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.pinRow("Counter c").coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
    let pinnedSplit = await browser.waitForPinnedSection { $0 == ["Counter d, Counter c"] }
    XCTAssertTrue(pinnedSplit, "The drop made no pinned split of D and C: \(browser.pinnedSection)")
    let unlisted = await browser.waitForTabs { !$0.contains("Counter d") }
    XCTAssertTrue(unlisted, "Counter d is still a Today tab: \(browser.tabTitles)")
    let after = try await browser.pageCount()
    XCTAssertEqual(after, before, "The pinned tab's page was opened again or closed")
    let shown = await Harness.wait(for: 10) {
      let states = [try await browser.visibility(of: pages[2]), try await browser.visibility(of: pages[3])]
      return states == ["visible", "visible"]
    }
    XCTAssertTrue(shown, "The window doesn't show both pages of the pinned split")
  }

  /// A Today tab's row dragged onto the page's trailing half makes a split
  /// of the page and the tab, the tab trailing (split-view, "Dragging a tab
  /// onto the page"), from a row that isn't selected and from the selected
  /// one, in whose place the page then shows the tab shown before. Between
  /// them, a third tab's row dragged onto a pane of the split on screen takes
  /// that pane: the press opens nothing (sidebar, "Opening on the release"),
  /// so the split is still there. With XCUITest's own drag, so it runs where
  /// the runner may not post events.
  func testDraggingARowOntoThePage() async throws {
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

    // A row that isn't selected.
    let row = try XCTUnwrap(browser.tabRow("Counter a"))
    browser.heldDrag(
      from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    var split = await browser.waitForSplitRows { $0 == ["Counter b, Counter a"] }
    XCTAssertTrue(split, "Dropping a row that isn't selected made no split, it trailing: \(browser.splitRows)")
    XCTAssertTrue(
      browser.element("clair.pane.1").waitForExistence(timeout: 10), "Dropping a row on the page shows no second pane")

    // Another tab's row onto the trailing pane: the split stays on the page
    // under the drag, and the tab takes that pane.
    browser.heldDrag(
      from: try XCTUnwrap(browser.tabRow("Counter c")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.element("clair.pane.1").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
    split = await browser.waitForSplitRows { $0 == ["Counter b, Counter c"] }
    XCTAssertTrue(split, "Dropping a row on the trailing pane didn't put its tab there: \(browser.splitRows)")
    XCTAssertEqual(browser.todayRows.prefix(2), ["Counter b, Counter c", "Counter a"], "The tab replaced has no row below the split's")

    // The selected row, after the other was shown.
    try browser.chooseViewItem("Separate Tabs")
    let separated = await browser.waitForSplitRows { $0.isEmpty }
    try require(separated, "Separate Tabs left a split row: \(browser.splitRows)")
    try XCTUnwrap(browser.tabRow("Counter b")).click()
    _ = await browser.waitForActiveRow("Counter b")
    let selected = try XCTUnwrap(browser.tabRow("Counter a"))
    selected.click()
    let isSelected = await browser.waitForActiveRow("Counter a")
    try require(isSelected, "Counter a isn't selected: \(browser.activeRow ?? "none")")
    browser.heldDrag(
      from: selected.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    split = await browser.waitForSplitRows { $0 == ["Counter b, Counter a"] }
    XCTAssertTrue(split, "Dropping the selected row made no split with the tab shown before: \(browser.splitRows)")
  }

  /// A split from the menus: both pages visible, one row, focus by click,
  /// Move Right, "Cannot Add New Pane", Ctrl+Tab, Separate Tabs and Cmd+W
  /// on a pane.
  /// A pane of the shown split whose page closes itself (window.close()):
  /// the other pane shows by itself, in the same Space (spaces spec, "A pane
  /// of the shown split").
  func testAPaneThatClosesItself() async throws {
    let browser = try await startBrowser()
    let u = try await browser.open(url("counter.html?U"))
    let t = try await browser.openAlone(url("close-self.html?T"))
    defer {
      u.close()
      t.close()
    }
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    let active = await browser.waitForActiveRow("Close T")
    try require(active, "The page that closes itself isn't active: \(browser.activeRow ?? "none")")
    let space = browser.spaceName
    try browser.splitWithTab("Counter U", inMenuOf: try XCTUnwrap(browser.tabRow("Close T")))
    let split = "Close T, Counter U"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split row: \(browser.splitRows)")
    let others = browser.tabTitles

    try await t.click("close")
    let separated = await browser.waitForSplitRows { $0.isEmpty }
    XCTAssertTrue(separated, "The split stayed: \(browser.splitRows)")
    let alone = await browser.waitForActiveRow("Counter U")
    XCTAssertTrue(alone, "The other pane isn't the active row: \(browser.activeRow ?? "none")")
    let shown = try await browser.visibility(of: u)
    XCTAssertEqual(shown, "visible", "The other pane's page isn't shown")
    XCTAssertFalse(browser.element("clair.pane.1").exists, "The window still shows two panes")
    XCTAssertEqual(browser.spaceName, space, "The pane's close left the Space")
    let rows = browser.tabTitles
    XCTAssertEqual(
      rows.filter { $0 != "Counter U" }, others, "The pane's close changed the other rows: \(rows)")
    XCTAssertEqual(rows.filter { $0 == "Counter U" }.count, 1, "The other pane has no row of its own: \(rows)")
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
      try require(commandBar.waitForExistence(timeout: 10), "The new pane opened no command bar \(when)")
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
    XCTAssertTrue(view("clair.pane.1").waitForExistence(timeout: 10), "The trailing pane shows no new tab page view")
    XCTAssertFalse(view("clair.pane.0").exists, "The leading pane, on a visited page, shows the view")
    browser.ui.typeKey(.escape, modifierFlags: [])
    await assertNoSplit("Counter news", "after Esc")

    try await addSplitView("the second time")
    browser.tabRow("Counter mail")?.click()
    await assertNoSplit("Counter mail", "after selecting another tab")

    browser.tabRow("Counter news")?.click()
    _ = await browser.waitForActiveRow("Counter news")
    try await addSplitView("the third time")
    commandBar.typeText(url("counter.html?chosen") + "\n")
    let loaded = await browser.waitForSplitRows { $0 == ["Counter news, Counter chosen"] }
    try require(loaded, "The page chosen didn't load in the new pane: \(browser.splitRows)")
    let chosen = try await browser.session(endingWith: "?chosen")
    defer { chosen.close() }
    let length = try await chosen.evaluate("history.length") as? Double
    XCTAssertEqual(length, 1, "The new tab page stayed in the pane's history")
    let back = browser.element("clair.back", in: browser.element("clair.pane.1"))
    XCTAssertTrue(back.waitForExistence(timeout: 5), "The focused pane has no back button")
    XCTAssertFalse(back.isEnabled, "The new pane goes back to its new tab page")

    // Cmd+L on it adds to its history.
    browser.ui.typeKey("l", modifierFlags: .command)
    try require(commandBar.waitForExistence(timeout: 10), "Cmd+L didn't open the command bar")
    commandBar.typeText(url("counter.html?second") + "\n")
    let second = await browser.waitForSplitRows { $0 == ["Counter news, Counter second"] }
    try require(second, "Cmd+L didn't load the page in the pane: \(browser.splitRows)")
    let enabled = await Harness.wait(for: 10) { back.isEnabled }
    XCTAssertTrue(enabled, "Cmd+L's page replaced the one before it")
  }

  func testMakingAndRearrangingASplit() async throws {
    executionTimeAllowance = 300
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    let other = try await browser.open(url("counter.html?other"))
    defer { other.close() }
    browser.tabRow(Self.links)?.click()
    _ = await browser.waitForActiveRow(Self.links)

    // Split with Tab › from the row's menu: the chosen tab trails, focused.
    try browser.splitWithTab("Counter a", inMenuOf: try XCTUnwrap(browser.tabRow(Self.links)))
    let split = "\(Self.links), Counter a"
    var made = await browser.waitForSplitRows { $0 == [split] }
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
    try require(button.waitForExistence(timeout: 5), "The focused pane's header has no split button")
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
    XCTAssertTrue(toast.waitForExistence(timeout: 5), "Add Split View showed no toast while split")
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

    // Tabs › Split with Tab ›, then Cmd+W closes the focused pane only.
    browser.tabRow(Self.links)?.click()
    _ = await browser.waitForActiveRow(Self.links)
    try browser.splitWithTabFromMenuBar("Counter a")
    made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Tabs › Split with Tab made no split: \(browser.splitRows)")
    let disabled = try browser.tabMenuItem("Split with Tab")
    XCTAssertFalse(disabled.isEnabled, "Tabs › Split with Tab is on while split")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTarget("counter.html?a", open: false)
    XCTAssertTrue(closed, "Cmd+W didn't close the focused pane")
    let kept = await browser.waitForActiveRow(Self.links)
    XCTAssertTrue(kept, "The other pane didn't show alone, active: \(browser.activeRow ?? "none")")
    XCTAssertTrue(browser.splitRows.isEmpty, "Closing a pane left a split row")
  }

  /// Option+click: on a single page it splits with the link; in a split it
  /// loads in the other pane, with Back; from a pinned tab it splits instead
  /// of a Peek; inside a Peek it closes the Peek and splits its tab; the
  /// context menu's Open Link in Split View does the same. None downloads.
  func testOptionClickAndTheContextMenu() async throws {
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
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

    // From the context menu, on a single page.
    try browser.chooseViewItem("Separate Tabs")
    _ = await browser.waitForSplitRows { $0.isEmpty }
    browser.tabRow(Self.links)?.click()
    _ = await browser.waitForActiveRow(Self.links)
    try await links.rightClick("other")
    let item = browser.ui.menuItems["Open Link in Split View"]
    try require(item.waitForExistence(timeout: 10), "The link's context menu has no Open Link in Split View")
    item.click()
    let fromMenu = await browser.waitForTarget("?split-other")
    XCTAssertTrue(fromMenu, "Open Link in Split View opened nothing")
    let menuSplit = await browser.waitForSplitRows { $0.contains { $0.hasPrefix(Self.links) } }
    XCTAssertTrue(menuSplit, "Open Link in Split View made no split: \(browser.splitRows)")
    try browser.chooseViewItem("Separate Tabs")
    _ = await browser.waitForSplitRows { $0.isEmpty }

    // Inside a Peek, Option+click closes it and opens the link beside its
    // tab's page, once its page has agreed to be left.
    let peekTarget = try await browser.open(url("peek.html"))
    defer { peekTarget.close() }
    _ = await browser.waitForActiveRow("Clair Peek links")
    try await peekTarget.shiftClick("plain")
    try require(browser.peek.waitForExistence(timeout: 15), "Shift+click showed no Peek")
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
    try require(stay.waitForExistence(timeout: 15), "Option+click in the Peek didn't ask about its page")
    XCTAssertTrue(browser.splitRows.isEmpty, "Option+click made a split before the Peek's page was left")
    stay.click()
    _ = try await inPeek.evaluate("window.guard = false; 1")
    XCTAssertTrue(browser.peek.waitForExistence(timeout: 10), "Staying on the Peek's page lost the Peek")
    XCTAssertTrue(browser.splitRows.isEmpty, "Staying on the Peek's page made a split")
    try await inPeek.optionClick("go")
    let peekSplit = await browser.waitForSplitRows { $0 == ["Clair Peek links, Counter in-peek"] }
    XCTAssertTrue(peekSplit, "Option+click inside a Peek didn't split its tab: \(browser.splitRows)")
    let peekClosed = await browser.waitForTarget("?plain", open: false)
    XCTAssertTrue(peekClosed, "Option+click inside a Peek left it open")
    XCTAssertFalse(browser.peek.exists, "Option+click inside a Peek still shows it")
    inPeek.close()
    try browser.chooseViewItem("Separate Tabs")
    let separated = await browser.waitForSplitRows { $0.isEmpty }
    try require(separated, "Separate Tabs left the split")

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
    let pinSplit = await browser.waitForSplitRows { !$0.isEmpty }
    XCTAssertTrue(pinSplit, "Option+click on the pinned tab made no split")

    // Nothing downloaded.
    let files = (try? FileManager.default.contentsOfDirectory(atPath: downloads.path)) ?? []
    XCTAssertTrue(files.isEmpty, "Option+click downloaded \(files)")
  }

  /// Bug: a split came back with either pane focused, so a Peek over the
  /// other one stayed hidden. It comes back with the pane focused last, and
  /// its Peek, from either pane.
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
        browser.element("clair.pane.1").waitForExistence(timeout: 10), "The split didn't come back")
    }
    for (index, page, link, suffix) in [
      (0, links, "second", "?split-second"), (1, target, "go", "?from-target"),
    ] {
      browser.element("clair.pane.\(index)").click()
      let focused = await Harness.wait(for: 10) { (try? await page.isFocused()) == true }
      try require(focused, "A click didn't focus pane \(index)")
      try await leaveAndComeBack()
      let again = await Harness.wait(for: 10) { (try? await page.isFocused()) == true }
      XCTAssertTrue(again, "The split came back without pane \(index) focused")

      try await page.shiftClick(link)
      let opened = await browser.waitForTarget(suffix)
      try require(opened && browser.peek.waitForExistence(timeout: 15), "Pane \(index) showed no Peek")
      try await leaveAndComeBack()
      XCTAssertTrue(browser.peek.waitForExistence(timeout: 10), "Pane \(index)'s Peek didn't come back")
      browser.ui.typeKey(.escape, modifierFlags: [])
      let closed = await browser.waitForTarget(suffix, open: false)
      try require(closed, "Esc didn't close pane \(index)'s Peek")
    }
  }

  /// Peek's Open in Split View, and no such button on a Peek in a split.
  func testOpenInSplitViewFromAPeek() async throws {
    executionTimeAllowance = 300
    let browser = try await startBrowser()
    let links = try await browser.open(url("peek.html"))
    defer { links.close() }
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    _ = await browser.waitForActiveRow("Clair Peek links")
    try await links.shiftClick("plain")
    try require(browser.peek.waitForExistence(timeout: 15), "Shift+click showed no Peek")
    let button = browser.element("clair.peekSplit")
    try require(button.waitForExistence(timeout: 5), "The Peek has no Open in Split View")
    button.click()
    let made = await browser.waitForSplitRows { $0 == ["Clair Peek links, Clair Peek target"] }
    XCTAssertTrue(made, "Open in Split View made no split: \(browser.splitRows)")
    XCTAssertFalse(browser.peek.exists, "The Peek stayed after Open in Split View")
    let peekPage = try await browser.session(endingWith: "?plain")
    defer { peekPage.close() }
    let visible = try await browser.visibility(of: peekPage)
    XCTAssertEqual(visible, "visible", "The Peek's page isn't visible in its pane")

    // A Peek from a pane: no Open in Split View.
    browser.element("clair.pane.0").click()
    try await Task.sleep(for: .seconds(1))
    try await links.shiftClick("blank")
    try require(browser.peek.waitForExistence(timeout: 15), "Shift+click in a pane showed no Peek")
    XCTAssertFalse(browser.element("clair.peekSplit").exists, "A Peek in a split offers Open in Split View")
    // A click in the other pane, beside the Peek centred over both, closes
    // it.
    browser.element("clair.pane.1").coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).click()
    let closed = await browser.waitForTarget("?blank", open: false)
    XCTAssertTrue(closed, "A click in the other pane didn't close the Peek")
  }

  /// A chip's × closes its page only; a split survives a relaunch with its
  /// ratio, and the last window's close, reopened with Cmd+Shift+T or from
  /// the Dock, as one row.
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
    try require(close.waitForExistence(timeout: 5), "Hovering the split row shows no × on the other chip")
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

    // A new ratio, from the divider, if the runner may drag.
    let divider = browser.element("clair.splitDivider")
    try require(divider.waitForExistence(timeout: 10), "The split shows no divider")
    let start = divider.frame
    var dragged = false
    if CGPreflightPostEventAccess() {
      try browser.drag(from: CGPoint(x: start.midX, y: start.midY), to: CGPoint(x: start.midX - 120, y: start.midY))
      dragged = await Harness.wait(for: 10) { browser.element("clair.splitDivider").frame.midX < start.midX - 60 }
      XCTAssertTrue(dragged, "Dragging the divider didn't move it")
    }
    let moved = browser.element("clair.splitDivider").frame

    // Relaunching keeps the split and its ratio.
    try await browser.relaunch()
    made = await browser.waitForSplitRows(30) { $0 == [split] }
    XCTAssertTrue(made, "The split didn't come back after a relaunch: \(browser.splitRows)")
    browser.splitRow(split).click()
    let shown = browser.element("clair.splitDivider")
    XCTAssertTrue(shown.waitForExistence(timeout: 15), "The restored split shows no divider")
    if dragged {
      XCTAssertEqual(shown.frame.midX, moved.midX, accuracy: 3, "The ratio changed across a relaunch")
    }

    // The last window's close keeps the Today split, which comes back with
    // the window, by Cmd+Shift+T or from the Dock. With another window open,
    // its tabs would move there.
    for (way, reopen) in [
      ("with Cmd+Shift+T", { browser.ui.typeKey("t", modifierFlags: [.command, .shift]) }),
      ("from the Dock", { try browser.clickDockIcon() }),
    ] as [(String, () throws -> Void)] {
      try await browser.closeLastWindow()
      try reopen()
      for page in ["split.html", "?split-same"] {
        let reopened = await browser.waitForTarget(page, seconds: 30)
        XCTAssertTrue(reopened, "Reopening the window \(way) didn't bring \(page) back")
      }
      // As the split: one row, once, and both panes with the divider
      // between them.
      made = await browser.waitForSplitRows(30) { $0 == [split] }
      XCTAssertTrue(made, "The window reopened \(way) doesn't list the split once: \(browser.splitRows)")
      browser.splitRow(split).click()
      XCTAssertTrue(
        browser.element("clair.splitDivider").waitForExistence(timeout: 15),
        "The split reopened \(way) shows no divider")
      for pane in 0..<2 {
        XCTAssertTrue(
          browser.element("clair.paneToolbar.\(pane)").waitForExistence(timeout: 10),
          "The split reopened \(way) shows no pane \(pane)")
      }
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
    try require(paneClose.waitForExistence(timeout: 10), "The trailing pane's header has no ×")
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
    try await Task.sleep(for: .seconds(2))
    for page in ["split.html", "?split-same"] {
      let open = try await browser.target(endingWith: page) != nil
      XCTAssertFalse(open, "The pinned split's page \(page) came back open")
    }

    // Move to › Favorites makes one tile, which a relaunch keeps.
    try browser.moveToFavorites(browser.element("clair.splitChip.0"))
    let tile = browser.element("clair.favoriteSplitTile")
    XCTAssertTrue(tile.waitForExistence(timeout: 15), "Move to › Favorites made no split tile")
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
    XCTAssertTrue(browser.element("clair.favoriteSplitTile").waitForExistence(timeout: 30), "The tile didn't come back")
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
  /// tab's place.
  func testSplittingAPinnedTabSplitsACopy() async throws {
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
  }

  /// A favorite dragged onto the page, open and closed, its Peek's Open in
  /// Split View, and Open Link in Split View in its page each split a copy
  /// of its page, which stays with its tile, closed if it was.
  func testSplittingAFavoriteSplitsACopy() async throws {
    executionTimeAllowance = 420
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    try browser.moveShownTabToFavorites()
    let favorited = await browser.waitForFavorites { $0 == [Self.links] }
    try require(favorited, "Tabs › Move to › Favorites made no favorite: \(browser.favoriteTitles)")

    // Open, dragged onto Counter a's page.
    browser.tabRow("Counter a")?.click()
    _ = await browser.waitForActiveRow("Counter a")
    browser.heldDrag(
      from: browser.favoriteTile(Self.links).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    let open = "Counter a, \(Self.links)"
    var made = await browser.waitForSplitRows { $0 == [open] }
    XCTAssertTrue(made, "Dropping the open favorite made no split of a copy: \(browser.splitRows)")
    var copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 2, "The favorite's page isn't beside its copy")
    try browser.chooseViewItem("Separate Tabs")
    _ = await browser.waitForSplitRows { $0.isEmpty }

    // Its Peek's Open in Split View: a copy leads, and the Peek's page
    // trails; the favorite keeps its page, without the Peek.
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    try await links.shiftClick("other")
    try require(browser.peek.waitForExistence(timeout: 15), "Shift+click in the favorite showed no Peek")
    let peekButton = browser.element("clair.peekSplit")
    try require(peekButton.waitForExistence(timeout: 5), "The favorite's Peek has no Open in Split View")
    peekButton.click()
    made = await browser.waitForSplitRows { $0.contains { $0.hasPrefix("\(Self.links), ") } }
    XCTAssertTrue(made, "Open in Split View from the favorite's Peek made no split: \(browser.splitRows)")
    XCTAssertFalse(browser.peek.exists, "The Peek stayed")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 3, "The favorite's page isn't beside the copies")
    try browser.chooseViewItem("Separate Tabs")
    _ = await browser.waitForSplitRows { $0.isEmpty }

    // Open Link in Split View in its page: the first Today row.
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    try await links.rightClick("second")
    let item = browser.ui.menuItems["Open Link in Split View"]
    try require(item.waitForExistence(timeout: 10), "The link's context menu has no Open Link in Split View")
    item.click()
    let fromMenu = "\(Self.links), Counter split-second"
    made = await browser.waitForSplitRows { $0.first == fromMenu }
    XCTAssertTrue(made, "Open Link in Split View made no split of a copy first: \(browser.splitRows)")
    XCTAssertFalse(browser.favoriteTile(Self.links).isSelected, "The favorite is selected with the split")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 4, "Open Link in Split View put the favorite's own page in the split")

    // Closed, dragged onto the page: a copy at its URL, and it stays closed.
    browser.favoriteTile(Self.links).click()
    _ = await Harness.wait(for: 10) { browser.favoriteTile(Self.links).isSelected }
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 15) { try await browser.pageCount(endingWith: "split.html") == 3 }
    try require(closed, "Cmd+W didn't close the favorite's page")
    browser.tabRow("Counter a")?.click()
    _ = await browser.waitForActiveRow("Counter a")
    browser.heldDrag(
      from: browser.favoriteTile(Self.links).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
    made = await browser.waitForSplitRows { $0.contains(open) }
    XCTAssertTrue(made, "Dropping the closed favorite made no split of a copy: \(browser.splitRows)")
    copies = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(copies, 4, "Dropping the closed favorite opened its page")
  }

  /// The split row's buttons and its one menu: one × on a Today split that
  /// isn't selected, Duplicate, a page's Copy Link, Rename… from
  /// either chip and Close Split View; and a pinned split's and a favorited
  /// split's menus. `TabListCellTests` covers the row's middle-click, which a
  /// hosted runner can't post.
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
    var made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split: \(browser.splitRows)")

    // Not selected, hovered: one × at the row's end, none on the chips.
    browser.tabRow("Counter other")?.click()
    _ = await browser.waitForActiveRow("Counter other")
    browser.element("clair.splitChip.0", in: browser.splitRow(split)).hover()
    let rowClose = browser.element("clair.splitRowClose", in: browser.splitRow(split))
    XCTAssertTrue(rowClose.waitForExistence(timeout: 5), "A split that isn't selected shows no × under the pointer")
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

    // Duplicate: a second split of copies, the row below it, shown.
    try browser.choose("Duplicate", inMenuOf: browser.splitRow(split))
    made = await browser.waitForSplitRows { $0 == [split, split] }
    XCTAssertTrue(made, "Duplicate made no second split below the first: \(browser.splitRows)")

    // Rename… from the trailing chip names the split.
    try browser.choose("Rename…", inMenuOf: browser.element("clair.splitChip.1"))
    let field = browser.element("clair.renameField")
    try require(field.waitForExistence(timeout: 5), "Rename… showed no field")
    field.typeText("Reading\r")
    let named = await Harness.wait(for: 10) { browser.namedSplitRows == ["Reading"] }
    XCTAssertTrue(named, "Rename… didn't name the split: \(browser.namedSplitRows)")
    // Duplicate copies the name with the pages (split-view, "Duplicating a
    // split").
    try browser.choose("Duplicate", inMenuOf: browser.element("clair.namedSplitRow"))
    let nameCopied = await Harness.wait(for: 15) { browser.namedSplitRows == ["Reading", "Reading"] }
    XCTAssertTrue(nameCopied, "Duplicate lost the split's name: \(browser.namedSplitRows), \(browser.splitRows)")

    // Close Split View on the other closes both its pages.
    let before = try await browser.pageCount(endingWith: "split.html")
    try browser.choose("Close Split View", inMenuOf: browser.splitRow(split))
    let closed = await Harness.wait(for: 15) {
      try await browser.pageCount(endingWith: "split.html") == before - 1 && browser.splitRows.isEmpty
    }
    XCTAssertTrue(closed, "Close Split View didn't close both pages: \(browser.splitRows)")
  }

  /// A pinned split's menu: Duplicate opens a Today split of copies first,
  /// and Move to › Favorites makes a tile whose menu is the split's, and
  /// whose Remove Favorite closes both its pages.
  func testAPinnedSplitsMenu() async throws {
    executionTimeAllowance = 300
    let (browser, links, counter) = try await startWithLinks()
    defer {
      links.close()
      counter.close()
    }
    try await links.optionClick("same")
    let split = "\(Self.links), Counter split-same"
    var made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Option+click made no split")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await Harness.wait(for: 15) { browser.pinTitles.isEmpty && browser.splitRows == [split] }
    try require(pinned, "Cmd+D didn't pin the split")

    // Duplicate: a Today split of copies, and the pinned split stays.
    try browser.choose("Duplicate", inMenuOf: browser.splitRow(split))
    made = await browser.waitForSplitRows { $0 == [split, split] }
    XCTAssertTrue(made, "Duplicate on the pinned split made no Today split: \(browser.splitRows)")
    var open = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(open, 2, "Duplicate didn't open a copy beside the pinned page")

    // Move to › Favorites: the tile's menu is the split's.
    let rows = browser.nativeWindow.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'clair.splitRow' AND label == %@", split)).allElementsBoundByIndex
    let pinnedRow = try XCTUnwrap(rows.first)
    try browser.moveToFavorites(pinnedRow)
    let tile = browser.element("clair.favoriteSplitTile")
    try require(tile.waitForExistence(timeout: 15), "Move to › Favorites made no split tile")
    browser.element("clair.splitChip.1", in: tile).rightClick()
    for title in ["Duplicate", "Remove Favorite", "Separate Tabs", "Rename…"] {
      XCTAssertNotNil(browser.visibleMenuItem(title), "The favorited split's menu has no \(title)")
    }
    XCTAssertNil(browser.visibleMenuItem("Move to"), "The favorited split's menu has Move to")
    browser.ui.typeKey(.escape, modifierFlags: [])
    open = try await browser.pageCount(endingWith: "split.html")
    XCTAssertEqual(open, 2, "The tile's menu opened or closed a page")
    try browser.choose("Remove Favorite", inMenuOf: browser.element("clair.splitChip.1", in: tile))
    // Both its pages close, and the Today split's copy of each stays.
    let removed = await Harness.wait(for: 15) {
      let leading = try await browser.pageCount(endingWith: "split.html")
      let trailing = try await browser.pageCount(endingWith: "counter.html?split-same")
      return leading == 1 && trailing == 1 && !tile.exists
    }
    XCTAssertTrue(removed, "Remove Favorite didn't remove the split and close both its pages")
    XCTAssertEqual(browser.tabTitles, ["Counter a"], "A page of the removed split joined Today")
    XCTAssertEqual(browser.splitRows, [split], "Remove Favorite touched the Today split, or put its pages in Today")
  }
}
