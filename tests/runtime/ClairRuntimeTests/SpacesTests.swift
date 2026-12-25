// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// The Space header's name, which the header gives as its text's value.
  /// While the name is a field, as during Rename Space…, there's no name to
  /// read: reading a missing element fails the test, which then hangs.
  var spaceName: String {
    let name = element("clair.spaceName")
    return name.exists ? name.value as? String ?? "" : ""
  }

  /// The footer switcher's items, in order.
  var switcherItems: [XCUIElement] {
    nativeWindow.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier MATCHES 'clair\\\\.space\\\\.[0-9]+'"))
      .allElementsBoundByIndex
  }

  var spacesMenu: XCUIElement { ui.menuBars.menuBarItems["Spaces"] }

  /// The Spaces menu's Space items, in order: its own items after the
  /// commands, without a submenu's such as Change Profile's.
  var spacesMenuSpaces: [String] {
    spacesMenu.click()
    defer { ui.typeKey(.escape, modifierFlags: []) }
    let items = spacesMenu.menus.firstMatch.children(matching: .menuItem).allElementsBoundByIndex
    let commands: Set<String> = [
      "New Space…", "Rename Space", "Change Profile", "Manage Spaces…", "Next Space", "Previous Space", "",
    ]
    return items.map(\.title).filter { !commands.contains($0) }
  }

  func chooseSpacesItem(_ title: String) throws {
    try require(spacesMenu.appears(within: 30), "The menu bar has no Spaces menu")
    spacesMenu.click()
    let item = spacesMenu.menuItems[title]
    try require(item.appears(within: 5), "The Spaces menu has no \(title)")
    item.click()
  }

  /// Waits for the window to show the Space named `name`.
  func waitForSpace(_ name: String, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.spaceName == name }
  }

  /// The title of the row the window highlights.
  var activeRow: String? {
    tabRows.first(where: \.isSelected)?.label
  }

  func waitForActiveRow(_ title: String, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.activeRow == title }
  }
}

