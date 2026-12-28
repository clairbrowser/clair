// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Clicks a row with Command held, which adds it to the selection
  /// (tab-selection spec, "Adding rows with Cmd+click").
  func commandClick(_ row: XCUIElement) {
    XCUIElement.perform(withKeyModifiers: .command) { row.click() }
  }

  /// The titles of the Today rows the sidebar shows as selected: the active
  /// tab's, and those selected with it.
  var selectedTabTitles: [String] {
    guard let window = try? nativeWindow.snapshot() else { return [] }
    var titles: [String] = []
    func collect(_ element: any XCUIElementSnapshot) {
      if element.identifier == "clair.tabRow", element.isSelected { titles.append(element.label) }
      element.children.forEach(collect)
    }
    collect(window)
    return titles
  }

  /// The Today rows of the counter pages, in order.
  var counterTitles: [String] { tabTitles.filter { $0.hasPrefix("Counter ") } }

  func waitForCounters(_ titles: [String], seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.counterTitles == titles }
  }

  func waitForSelection(_ titles: [String], seconds: TimeInterval = 10) async -> Bool {
    await Harness.wait(for: seconds) { self.selectedTabTitles == titles }
  }

  /// Drags from the middle of `row` to a point `fraction` of the way down
  /// `target`, as a held click and drag, which Clair takes as the mouse's.
  func drag(_ row: XCUIElement, to target: XCUIElement, fraction: CGFloat) {
    heldDrag(
      from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fraction)))
  }
}