@MainActor
extension NativeWindowTestCase {
  /// Creates a Space from the Spaces menu or the footer's plus menu.
  func createSpace(_ name: String, in browser: Browser, fromPlusMenu: Bool = false) async throws {
    if fromPlusMenu {
      try browser.choosePlusMenuRow("newSpace")
    } else {
      try browser.chooseSpacesItem("New Space…")
    }
    let field = browser.element("clair.newSpaceName")
    try require(field.waitForExistence(timeout: 10), "The New Space form didn't open")
    let create = browser.element("clair.createSpace")
    XCTAssertFalse(create.isEnabled, "Create Space is on before a name is typed")
    field.click()
    field.typeText(name)
    create.click()
    let shown = await browser.waitForSpace(name)
    try require(shown, "The window doesn't show the new Space \(name): \(browser.spaceName)")
    // The new Space opens with no tab and the command bar (spaces spec,
    // "Creating a Space"); close it.
    try require(
      browser.element("clair.commandBarField").waitForExistence(timeout: 10),
      "The new Space \(name) didn't open the command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let empty = await browser.waitForNoTab()
    try require(empty, "The new Space \(name) shows or lists a tab: \(browser.tabTitles)")
  }
}

/// Spaces, driven through the sidebar, the menu bar and the keyboard, with a
/// counter page whose state shows that a tab kept its page.
@MainActor
final class SpacesTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// The first launch has one Space and no switcher; a Space made from the
  /// plus menu joins the switcher; tab commands stay in the shown Space; and
  /// the switcher, Ctrl+number and Next and Previous Space switch without
  /// moving the window.
  func testSwitchingSpacesAndTabCommands() async throws {
    let (browser, tab) = try await startWithPage("counter.html?home")
    defer { tab.close() }
    XCTAssertEqual(browser.spaceName, "Home", "The first Space isn't Home")
    XCTAssertTrue(browser.switcherItems.isEmpty, "One Space shows a switcher")
    XCTAssertEqual(browser.spacesMenuSpaces, ["Home"], "The Spaces menu doesn't list Home alone")
    try await createSpace("Work", in: browser, fromPlusMenu: true)
    XCTAssertEqual(browser.switcherItems.map(\.label), ["Home", "Work"], "The switcher doesn't list both Spaces")
    // Close Work's new tab page once it has tabs of its own.
    let x = try await browser.open(counter("x"))
    let y = try await browser.open(counter("y"))
    let z = try await browser.open(counter("z"))
    defer {
      x.close()
      y.close()
      z.close()
    }
    let listed = await browser.waitForTabs { $0.starts(with: ["Counter z", "Counter y", "Counter x"]) }
    try require(listed, "New tabs didn't join the shown Space at the top: \(browser.tabTitles)")
    XCTAssertFalse(browser.tabTitles.contains("Counter home"), "Work lists Home's tab")
    let three = await browser.waitForTabs { $0 == ["Counter z", "Counter y", "Counter x"] }
    try require(three, "Work doesn't list its three tabs: \(browser.tabTitles)")

    browser.ui.typeKey("2", modifierFlags: .command)
    var active = await browser.waitForActiveRow("Counter y")
    XCTAssertTrue(active, "Cmd+2 didn't select the Space's second row")
    browser.ui.typeKey("3", modifierFlags: .command)
    active = await browser.waitForActiveRow("Counter x")
    XCTAssertTrue(active, "Cmd+3 didn't select the Space's third row")
    // Next Tab at the Space's end goes to its first row, not into Home.
    browser.ui.typeKey(.downArrow, modifierFlags: [.command, .option])
    active = await browser.waitForActiveRow("Counter z")
    XCTAssertTrue(active, "Next Tab didn't wrap within the Space")
    browser.ui.typeKey(.upArrow, modifierFlags: [.command, .option])
    active = await browser.waitForActiveRow("Counter x")
    XCTAssertTrue(active, "Previous Tab didn't wrap within the Space")
    XCTAssertEqual(browser.spaceName, "Work", "A tab command left the Space")

    // Ctrl+Shift+PageUp and PageDown move the active row, stopping at the
    // ends.
    browser.ui.typeKey(.pageUp, modifierFlags: [.control, .shift])
    var moved = await browser.waitForTabs { $0 == ["Counter z", "Counter x", "Counter y"] }
    XCTAssertTrue(moved, "Ctrl+Shift+PageUp didn't move the row up: \(browser.tabTitles)")
    XCTAssertEqual(browser.activeRow, "Counter x", "Moving a row changed the active tab")
    browser.ui.typeKey(.pageDown, modifierFlags: [.control, .shift])
    browser.ui.typeKey(.pageDown, modifierFlags: [.control, .shift])
    moved = await browser.waitForTabs { $0 == ["Counter z", "Counter y", "Counter x"] }
    XCTAssertTrue(moved, "Ctrl+Shift+PageDown didn't move the row down, or went past the end: \(browser.tabTitles)")

    // Switching Spaces keeps the window's frame.
    try await createSpace("Travel", in: browser)
    XCTAssertEqual(browser.switcherItems.map(\.label), ["Home", "Work", "Travel"], "Travel isn't last")
    let frame = browser.nativeWindow.frame
    // A click in the sidebar goes through the command bar, as in Arc: "New
    // Tab" with its own command bar open only closes it, and the first click
    // on a Space shows it (spaces spec, "Switching while the command bar
    // shows").
    let commandBar = browser.element("clair.commandBarField")
    browser.ui.typeKey("t", modifierFlags: .command)
    try require(commandBar.waitForExistence(timeout: 10), "Cmd+T didn't open the command bar")
    browser.element("clair.newTabRow").click()
    var closed = await Harness.wait(for: 5) { !commandBar.exists }
    XCTAssertTrue(closed, "Clicking New Tab didn't close its command bar")
    try await Task.sleep(for: .seconds(1))
    XCTAssertFalse(commandBar.exists, "Clicking New Tab opened the command bar again")
    browser.ui.typeKey("t", modifierFlags: .command)
    try require(commandBar.waitForExistence(timeout: 10), "Cmd+T didn't open the command bar")
    browser.switcherItems[0].click()
    var shown = await browser.waitForSpace("Home")
    XCTAssertTrue(shown, "The first click on the switcher, under the command bar, didn't show Home")
    closed = await Harness.wait(for: 5) { !commandBar.exists }
    XCTAssertTrue(closed, "Switching Spaces left the command bar open")
    XCTAssertEqual(browser.activeRow, "Counter home", "Home doesn't show its tab")
    browser.ui.typeKey("3", modifierFlags: .control)
    shown = await browser.waitForSpace("Travel")
    XCTAssertTrue(shown, "Ctrl+3 didn't show the third Space")
    // Next and Previous wrap around at the ends.
    browser.ui.typeKey(.rightArrow, modifierFlags: [.command, .option])
    shown = await browser.waitForSpace("Home")
    XCTAssertTrue(shown, "Opt+Cmd+Right on the last Space didn't show the first")
    browser.ui.typeKey(.leftArrow, modifierFlags: [.command, .option])
    shown = await browser.waitForSpace("Travel")
    XCTAssertTrue(shown, "Opt+Cmd+Left on the first Space didn't show the last")
    XCTAssertEqual(browser.nativeWindow.frame, frame, "Switching Spaces changed the window's frame")
  }

  /// Delete Space on a Space with a page and a pinned tab asks, then closes
  /// both, and the pin doesn't come back after a relaunch. With one Space
  /// left, Delete Space is off.
  func testDeletingASpaceClosesItsTabsAndPins() async throws {
    let (browser, tab) = try await startWithPage("counter.html?a")
    defer { tab.close() }
    try await createSpace("Work", in: browser)
    // A pinned tab without a page still counts.
    let pinned = try await browser.open(url("pins.html?work"))
    defer { pinned.close() }
    _ = await browser.waitForActiveRow("Clair pins page")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pin = await browser.waitForPins { $0 == ["Clair pins page"] }
    try require(pin, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    browser.ui.typeKey("w", modifierFlags: .command)
    _ = await browser.waitForTarget("?work", open: false)
    let doomed = try await browser.open(counter("doomed"))
    defer { doomed.close() }

    browser.element("clair.spaceHeader").rightClick()
    let delete = browser.ui.menuItems["Delete Space"]
    try require(delete.waitForExistence(timeout: 5), "The header's menu has no Delete Space")
    delete.click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Deleting a Space with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    let home = await browser.waitForSpace("Home")
    try require(home, "The window didn't show the Space before the deleted one")
    let closed = await browser.waitForTarget("?doomed", open: false)
    XCTAssertTrue(closed, "The deleted Space's tabs didn't close")
    XCTAssertTrue(browser.switcherItems.isEmpty, "The deleted Space is still in the switcher")
    XCTAssertTrue(browser.pinTitles.isEmpty, "Home shows Work's pinned tab")

    // With one Space, Delete Space is off.
    browser.element("clair.spaceHeader").rightClick()
    XCTAssertFalse(browser.ui.menuItems["Delete Space"].isEnabled, "The only Space can be deleted")
    browser.ui.typeKey(.escape, modifierFlags: [])
    try require(
      browser.ui.menuItems["Delete Space"].waitForNonExistence(timeout: 10), "Esc didn't close the header's menu")

    try await browser.quit()
    try await browser.start()
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    try await Task.sleep(for: .seconds(3))
    XCTAssertTrue(browser.pinTitles.isEmpty, "The deleted Space's pin came back")
  }

  /// Arc's close sequences (docs/reference/arc-spaces-and-profiles.md): the
  /// tab the user came from, then the row above, then the row below.
  func testTheTabShownAfterAClose() async throws {
    let (browser, tab) = try await startWithPage("counter.html?I")
    defer { tab.close() }
    var sessions: [DevToolsSession] = []
    for name in ["A", "B", "C", "D", "E"] {
      sessions.append(try await browser.open(counter(name)))
    }
    defer { sessions.forEach { $0.close() } }
    let listed = await browser.waitForTabs {
      $0 == ["Counter E", "Counter D", "Counter C", "Counter B", "Counter A", "Counter I"]
    }
    try require(listed, "The rows aren't E, D, C, B, A, I: \(browser.tabTitles)")

    func close(expecting title: String, _ message: String) async {
      browser.ui.typeKey("w", modifierFlags: .command)
      let shown = await browser.waitForActiveRow(title)
      XCTAssertTrue(shown, "\(message): \(browser.activeRow ?? "none")")
    }
    browser.tabRow("Counter A")?.click()
    browser.tabRow("Counter C")?.click()
    await close(expecting: "Counter A", "Closing C didn't go back to A, where it was selected from")
    await close(expecting: "Counter B", "After a close, closing A didn't show the row above")
    await close(expecting: "Counter D", "Closing B didn't show the row above")
    await close(expecting: "Counter E", "Closing D didn't show the row above")
    await close(expecting: "Counter I", "Closing the top row didn't show the row below")

    // Closing a Space's last page keeps the window on it, with no tab.
    try await createSpace("Work", in: browser)
    let page = try await browser.open(counter("page"))
    defer { page.close() }
    _ = await browser.waitForActiveRow("Counter page")
    browser.ui.typeKey("w", modifierFlags: .command)
    let stays = await browser.waitForNoTab()
    XCTAssertTrue(stays, "Closing Work's only tab didn't leave the window with no tab: \(browser.tabTitles)")
    XCTAssertEqual(browser.spaceName, "Work", "Closing Work's only tab left Work")
  }

  /// A new window beside another (spaces spec, "A window with no tab"): it
  /// shows no tab, with the command bar open, and neither window lists a new
  /// one; closed unused, it leaves none; a page typed in its command bar opens
  /// at the top of the Space, from which Back has nowhere to go; and a row
  /// selected in one shows, with nothing left behind.
  ///
  /// A runtime test for the engine: Chromium opens the window on a new tab page
  /// of its own, which Clair hides.
  func testANewWindowShowsNoTab() async throws {
    let (browser, docs) = try await startWithPage("counter.html?docs")
    defer { docs.close() }
    _ = await browser.waitForActiveRow("Counter docs")
    let first = try XCTUnwrap(browser.nativeWindows.first)

    /// Opens a window with Cmd+N, checks what it shows and returns it.
    func newWindow(_ when: String) async throws -> NativeWindow {
      let rows = first.tabTitles
      browser.ui.typeKey("n", modifierFlags: .command)
      let windows = try await browser.waitForNativeWindows(2)
      let window = try XCTUnwrap(windows.first { $0.frame != first.frame }, "Can't tell the new window \(when)")
      XCTAssertTrue(
        window.element("clair.commandBarField").waitForExistence(timeout: 10),
        "The new window didn't open the command bar \(when)")
      XCTAssertTrue(browser.showsNoTab(in: window.element), "The new window shows a tab \(when)")
      XCTAssertEqual(window.tabTitles, rows, "The new window's list changed \(when)")
      XCTAssertEqual(first.tabTitles, rows, "The first window's list changed \(when)")
      XCTAssertEqual(first.activeRow, "Counter docs", "The first window doesn't show its tab \(when)")
      return window
    }

    // Closed unused, by Cmd+W once Esc has closed the command bar.
    var window = try await newWindow("at first")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let barClosed = window.element("clair.commandBarField").waitForNonExistence(timeout: 10)
    XCTAssertTrue(barClosed, "Esc didn't close the command bar")
    XCTAssertTrue(browser.showsNoTab(in: window.element), "Esc showed a tab")
    browser.ui.typeKey("w", modifierFlags: .command)
    _ = try await browser.waitForNativeWindows(1)
    XCTAssertEqual(browser.tabTitles, ["Counter docs"], "The window closed unused left a tab")

    // A page typed in the command bar.
    window = try await newWindow("the second time")
    window.element("clair.commandBarField").typeText(counter("typed") + "\n")
    let typed = await window.waitForActiveRow("Counter typed")
    try require(typed, "The page typed didn't open: \(window.activeRow ?? "none")")
    XCTAssertEqual(window.tabTitles, ["Counter typed", "Counter docs"], "The page isn't the only new tab, at the top")
    XCTAssertFalse(window.element("clair.back").isEnabled, "The new tab goes back somewhere")
    let none = await Harness.wait(for: 10) { try await browser.newTabPageCount() == 0 }
    XCTAssertTrue(none, "The hidden page stayed open once a tab showed")
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    _ = try await browser.waitForNativeWindows(1)

    // A row selected.
    window = try await newWindow("the third time")
    browser.ui.typeKey(.escape, modifierFlags: [])
    window.tabRow("Counter typed")?.click()
    let selected = await window.waitForActiveRow("Counter typed")
    XCTAssertTrue(selected, "Selecting a row didn't show it: \(window.activeRow ?? "none")")
    XCTAssertEqual(window.tabTitles, ["Counter typed", "Counter docs"], "Selecting a row changed the list")
  }

  /// Two Spaces with no tab, switched between with the command bar open: each
  /// switch closes it and opens the other's. Then the commands in a window with
  /// no tab (spaces spec, "Commands in a window with no tab"): those that act
  /// on a tab or its page do nothing, and their menu items are off, while a
  /// tab's number shows its row, and Close Tab closes the window.
  ///
  /// A runtime test for the engine: Chromium's own commands would act on the
  /// page Clair hides.
  func testCommandsWithNoTab() async throws {
    let (browser, docs) = try await startWithPage("counter.html?docs")
    defer { docs.close() }
    try await createSpace("Work", in: browser)
    try await createSpace("Travel", in: browser)
    let commandBar = browser.element("clair.commandBarField")
    browser.ui.typeKey("t", modifierFlags: .command)
    try require(commandBar.waitForExistence(timeout: 10), "Cmd+T didn't open the command bar")
    browser.switcherItems[1].click()
    let onWork = await browser.waitForSpace("Work")
    XCTAssertTrue(onWork, "The click on the switcher, under the command bar, didn't show Work")
    // It must still be open once anything that would close it has run.
    try await Task.sleep(for: .seconds(1))
    XCTAssertTrue(commandBar.exists, "Work, which lists no tab, didn't open its command bar")
    let empty = await browser.waitForNoTab()
    XCTAssertTrue(empty, "Work shows or lists a tab: \(browser.tabTitles)")

    // Cmd+L opens a new tab's command bar, empty; again, it closes it.
    browser.ui.typeKey(.escape, modifierFlags: [])
    try require(commandBar.waitForNonExistence(timeout: 10), "Esc didn't close the command bar")
    browser.ui.typeKey("l", modifierFlags: .command)
    try require(commandBar.waitForExistence(timeout: 10), "Cmd+L didn't open the command bar")
    XCTAssertEqual(commandBar.value as? String ?? "", "", "Cmd+L's command bar isn't empty")
    browser.ui.typeKey("l", modifierFlags: .command)
    XCTAssertTrue(commandBar.waitForNonExistence(timeout: 10), "Cmd+L again didn't close the command bar")

    let viewMenu = browser.ui.menuBars.menuBarItems["View"]
    viewMenu.click()
    for title in ["Reload This Page", "Add Split View"] {
      let item = viewMenu.menuItems[title]
      XCTAssertTrue(item.exists, "The View menu has no \(title)")
      XCTAssertFalse(item.isEnabled, "\(title) is on with no tab")
    }
    browser.ui.typeKey(.escape, modifierFlags: [])
    let pages = try await browser.pageTargets().map(\.id).sorted()
    for (key, modifiers) in [
      ("r", [.command]), ("[", [.command]), ("]", [.command]), ("f", [.command]), ("g", [.command]),
      ("p", [.command]), ("s", [.command, .shift]), ("u", [.command, .option]), ("i", [.command, .option]),
      ("j", [.command, .option]), ("c", [.command, .option]), ("=", [.command]), ("d", [.command]),
      ("b", [.command, .shift]), ("=", [.control, .shift]),
    ] as [(String, XCUIElement.KeyModifierFlags)] {
      browser.ui.typeKey(key, modifierFlags: modifiers)
    }
    // Nothing tells that a key did nothing.
    try await Task.sleep(for: .seconds(2))
    XCTAssertTrue(browser.showsNoTab(), "A command showed a tab")
    XCTAssertEqual(browser.tabTitles, [], "A command opened a tab")
    let after = try await browser.pageTargets().map(\.id).sorted()
    XCTAssertEqual(after, pages, "A command opened or replaced a page, as DevTools")
    XCTAssertFalse(browser.element("clair.findField").exists, "Cmd+F opened find")
    XCTAssertFalse(browser.element("clair.pane.1").exists, "Add Split View made a split")
    XCTAssertFalse(browser.dialog.exists || browser.ui.sheets.firstMatch.exists, "A command opened a dialog")

    // A tab's number: an extra window on Home, whose first row is Docs.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForActiveRow("Counter docs")
    let first = try XCTUnwrap(browser.nativeWindows.first)
    browser.ui.typeKey("n", modifierFlags: .command)
    let windows = try await browser.waitForNativeWindows(2)
    let second = try XCTUnwrap(windows.first { $0.frame != first.frame }, "Can't tell the new window")
    try require(second.element("clair.commandBarField").waitForExistence(timeout: 10), "Cmd+N opened no command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("1", modifierFlags: .command)
    let shown = await second.waitForActiveRow("Counter docs")
    XCTAssertTrue(shown, "Cmd+1 with no tab didn't show the first row")

    // Cmd+W on the Space's only tab, and again on none.
    browser.ui.typeKey("w", modifierFlags: .command)
    let none = await Harness.wait(for: 15) { second.tabTitles.isEmpty && browser.showsNoTab(in: second.element) }
    XCTAssertTrue(none, "Closing the only tab didn't leave the window with no tab")
    try require(second.element("clair.commandBarField").waitForExistence(timeout: 10), "The close opened no command bar")
    let forgotten = await browser.waitForNoSwitchToTab(in: second.element)
    XCTAssertTrue(forgotten, "The command bar lists the tab that closed")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 15) { browser.nativeWindows.count == 1 }
    XCTAssertTrue(closed, "Cmd+W with no tab didn't close the window")
  }

  /// A page that asks before it closes: Chromium's confirmation makes its
  /// tab active again, so the tab shown after the close is chosen once the
  /// page agrees.
  func testClosingATabThatAsks() async throws {
    let (browser, tab) = try await startWithPage("counter.html?I")
    defer { tab.close() }
    let a = try await browser.open(counter("A"))
    let asking = try await browser.open(url("beforeunload.html"))
    let b = try await browser.open(counter("B"))
    defer {
      a.close()
      asking.close()
      b.close()
    }
    let page = "Clair leave page"
    let listed = await browser.waitForTabs { $0.starts(with: ["Counter B", page, "Counter A", "Counter I"]) }
    try require(listed, "The rows aren't B, the page that asks, A, I: \(browser.tabTitles)")
    browser.tabRow("Counter I")?.click()
    browser.tabRow(page)?.click()
    let selected = await browser.waitForActiveRow(page)
    try require(selected, "The page that asks isn't active: \(browser.activeRow ?? "none")")
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")

    browser.ui.typeKey("w", modifierFlags: .command)
    let cancel = browser.ui.buttons["Cancel"]
    try require(cancel.waitForExistence(timeout: 15), "Closing the tab didn't ask about the page")
    cancel.click()
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.activeRow, page, "Staying on the page showed another tab")

    browser.ui.typeKey("w", modifierFlags: .command)
    let leave = browser.ui.buttons["Leave"]
    try require(leave.waitForExistence(timeout: 15), "Closing the tab again didn't ask about the page")
    leave.click()
    let back = await browser.waitForActiveRow("Counter I")
    XCTAssertTrue(back, "Leaving the page didn't go back to I, where it was selected from: \(browser.activeRow ?? "none")")
    let closed = await browser.waitForTabs { $0.starts(with: ["Counter B", "Counter A", "Counter I"]) }
    XCTAssertTrue(closed, "The page that asked didn't close: \(browser.tabTitles)")
    XCTAssertEqual(browser.spaceName, "Home", "The close left the Space")
  }