/// Several rows of the sidebar selected together, with real Cmd+clicks,
/// drags, the selection's menu and Cmd+W.
@MainActor
final class SelectionTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Opens counter pages, each above the one before, and waits for their
  /// rows. The last is active.
  func openCounters(_ browser: Browser, _ names: [String]) async throws -> [DevToolsSession] {
    var tabs: [DevToolsSession] = []
    for name in names {
      tabs.append(try await browser.open(counter(name)))
    }
    let listed = await browser.waitForTabs { titles in names.allSatisfy { titles.contains("Counter \($0)") } }
    try require(listed, "The counters didn't open: \(browser.tabTitles)")
    return tabs
  }

  func row(_ title: String, in browser: Browser) throws -> XCUIElement {
    let row = browser.tabRow("Counter \(title)")
    try require(row != nil, "The sidebar has no row for Counter \(title): \(browser.tabTitles)")
    return row!
  }

  func titles(_ names: String...) -> [String] { names.map { "Counter \($0)" } }

  /// tab-selection spec, "Dropping a selection between rows" and "A
  /// selection with a folder": three Today tabs dropped between two others
  /// land together in the list's order; two dropped above the divider are
  /// pinned in order; rows selected with a folder, dropped below the divider,
  /// stay where they are.
  func testDroppingSeveralRows() async throws {
    executionTimeAllowance = 300
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["a", "b", "c", "d", "e"])
    defer { tabs.forEach { $0.close() } }
    var listed = await browser.waitForCounters(self.titles("e", "d", "c", "b", "a", "home"))
    try require(listed, "The tabs aren't listed newest first: \(browser.tabTitles)")

    // "e" is active: with "c" and "a", three rows.
    browser.commandClick(try row("c", in: browser))
    browser.commandClick(try row("a", in: browser))
    var selected = await browser.waitForSelection(titles("e", "c", "a"))
    try require(selected, "Cmd+click didn't select the rows: \(browser.selectedTabTitles)")
    let active = try await browser.visibility(of: tabs[4])
    XCTAssertEqual(active, "visible", "Cmd+click changed the active tab")

    // Between "b" and "home", by the row of "c".
    browser.drag(try row("c", in: browser), to: try row("home", in: browser), fraction: 0.1)
    listed = await browser.waitForCounters(self.titles("d", "b", "e", "c", "a", "home"))
    XCTAssertTrue(listed, "The three rows didn't land together, in the list's order: \(browser.tabTitles)")
    selected = await browser.waitForSelection(titles("e"))
    XCTAssertTrue(selected, "The drop left rows selected: \(browser.selectedTabTitles)")

    // "e" and "c" above the divider: pinned, in that order.
    browser.commandClick(try row("c", in: browser))
    selected = await browser.waitForSelection(titles("e", "c"))
    try require(selected, "Cmd+click didn't select the row: \(browser.selectedTabTitles)")
    // The upper half of the divider, which is 17 pt tall, over "New Tab", 41.
    browser.drag(try row("c", in: browser), to: browser.element("clair.newTabRow"), fraction: -0.34)
    let pinned = await browser.waitForPins { $0 == self.titles("e", "c") }
    XCTAssertTrue(pinned, "The two rows weren't pinned in order: \(browser.pinTitles)")
    listed = await browser.waitForCounters(self.titles("d", "b", "a", "home"))
    XCTAssertTrue(listed, "The pinned rows are still Today tabs: \(browser.tabTitles)")

    // A folder, the active pinned tab and a Today tab, below the last tab.
    try browser.newFolderFromPlusMenu("Trip")
    let section = ["Counter e", "Counter c", "[Trip]"]
    let made = await browser.waitForPinnedSection { $0 == section }
    try require(made, "New Folder made no folder: \(browser.pinnedSection)")
    browser.pinRow("Counter e").click()
    browser.commandClick(browser.folderRow("Trip"))
    browser.commandClick(try row("d", in: browser))
    browser.drag(try row("d", in: browser), to: try row("home", in: browser), fraction: 0.9)
    try await Task.sleep(for: .seconds(2))
    XCTAssertEqual(browser.pinnedSection, section, "Rows selected with a folder moved below the divider")
    XCTAssertEqual(browser.counterTitles, titles("d", "b", "a", "home"), "Rows selected with a folder moved")
  }

  /// tab-selection spec, "New Folder with N Items" and "Closing a selection":
  /// New Folder with 2 Items makes an open folder with both tabs, in the
  /// list's order, and its name field; Close Tabs closes the Today tabs and a
  /// pinned tab's page, whose pin stays; Cmd+W closes every selected tab,
  /// and the active tab alone with none selected. Last, "Removing a selection
  /// with a folder": Remove asks once, then removes the folder and the tab,
  /// which Restore Last Closed Tab brings back one at a time.
  func testTheSelectionsMenuAndCmdW() async throws {
    executionTimeAllowance = 300
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["a", "b", "c", "wiki"])
    defer { tabs.forEach { $0.close() } }
    try await browser.pinWithCmdD("Counter wiki")

    // "c", active, and "b".
    try row("c", in: browser).click()
    _ = await browser.waitForActiveRow("Counter c")
    browser.commandClick(try row("b", in: browser))
    var selected = await browser.waitForSelection(titles("c", "b"))
    try require(selected, "Cmd+click didn't select the row: \(browser.selectedTabTitles)")
    try browser.chooseOnScreen("New Folder with 2 Items", inMenuOf: try row("b", in: browser))
    let filed = await browser.waitForPinnedSection {
      $0 == ["Counter wiki", "[Untitled]", "  Counter c", "  Counter b"]
    }
    XCTAssertTrue(filed, "New Folder with 2 Items didn't file both tabs in order: \(browser.pinnedSection)")
    XCTAssertTrue(browser.isFolderOpen("Untitled"), "The new folder isn't open")
    let field = browser.element("clair.renameField")
    try require(field.waitForExistence(timeout: 10), "The new folder shows no name field")
    browser.ui.typeText("Pair\r")
    let named = await browser.waitForPinnedSection { $0.contains("[Pair]") }
    XCTAssertTrue(named, "The name field didn't name the folder: \(browser.pinnedSection)")
    var listed = await browser.waitForCounters(self.titles("a", "home"))
    XCTAssertTrue(listed, "The filed tabs are still Today tabs: \(browser.tabTitles)")

    // Close Tabs: "a", active, and the pinned "wiki", whose page is open.
    try row("a", in: browser).click()
    _ = await browser.waitForActiveRow("Counter a")
    browser.commandClick(browser.pinRow("Counter wiki"))
    try browser.chooseOnScreen("Close Tabs", inMenuOf: try row("a", in: browser))
    listed = await browser.waitForCounters(self.titles("home"))
    XCTAssertTrue(listed, "Close Tabs didn't close the Today tab: \(browser.tabTitles)")
    let closed = await Harness.wait(for: 15) { try await browser.pageCount(endingWith: "counter.html?wiki") == 0 }
    XCTAssertTrue(closed, "Close Tabs didn't close the pinned tab's page")
    XCTAssertTrue(browser.pinTitles.contains("Counter wiki"), "Close Tabs removed the pin: \(browser.pinTitles)")

    // Cmd+W: "z", active, and "y" close together; then the active tab alone.
    let more = try await openCounters(browser, ["x", "y", "z"])
    defer { more.forEach { $0.close() } }
    listed = await browser.waitForCounters(self.titles("z", "y", "x", "home"))
    try require(listed, "The tabs aren't listed newest first: \(browser.tabTitles)")
    browser.commandClick(try row("y", in: browser))
    selected = await browser.waitForSelection(titles("z", "y"))
    try require(selected, "Cmd+click didn't select the row: \(browser.selectedTabTitles)")
    browser.ui.typeKey("w", modifierFlags: .command)
    listed = await browser.waitForCounters(self.titles("x", "home"))
    XCTAssertTrue(listed, "Cmd+W didn't close both selected tabs: \(browser.tabTitles)")
    // With nothing selected, Cmd+W is the engine's: the active tab alone.
    // "x" is made active first, since the tab shown after a close may be a
    // pinned one, whose row stays.
    try row("x", in: browser).click()
    _ = await browser.waitForActiveRow("Counter x")
    browser.ui.typeKey("w", modifierFlags: .command)
    listed = await browser.waitForCounters(titles("home"))
    XCTAssertTrue(listed, "Cmd+W with nothing selected didn't close the active tab alone: \(browser.tabTitles)")

    // Remove: the folder "Pair", with its two tabs, and "r", active.
    let last = try await openCounters(browser, ["r"])
    defer { last.forEach { $0.close() } }
    _ = await browser.waitForActiveRow("Counter r")
    let section = browser.pinnedSection
    browser.commandClick(browser.folderRow("Pair"))
    try browser.chooseOnScreen("Remove", inMenuOf: try row("r", in: browser))
    try require(browser.dialog.waitForExistence(timeout: 10), "Remove with a folder with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    let removed = await browser.waitForPinnedSection { $0 == ["Counter wiki"] }
    XCTAssertTrue(removed, "Remove left the folder: \(browser.pinnedSection)")
    listed = await browser.waitForCounters(self.titles("home"))
    XCTAssertTrue(listed, "Remove didn't close the Today tab: \(browser.tabTitles)")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let restored = await browser.waitForPinnedSection { $0 == section }
    XCTAssertTrue(restored, "Restore Last Closed Tab didn't bring the folder back: \(browser.pinnedSection)")
    listed = await Harness.wait(for: 15) { browser.tabTitles.contains("Counter r") }
    XCTAssertTrue(listed, "Restore Last Closed Tab didn't bring the tab back: \(browser.tabTitles)")
  }
}