  /// Closing the window, whose tabs close one by one as their unload
  /// listeners answer, shows no other Space while it closes, and leaves the
  /// Space it showed as the one a relaunch opens on: the middle of three, not
  /// the one whose tab closed last.
  func testClosingTheWindowKeepsTheSpaceLastShown() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("unload.html?home")
    home.close()
    for name in ["Work", "Travel"] {
      try await createSpace(name, in: browser)
      try await browser.open(url("unload.html?\(name.lowercased())")).close()
    }
    browser.ui.typeKey("2", modifierFlags: .control)
    let onWork = await browser.waitForSpace("Work")
    try require(onWork, "Ctrl+2 didn't show Work: \(browser.spaceName)")
    // Let session restore write the tabs.
    try await Task.sleep(for: .seconds(3))

    // The Space shown before the close: a close faster than the first poll
    // samples none.
    var shown: Set<String> = ["Work"]
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await Harness.wait(for: 30) {
      let name = browser.spaceName
      if !name.isEmpty {
        shown.insert(name)
      }
      return browser.visibleNativeWindowCount == 0
    }
    try require(closed, "Shift+Cmd+W didn't close the window")
    XCTAssertEqual(shown, ["Work"], "The sidebar showed other Spaces while the window closed")

    try await Task.sleep(for: .seconds(2))
    try await browser.quit()
    try await browser.start()
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let back = await browser.waitForSpace("Work", seconds: 60)
    XCTAssertTrue(back, "Clair came back on \(browser.spaceName), not the Space the window showed")
    for name in ["home", "work", "travel"] {
      let kept = await browser.waitForTarget("?\(name)", seconds: 30)
      XCTAssertTrue(kept, "Unload \(name) didn't come back")
    }
  }
}
