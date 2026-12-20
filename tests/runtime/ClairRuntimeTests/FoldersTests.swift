// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// The folder rows' names, from one snapshot of the window.
  var folderNames: [String] { titles(of: "clair.folderRow") }

  func folderRow(_ name: String) -> XCUIElement {
    nativeWindow.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'clair.folderRow' AND label == %@", name)).firstMatch
  }

  /// The pinned section as the sidebar lists it, from one snapshot: a
  /// folder as "[name]", each row indented by two spaces for each folder it's
  /// listed under.
  var pinnedSection: [String] { (try? nativeWindow.snapshot()).map(Self.pinnedSection) ?? [] }

  static func pinnedSection(of window: any XCUIElementSnapshot) -> [String] {
    var rows: [(title: String, frame: CGRect)] = []
    var newTab: CGFloat = .infinity
    func collect(_ element: any XCUIElementSnapshot) {
      switch element.identifier {
      case "clair.folderRow": rows.append(("[\(element.label)]", element.frame))
      case "clair.pinRow", "clair.splitRow": rows.append((element.label, element.frame))
      case "clair.newTabRow": newTab = element.frame.minY
      default: element.children.forEach(collect)
      }
    }
    collect(window)
    // A split's row may be one of Today's, below "New Tab".
    rows.removeAll { $0.frame.minY > newTab }
    let leading = rows.map(\.frame.minX).min() ?? 0
    return rows.map { title, frame in
      String(repeating: "  ", count: Int(((frame.minX - leading) / 16).rounded())) + title
    }
  }

  func waitForPinnedSection(_ seconds: TimeInterval = 15, _ condition: @escaping ([String]) -> Bool) async -> Bool {
    await Harness.wait(for: seconds) { condition(self.pinnedSection) }
  }

  /// Whether a folder's icon says it's open.
  func isFolderOpen(_ name: String) -> Bool {
    folderRow(name).descendants(matching: .any).matching(identifier: "clair.folderIcon").firstMatch.label == "Open"
  }

  /// Drags a row onto the middle of another, as onto a closed folder's row
  /// (add-tab-folders D5), onto its lower half, as onto an open folder's row
  /// (migrate-sidebar-to-appkit D6), or onto its top edge, the gap above it,
  /// with the
  /// mouse's own events at a hand's speed, as the probe's `drag` does:
  /// XCUITest's synthesized drags never start a drag in the sidebar. Skips
  /// when the runner may not post events.
  func drag(_ row: XCUIElement, onto target: XCUIElement, topEdge: Bool = false, lowerHalf: Bool = false) throws {
    let fraction = topEdge ? 0.08 : lowerHalf ? 0.8 : 0.5
    try drag(
      from: CGPoint(x: row.frame.midX, y: row.frame.midY),
      to: CGPoint(x: target.frame.midX, y: target.frame.minY + target.frame.height * fraction))
  }

  /// Drags between two points on screen with the mouse's own events, and
  /// with `escapeBeforeDrop`, presses Esc before letting go.
  func drag(from: CGPoint, to: CGPoint, escapeBeforeDrop: Bool = false) throws {
    guard CGPreflightPostEventAccess() else {
      throw XCTSkip("The test runner may not post mouse events, which drags in the sidebar need")
    }
    func post(_ type: CGEventType, _ point: CGPoint) {
      CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
        .post(tap: .cghidEventTap)
    }
    post(.mouseMoved, from)
    usleep(200_000)
    post(.leftMouseDown, from)
    usleep(300_000)
    let steps = 30
    for step in 1...steps {
      let t = CGFloat(step) / CGFloat(steps)
      post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
      usleep(16_000)
    }
    usleep(600_000)
    if escapeBeforeDrop {
      for down in [true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.post(tap: .cghidEventTap)
        usleep(100_000)
      }
      usleep(300_000)
    }
    post(.leftMouseUp, to)
  }

  /// Local State's "clair" dictionary, read while Clair isn't running.
  func clairState() throws -> [String: Any] {
    let localState = dataDirectory.appending(path: "Local State")
    let state = try JSONSerialization.jsonObject(with: Data(contentsOf: localState)) as? [String: Any]
    return state?["clair"] as? [String: Any] ?? [:]
  }

  /// Changes Local State's "clair" dictionary while Clair isn't running.
  func editClairState(_ change: (inout [String: Any]) -> Void) throws {
    let localState = dataDirectory.appending(path: "Local State")
    var state = try JSONSerialization.jsonObject(with: Data(contentsOf: localState)) as? [String: Any] ?? [:]
    var clair = state["clair"] as? [String: Any] ?? [:]
    change(&clair)
    state["clair"] = clair
    try JSONSerialization.data(withJSONObject: state).write(to: localState)
  }

  /// clair.pins' records, by ID.
  func pinRecords() throws -> [String: [String: Any]] {
    (try clairState()["pins"] as? [String: Any])?["items"] as? [String: [String: Any]] ?? [:]
  }

  /// clair.spaces' records, by ID.
  func spaceRecords() throws -> [String: [String: Any]] {
    (try clairState()["spaces"] as? [String: Any])?["spaces"] as? [String: [String: Any]] ?? [:]
  }

  /// Quits, writing Local State, and runs `body` before starting again.
  func relaunch(between body: () throws -> Void = {}) async throws {
    try await Task.sleep(for: .seconds(3))
    try await quit()
    try body()
    try await start()
    // The sleep after it lets the window settle.
    try require(nativeWindow.appears(within: 60), "Clair didn't come back")
    try await Task.sleep(for: .seconds(2))
  }

  /// Chooses an item of a row's context menu, the one on screen when the
  /// menu bar has one of the same title, as Edit › Delete.
  func chooseOnScreen(_ title: String, inMenuOf row: XCUIElement) throws {
    row.rightClick()
    let found = visibleMenuItem(title)
    try require(found != nil, "The menu has no \(title)")
    found?.click()
  }

  func visibleMenuItem(_ title: String) -> XCUIElement? {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
      if let item = ui.menuItems.matching(identifier: title).allElementsBoundByIndex.first(where: \.isHittable)
        ?? ui.menuItems.matching(NSPredicate(format: "title == %@", title)).allElementsBoundByIndex.first(where: \.isHittable)
      {
        return item
      }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    }
    return nil
  }

  /// Puts the pinned tabs titled `titles`, in that order, into the folder
  /// named `name`, by editing their records while Clair is quit, then
  /// starts it again. XCUITest's drags don't reach the sidebar on every Mac,
  /// so only `testDraggingIntoAndOutOfFolders` drags.
  func fileIntoFolder(_ titles: [String], folder name: String) async throws {
    var missing: [String] = []
    try await relaunch {
      try editClairState { clair in
        var pins = clair["pins"] as? [String: Any] ?? [:]
        var items = pins["items"] as? [String: [String: Any]] ?? [:]
        guard
          let folder = items.first(where: {
            $0.value["kind"] as? String == "group" && $0.value["name"] as? String == name
          })
        else {
          missing.append(name)
          return
        }
        for (index, title) in titles.enumerated() {
          guard
            let id = items.first(where: { $0.value["kind"] as? String == "pin" && $0.value["title"] as? String == title })?
              .key
          else {
            missing.append(title)
            continue
          }
          items[id]?["group"] = folder.key
          items[id]?["space"] = folder.value["space"]
          items[id]?["order"] = "a\(index)"
        }
        pins["items"] = items
        clair["pins"] = pins
      }
    }
    try require(missing.isEmpty, "Local State has no \(missing)")
  }

  /// New Folder in the footer's plus menu, named `name` in its field: in
  /// one press, as Arc's allows, pressing the plus button, moving onto New
  /// Folder while holding and releasing there (sidebar spec, "Opening the
  /// plus menu"). The popover isn't there before the press, so the row's
  /// place is worked out from the button's: its middle is 117 pt above the
  /// button's, past the 16 pt gap, the padding and New Space, and 60 pt
  /// towards the sidebar's leading edge is inside the popover at any
  /// sidebar width.
  func newFolderFromPlusMenu(_ name: String) throws {
    let plus = element("clair.footerNew")
    let start = plus.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.click(
      forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: -60, dy: -117)), withVelocity: .slow,
      thenHoldForDuration: 0.3)
    let field = element("clair.renameField")
    try require(field.waitForExistence(timeout: 10), "New Folder showed no name field")
    ui.typeText("\(name)\r")
  }

  /// Tabs › New Folder…, named `name` in its dialog.
  func newFolderFromTabMenu(_ name: String) throws {
    try tabMenuItem("New Folder…").click()
    try require(dialog.waitForExistence(timeout: 10), "Tabs › New Folder… opened no dialog")
    let field = element("clair.newFolderField", in: dialog)
    try require(field.waitForExistence(timeout: 5), "The New Folder dialog has no field")
    ui.typeText("\(name)\r")
  }

  /// Selects a Today tab and pins it with Cmd+D.
  func pinWithCmdD(_ title: String) async throws {
    tabRow(title)?.click()
    _ = await waitForActiveRow(title)
    ui.typeKey("d", modifierFlags: .command)
    let pinned = await waitForPins { $0.contains(title) }
    try require(pinned, "Cmd+D didn't pin \(title): \(pinTitles)")
  }
}

/// Folders in the pinned section (add-tab-folders task 3.9), driven through
/// the sidebar, the menu bar and the keyboard, and what the stores save, read
/// from Local State after quitting.
@MainActor
final class FoldersTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Opens counter pages, and waits for their rows.
  func openCounters(_ browser: Browser, _ names: [String]) async throws -> [DevToolsSession] {
    var tabs: [DevToolsSession] = []
    for name in names {
      tabs.append(try await browser.open(counter(name)))
    }
    let listed = await browser.waitForTabs { titles in names.allSatisfy { titles.contains("Counter \($0)") } }
    try require(listed, "The counters didn't open: \(browser.tabTitles)")
    return tabs
  }

  /// Creating through the plus menu and Tabs › New Folder…, renaming,
  /// closing, and the tab commands over a closed and an open folder, across
  /// a relaunch (tab-folders spec, "Creating a folder in place", "New Folder
  /// dialog", "Opening and closing a folder", "Folders after a relaunch";
  /// spaces spec, "Tab commands and folders").
  func testCreatingNamingAndClosingFolders() async throws {
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(true)
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["spec", "plan", "x"])
    defer { tabs.forEach { $0.close() } }
    try await browser.pinWithCmdD("Counter spec")
    try await browser.pinWithCmdD("Counter plan")
    try await browser.pinWithCmdD("Counter home")
    let order = ["Counter spec", "Counter plan", "Counter home"]
    _ = await browser.waitForPinnedSection { $0 == order }

    try browser.newFolderFromPlusMenu("Trip")
    let trip = await browser.waitForPinnedSection { $0 == order + ["[Trip]"] }
    try require(trip, "New Folder didn't add Trip last: \(browser.pinnedSection)")
    XCTAssertTrue(browser.isFolderOpen("Trip"), "A new folder isn't open")

    try browser.newFolderFromTabMenu("Inbox")
    let inbox = await browser.waitForPinnedSection { $0 == order + ["[Trip]", "[Inbox]"] }
    try require(inbox, "Tabs › New Folder… didn't add Inbox last: \(browser.pinnedSection)")

    try browser.choose("Rename…", inMenuOf: browser.folderRow("Inbox"))
    let field = browser.element("clair.renameField")
    try require(field.waitForExistence(timeout: 5), "Rename… opened no field")
    browser.ui.typeText("Docs\r")
    let renamed = await Harness.wait(for: 15) { browser.folderNames == ["Trip", "Docs"] }
    XCTAssertTrue(renamed, "Rename… didn't rename the folder: \(browser.folderNames)")

    // Docs' tabs, as a later launch reads them from their records.
    try await browser.fileIntoFolder(["Counter plan", "Counter spec"], folder: "Docs")
    let filed = await browser.waitForPinnedSection(30) {
      $0 == ["Counter home", "[Trip]", "[Docs]", "  Counter plan", "  Counter spec"]
    }
    try require(filed, "Docs doesn't list its tabs: \(browser.pinnedSection)")
    let x = await browser.waitForTabs(30) { $0.contains("Counter x") }
    try require(x, "X didn't come back: \(browser.tabTitles)")

    // Closed, Docs lists only the tab the window shows, also once another is
    // selected, as Arc does, and shows "•••".
    browser.pinRow("Counter plan").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter plan").isSelected }
    browser.ui.typeKey("w", modifierFlags: .command)
    _ = await browser.waitForTarget("?plan", open: false)
    browser.pinRow("Counter spec").click()
    let specOpen = await browser.waitForTarget("?spec")
    try require(specOpen, "Spec's page isn't open")
    browser.folderRow("Docs").click()
    let closed = await browser.waitForPinnedSection { $0.suffix(2) == ["[Docs]", "  Counter spec"] }
    XCTAssertTrue(closed, "The closed folder doesn't list just the tab shown: \(browser.pinnedSection)")
    browser.pinRow("Counter home").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter home").isSelected }
    XCTAssertEqual(browser.pinnedSection.suffix(2), ["[Docs]", "  Counter spec"], "Docs let go of the tab it listed")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "The folder's row says it's open")

    // The tab commands count the rows listed (spaces spec, "Tab commands and
    // folders"): from Home, the next row is Spec, past Plan's hidden one, and
    // Cmd+3 is X, in Today.
    browser.ui.typeKey(.downArrow, modifierFlags: [.command, .option])
    let next = await Harness.wait(for: 15) { browser.pinRow("Counter spec").isSelected }
    XCTAssertTrue(next, "Opt+Cmd+Down didn't go to the tab the closed folder lists")
    browser.ui.typeKey("3", modifierFlags: .command)
    let third = await browser.waitForActiveRow("Counter x")
    XCTAssertTrue(third, "Cmd+3 counted the closed folder's hidden tab")

    try await browser.relaunch()
    let back = await browser.waitForPinnedSection(30) { $0.prefix(3) == ["Counter home", "[Trip]", "[Docs]"] }
    XCTAssertTrue(back, "The folders didn't come back in place: \(browser.pinnedSection)")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "Docs came back open")
    XCTAssertTrue(browser.isFolderOpen("Trip"), "Trip came back closed")
    browser.folderRow("Docs").click()
    let both = await browser.waitForPinnedSection {
      $0 == ["Counter home", "[Trip]", "[Docs]", "  Counter plan", "  Counter spec"]
    }
    XCTAssertTrue(both, "Docs' tabs didn't come back in order: \(browser.pinnedSection)")
    // Open, Docs' tabs count from Cmd+2, and Plan, first in Docs, stays in
    // it on Ctrl+Shift+PageUp.
    browser.ui.typeKey("2", modifierFlags: .command)
    let plan = await Harness.wait(for: 15) { browser.pinRow("Counter plan").isSelected }
    XCTAssertTrue(plan, "Cmd+2 didn't count the open folder's tab")
    browser.ui.typeKey(.pageUp, modifierFlags: [.control, .shift])
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(
      browser.pinnedSection, ["Counter home", "[Trip]", "[Docs]", "  Counter plan", "  Counter spec"],
      "Plan left its folder")

    // What the stores saved, read once Clair has quit and written Local
    // State; nothing after this needs it running again.
    try await browser.quit()
    let records = try browser.pinRecords()
    let folders = records.filter { $0.value["kind"] as? String == "group" }
    XCTAssertEqual(Set(folders.values.compactMap { $0["name"] as? String }), ["Trip", "Docs"])
    let closedIDs = try browser.clairState()["closed_groups"] as? [String] ?? []
    XCTAssertTrue(closedIDs.isEmpty, "Docs, opened again, is still in clair.closed_groups: \(closedIDs)")
  }

  /// Closing and opening a folder slides its tabs in the tab list's table
  /// (migrate-sidebar-to-appkit D3), which lists the right rows once the
  /// slide ends, and keeps the rows' and the list's identifiers.
  func testAFolderSlidesClosedAndOpenInTheTable() async throws {
    executionTimeAllowance = 240
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["spec", "plan"])
    defer { tabs.forEach { $0.close() } }
    try await browser.pinWithCmdD("Counter spec")
    try await browser.pinWithCmdD("Counter plan")
    try browser.newFolderFromPlusMenu("Docs")
    _ = await browser.waitForPinnedSection { $0 == ["Counter spec", "Counter plan", "[Docs]"] }
    try await browser.fileIntoFolder(["Counter spec", "Counter plan"], folder: "Docs")
    let open = ["[Docs]", "  Counter spec", "  Counter plan"]
    let filed = await browser.waitForPinnedSection(30) { $0 == open }
    try require(filed, "Docs doesn't list its tabs: \(browser.pinnedSection)")
    XCTAssertTrue(browser.element("clair.tabList").exists, "The list has no clair.tabList")
    XCTAssertTrue(browser.folderRow("Docs").exists, "Docs' row has no clair.folderRow")
    XCTAssertTrue(browser.pinRow("Counter spec").exists, "Spec's row has no clair.pinRow")
    let today = await browser.waitForTabs(30) { !$0.isEmpty }
    XCTAssertTrue(today, "Today lists no clair.tabRow")
    // A relaunch on a Space with no open tab shows a new tab page with the
    // command bar, which covers the sidebar for XCUITest's clicks.
    let commandBar = browser.element("clair.commandBarField")
    if commandBar.waitForExistence(timeout: 3) {
      browser.ui.typeKey(.escape, modifierFlags: [])
      _ = await Harness.wait(for: 10) { !commandBar.exists }
    }
    // A closed folder keeps listing the tab the window shows.
    for name in ["spec", "plan"] {
      browser.pinRow("Counter \(name)").click()
      _ = await Harness.wait(for: 10) { browser.pinRow("Counter \(name)").isSelected }
      browser.ui.typeKey("w", modifierFlags: .command)
      let gone = await browser.waitForTarget("?\(name)", open: false)
      try require(gone, "\(name)'s page didn't close")
    }

    browser.folderRow("Docs").click()
    let closed = await browser.waitForPinnedSection { $0 == ["[Docs]"] }
    XCTAssertTrue(closed, "Closing Docs left: \(browser.pinnedSection)")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "The folder's row says it's open")
    // After the slide, the rows stay as listed.
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.pinnedSection, ["[Docs]"])

    browser.folderRow("Docs").click()
    let reopened = await browser.waitForPinnedSection { $0 == open }
    XCTAssertTrue(reopened, "Opening Docs listed: \(browser.pinnedSection)")
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.pinnedSection, open)
    XCTAssertTrue(browser.isFolderOpen("Docs"), "The folder's row says it's closed")
  }

  /// Close This Folder, Duplicate, Delete with its confirmation and Restore
  /// Last Closed Tab, Move to Space and Turn into Space (tab-folders spec).
  func testFolderMenuAndCloseThisFolder() async throws {
    // A relaunch and two Spaces' worth of menus.
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(true)
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["spec", "plan"])
    defer { tabs.forEach { $0.close() } }
    try await browser.pinWithCmdD("Counter spec")
    try await browser.pinWithCmdD("Counter plan")
    try browser.newFolderFromPlusMenu("Docs")
    _ = await browser.waitForPinnedSection { $0.last == "[Docs]" }
    try await browser.fileIntoFolder(["Counter plan", "Counter spec"], folder: "Docs")
    let filled = await browser.waitForPinnedSection(30) { $0 == ["[Docs]", "  Counter plan", "  Counter spec"] }
    try require(filled, "Docs doesn't list both tabs: \(browser.pinnedSection)")
    // Their pages come back with the session.
    let open = await browser.waitForTarget("?spec", seconds: 30)
    try require(open, "Spec's page didn't come back")

    // Open, Docs offers no Close This Folder; closed, it does while it lists a
    // tab, and closes the pages it lists alone, keeping the tabs.
    browser.pinRow("Counter plan").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter plan").isSelected }
    browser.pinRow("Counter spec").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter spec").isSelected }
    browser.folderRow("Docs").hover()
    try await Task.sleep(for: .seconds(1))
    let minus = browser.element("clair.folderClose")
    XCTAssertFalse(minus.exists, "The open folder shows Close This Folder")
    browser.folderRow("Docs").click()
    let closedDocs = await browser.waitForPinnedSection { $0 == ["[Docs]", "  Counter spec"] }
    try require(closedDocs, "Closed, Docs lists \(browser.pinnedSection)")
    browser.folderRow("Docs").hover()
    try require(minus.waitForExistence(timeout: 10), "Docs shows no Close This Folder")
    minus.click()
    let spec = await browser.waitForTarget("?spec", open: false)
    XCTAssertTrue(spec, "Close This Folder didn't close the page it listed")
    let plan = try await browser.target(endingWith: "?plan")
    XCTAssertNotNil(plan, "Close This Folder closed a page the folder didn't list")
    let emptied = await browser.waitForPinnedSection { $0 == ["[Docs]"] }
    XCTAssertTrue(emptied, "Docs still lists \(browser.pinnedSection)")
    browser.folderRow("Docs").click()
    let reopenedDocs = await browser.waitForPinnedSection { $0 == ["[Docs]", "  Counter plan", "  Counter spec"] }
    try require(reopenedDocs, "Close This Folder didn't keep the tabs: \(browser.pinnedSection)")

    // Duplicate adds a closed copy right after, its tabs not open.
    try browser.choose("Duplicate", inMenuOf: browser.folderRow("Docs"))
    let copied = await Harness.wait(for: 15) { browser.folderNames == ["Docs", "Docs"] }
    XCTAssertTrue(copied, "Duplicate didn't add a copy: \(browser.pinnedSection)")
    XCTAssertEqual(browser.pinnedSection.last, "[Docs]", "The copy isn't closed")

    // Delete asks first, then removes the folder and its tabs; Restore Last
    // Closed Tab brings it back in place, with its page.
    browser.pinRow("Counter spec").click()
    let reopenedSpec = await browser.waitForTarget("?spec")
    try require(reopenedSpec, "Selecting Spec didn't open its page")
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Docs"))
    try require(browser.dialog.waitForExistence(timeout: 10), "Deleting a folder with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    let deleted = await Harness.wait(for: 15) { browser.folderNames == ["Docs"] }
    XCTAssertTrue(deleted, "Delete Folder didn't remove the folder: \(browser.pinnedSection)")
    let closed = await browser.waitForTarget("?spec", open: false)
    XCTAssertTrue(closed, "Deleting the folder didn't close its tab's page")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let restored = await Harness.wait(for: 15) { browser.folderNames == ["Docs", "Docs"] }
    XCTAssertTrue(restored, "Restore Last Closed Tab didn't bring the folder back: \(browser.pinnedSection)")
    let reopened = await browser.waitForTarget("?spec")
    XCTAssertTrue(reopened, "Restore Last Closed Tab didn't reopen the folder's page")

    // An empty folder goes at once.
    try browser.newFolderFromPlusMenu("Ideas")
    _ = await Harness.wait(for: 10) { browser.folderNames.contains("Ideas") }
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Ideas"))
    let ideasGone = await Harness.wait(for: 10) { !browser.folderNames.contains("Ideas") }
    XCTAssertTrue(ideasGone, "Deleting an empty folder didn't happen at once")
    XCTAssertFalse(browser.dialog.exists, "Deleting an empty folder asked")

    // Move to Space › Work, then Turn into Space there.
    try await browser.createSpace("Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.folderRow("Docs").rightClick()
    // The menu's own item: the Tabs menu has one of the same title.
    let move = try XCTUnwrap(browser.visibleMenuItem("Move to Space"), "The folder's menu has no Move to Space with two Spaces")
    move.click()
    try require(browser.visibleMenuItem("Work") != nil, "Move to Space has no Work")
    browser.visibleMenuItem("Work")?.click()
    let moved = await Harness.wait(for: 15) { browser.folderNames == ["Docs"] }
    XCTAssertTrue(moved, "Move to Space didn't move one Docs out: \(browser.pinnedSection)")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    let there = await Harness.wait(for: 15) { browser.folderNames == ["Docs"] }
    XCTAssertTrue(there, "Work doesn't list the moved folder: \(browser.pinnedSection)")
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    let turned = await browser.waitForSpace("Docs")
    XCTAssertTrue(turned, "Turn into Space didn't show the new Space")
    let pins = await browser.waitForPinnedSection { $0 == ["Counter plan", "Counter spec"] }
    XCTAssertTrue(pins, "The new Space's pinned tabs aren't the folder's: \(browser.pinnedSection)")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    XCTAssertTrue(browser.folderNames.isEmpty, "The folder stayed in Work")
  }

  /// Deleting a Space whose only item is an empty folder asks, and removes
  /// the folder (spaces spec, "Deleting a Space").
  func testDeletingASpaceRemovesItsFolders() async throws {
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    try await browser.createSpace("Work")
    browser.element("clair.spaceHeader").rightClick()
    let newFolder = browser.ui.menuItems["New Folder"]
    try require(newFolder.appears(within: 5), "The header's menu has no New Folder")
    newFolder.click()
    try require(browser.element("clair.renameField").waitForExistence(timeout: 10), "New Folder showed no field")
    browser.ui.typeText("Ideas\r")
    _ = await Harness.wait(for: 10) { browser.folderNames == ["Ideas"] }
    browser.element("clair.spaceHeader").rightClick()
    browser.ui.menuItems["Delete Space"].click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Deleting a Space with a folder didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    _ = await browser.waitForSpace("Home")
    // What the stores saved, read once Clair has quit and written Local State.
    try await browser.quit()
    let records = try browser.pinRecords()
    XCTAssertFalse(
      records.values.contains { $0["name"] as? String == "Ideas" }, "The deleted Space's folder is still saved")
  }

  /// Each item is its own record (add-tab-folders D1): a pin moving up a row
  /// rewrites only its own record and keeps its place across a relaunch, a
  /// folder moving to another Space rewrites its record and its pins', and a
  /// pinned tab whose folder's record is gone lists at its Space's top level.
  /// Placing keys in any order is scripts/engine/order-key.test.sh's.
  func testFolderRecords() async throws {
    executionTimeAllowance = 420
    try Harness.setRestoreWindows(false)
    let (browser, first) = try await startWithPage("counter.html?end1")
    defer { first.close() }
    let tabs = try await openCounters(browser, ["end2", "end3", "end4"])
    defer { tabs.forEach { $0.close() } }
    for name in ["end1", "end2", "end3", "end4"] {
      try await browser.pinWithCmdD("Counter \(name)")
    }

    // A folder of two pins moved to another Space: its record and its pins'.
    try browser.newFolderFromPlusMenu("Trip")
    _ = await Harness.wait(for: 10) { browser.folderNames == ["Trip"] }
    try await browser.fileIntoFolder(["Counter end1", "Counter end2"], folder: "Trip")
    let filed = await browser.waitForPinnedSection(30) {
      $0 == ["Counter end3", "Counter end4", "[Trip]", "  Counter end1", "  Counter end2"]
    }
    try require(filed, "Trip doesn't hold End 1 and 2: \(browser.pinnedSection)")
    try await browser.createSpace("Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let beforeMove = try await recordsAfterRelaunch(browser)

    // End 4 up a row, then Trip to Work.
    browser.pinRow("Counter end4").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter end4").isSelected }
    browser.ui.typeKey(.pageUp, modifierFlags: [.control, .shift])
    let up = await browser.waitForPinnedSection { $0.prefix(2) == ["Counter end4", "Counter end3"] }
    try require(up, "Ctrl+Shift+PageUp didn't move End 4 up: \(browser.pinnedSection)")
    browser.folderRow("Trip").rightClick()
    browser.visibleMenuItem("Move to Space")?.click()
    try require(browser.visibleMenuItem("Work") != nil, "Move to Space has no Work")
    browser.visibleMenuItem("Work")?.click()
    _ = await Harness.wait(for: 10) { browser.folderNames.isEmpty }
    // The records as saved, then, for the end, the folder's record removed
    // in the same relaunch.
    var afterMove: [String: [String: Any]] = [:]
    try await browser.relaunch {
      afterMove = try browser.pinRecords()
      try browser.editClairState { clair in
        var pins = clair["pins"] as? [String: Any] ?? [:]
        var items = pins["items"] as? [String: Any] ?? [:]
        for (id, value) in items where (value as? [String: Any])?["kind"] as? String == "group" {
          items[id] = nil
        }
        pins["items"] = items
        clair["pins"] = pins
      }
    }
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let kept = await browser.waitForPinnedSection(30) { $0 == ["Counter end4", "Counter end3"] }
    XCTAssertTrue(kept, "Home's pins didn't keep their order: \(browser.pinnedSection)")
    let workID = try XCTUnwrap(try browser.spaceRecords().first { $0.value["name"] as? String == "Work" }?.key)
    let changes = changed(beforeMove, afterMove)
    let moved = changes.filter { afterMove[$0]?["space"] as? String == workID }
    XCTAssertEqual(moved.count, 3, "Moving a folder of two pins rewrote \(moved.count) of its records")
    let others = changes.subtracting(moved).compactMap { afterMove[$0]?["url"] as? String }
    XCTAssertEqual(others.count, 1, "Moving End 4 rewrote \(others.count) records")
    XCTAssertTrue(others.allSatisfy { $0.hasSuffix("?end4") }, "Moving End 4 rewrote \(others)")

    // A pinned tab whose folder's record is gone lists at its Space's top
    // level.
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    let loose = await browser.waitForPinnedSection { $0 == ["Counter end1", "Counter end2"] }
    XCTAssertTrue(loose, "The folder's tabs aren't at Work's top level: \(browser.pinnedSection)")
  }

  /// Relaunches and returns clair.pins' records as saved.
  func recordsAfterRelaunch(_ browser: Browser) async throws -> [String: [String: Any]] {
    var records: [String: [String: Any]] = [:]
    try await browser.relaunch { records = try browser.pinRecords() }
    return records
  }

  /// The records that differ between two reads.
  func changed(_ before: [String: [String: Any]], _ after: [String: [String: Any]]) -> Set<String> {
    Set(after.keys).union(before.keys).filter {
      !NSDictionary(dictionary: before[$0] ?? [:]).isEqual(to: after[$0] ?? [:])
    }
  }

  /// Dragging into, within and out of folders, and reordering folders and
  /// Spaces (tab-folders spec, "Dragging tabs into a folder", "Dragging tabs
  /// out of a folder", "Reordering folders"; add-tab-folders D12). It drags
  /// with the mouse's own events, and skips where the runner may not post them.
  func testDraggingIntoAndOutOfFolders() async throws {
    // Before launching, so a runner that may not post events skips at once.
    guard CGPreflightPostEventAccess() else {
      throw XCTSkip("The test runner may not post mouse events, which drags in the sidebar need")
    }
    executionTimeAllowance = 300
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    let tabs = try await openCounters(browser, ["spec", "plan", "note"])
    defer { tabs.forEach { $0.close() } }
    try await browser.pinWithCmdD("Counter home")
    try browser.newFolderFromPlusMenu("Docs")
    _ = await browser.waitForPinnedSection { $0 == ["Counter home", "[Docs]"] }

    // On the open folder's row, its lower half: the folder's first tab, with
    // its page.
    try browser.drag(try XCTUnwrap(browser.tabRow("Counter spec")), onto: browser.folderRow("Docs"), lowerHalf: true)
    let onRow = await browser.waitForPinnedSection { $0 == ["Counter home", "[Docs]", "  Counter spec"] }
    try require(onRow, "A drop on Docs' row didn't pin into it: \(browser.pinnedSection)")
    let kept = try await browser.target(endingWith: "?spec")
    XCTAssertNotNil(kept, "Pinning into the folder closed the page")
    try browser.drag(try XCTUnwrap(browser.tabRow("Counter plan")), onto: browser.folderRow("Docs"), lowerHalf: true)
    let firstIn = await browser.waitForPinnedSection {
      $0 == ["Counter home", "[Docs]", "  Counter plan", "  Counter spec"]
    }
    XCTAssertTrue(firstIn, "The second drop isn't Docs' first tab: \(browser.pinnedSection)")

    // A drop on the row of a closed folder that lists nothing lands in it too,
    // and it then lists the tab, which the window shows.
    browser.pinRow("Counter home").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter home").isSelected }
    browser.folderRow("Docs").click()
    let listsNothing = await browser.waitForPinnedSection { $0 == ["Counter home", "[Docs]"] }
    XCTAssertTrue(listsNothing, "Closed from another tab, Docs lists \(browser.pinnedSection)")
    try browser.drag(try XCTUnwrap(browser.tabRow("Counter note")), onto: browser.folderRow("Docs"))
    let listsNote = await browser.waitForPinnedSection { $0 == ["Counter home", "[Docs]", "  Counter note"] }
    XCTAssertTrue(listsNote, "The closed folder doesn't list the tab dropped on it: \(browser.pinnedSection)")
    browser.folderRow("Docs").click()
    let closedDrop = await browser.waitForPinnedSection {
      $0 == ["Counter home", "[Docs]", "  Counter note", "  Counter plan", "  Counter spec"]
    }
    XCTAssertTrue(closedDrop, "A drop on the closed folder didn't land in it: \(browser.pinnedSection)")

    // A folder's tab dragged above the folder leaves it.
    try browser.drag(browser.pinRow("Counter note"), onto: browser.folderRow("Docs"), topEdge: true)
    let out = await browser.waitForPinnedSection {
      $0 == ["Counter home", "Counter note", "[Docs]", "  Counter plan", "  Counter spec"]
    }
    XCTAssertTrue(out, "Dragging Note above Docs didn't take it out: \(browser.pinnedSection)")

    // Into Today, below the divider, it's unpinned with its page.
    try browser.drag(browser.pinRow("Counter spec"), onto: browser.element("clair.newTabRow"))
    let today = await browser.waitForTabs { $0.contains("Counter spec") }
    XCTAssertTrue(today, "Dragging Spec into Today didn't unpin it: \(browser.tabTitles)")

    // The folder reorders above Home, with its tabs, and stays put when
    // dropped below the divider.
    try browser.drag(browser.folderRow("Docs"), onto: browser.pinRow("Counter home"), topEdge: true)
    let reordered = await browser.waitForPinnedSection { $0.first == "[Docs]" }
    XCTAssertTrue(reordered, "Docs didn't move above Home: \(browser.pinnedSection)")
    let section = browser.pinnedSection
    try browser.drag(browser.folderRow("Docs"), onto: try XCTUnwrap(browser.tabRow("Counter spec")))
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.pinnedSection, section, "Docs moved below the divider")

    // Reordering Spaces rewrites only the Space that moved.
    try await browser.createSpace("Work")
    let spacesBefore = try await spaceRecordsAfterRelaunch(browser)
    let items = browser.switcherItems
    try require(items.count == 2, "The switcher doesn't show two Spaces")
    let from = CGPoint(x: items[1].frame.midX, y: items[1].frame.midY)
    let to = CGPoint(x: items[0].frame.minX + items[0].frame.width * 0.2, y: items[0].frame.midY)
    // Esc before letting go cancels the drag (spaces spec, "Reordering
    // Spaces").
    try browser.drag(from: from, to: to, escapeBeforeDrop: true)
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.switcherItems.map(\.label), ["Home", "Work"], "Esc didn't cancel dragging a Space")
    try browser.drag(from: from, to: to)
    _ = await Harness.wait(for: 10) { browser.spacesMenuSpaces.first == "Work" }
    let spacesAfter = try await spaceRecordsAfterRelaunch(browser)
    XCTAssertEqual(browser.spacesMenuSpaces, ["Work", "Home"], "The Spaces' order didn't survive the relaunch")
    let workID = try XCTUnwrap(spacesAfter.first { $0.value["name"] as? String == "Work" }?.key)
    XCTAssertEqual(changed(spacesBefore, spacesAfter), [workID], "Reordering rewrote other Spaces")
  }

  /// Relaunches and returns clair.spaces' records as saved.
  func spaceRecordsAfterRelaunch(_ browser: Browser) async throws -> [String: [String: Any]] {
    var records: [String: [String: Any]] = [:]
    try await browser.relaunch { records = try browser.spaceRecords() }
    return records
  }

  /// Profile IDs (add-tab-folders D13): one per profile in clair.profiles,
  /// kept across launches, saved by the Spaces and favorites in place of
  /// directories, dropped with the profile, and an entry for a missing
  /// directory dropped at the next launch.
  func testProfileIDs() async throws {
    // Three relaunches.
    executionTimeAllowance = 420
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?home")
    defer { home.close() }
    try browser.openProfilesPage()
    try await browser.addProfile("Work")
    browser.ui.windows["Profiles"].typeKey("w", modifierFlags: .command)
    browser.nativeWindow.click()
    try await browser.createSpace("Work", profile: "Work")
    let fav = try await browser.open(counter("fav"))
    _ = await browser.waitForTabs { $0.contains("Counter fav") }
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    _ = await browser.waitForFavorites { $0 == ["Counter fav"] }
    fav.close()

    try await browser.relaunch()
    let profiles = try browser.clairState()["profiles"] as? [String: String] ?? [:]
    XCTAssertEqual(profiles.count, 2, "clair.profiles hasn't one entry per profile: \(profiles)")
    let directories = Set(profiles.values)
    XCTAssertTrue(directories.contains("Default"), "The default profile has no ID: \(profiles)")
    let spaces = try browser.spaceRecords()
    for (_, space) in spaces {
      let profile = space["profile"] as? String ?? ""
      XCTAssertNotNil(profiles[profile], "A Space saves \(profile), not a profile ID")
    }
    let favorites = try browser.pinRecords().values.filter { $0["profile"] != nil }
    XCTAssertEqual(favorites.count, 1)
    XCTAssertNotNil(profiles[favorites.first?["profile"] as? String ?? ""], "The favorite doesn't save a profile ID")
    let workDirectory = try XCTUnwrap(profiles.first { $0.value != "Default" }?.value)
    XCTAssertFalse(
      spaces.values.contains { $0["profile"] as? String == workDirectory }, "clair.spaces names a profile directory")

    // Work still uses its profile, and its favorite comes back there.
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    try require(work, "Ctrl+2 didn't show Work")
    let favoriteBack = await browser.waitForFavorites { $0 == ["Counter fav"] }
    XCTAssertTrue(favoriteBack, "Work's profile's favorite didn't come back: \(browser.favoriteTitles)")

    // Read while Clair is quit, the IDs it saved at quitting are the ones it
    // launched with. Then an entry for a directory that doesn't exist is
    // dropped at launch, checked with the removed profile's below.
    try await browser.relaunch {
      let again = try browser.clairState()["profiles"] as? [String: String] ?? [:]
      XCTAssertEqual(again, profiles, "The profile IDs changed across a relaunch")
      try browser.editClairState { clair in
        var profiles = clair["profiles"] as? [String: String] ?? [:]
        profiles["0f0e0d0c-0b0a-4908-8706-050403020100"] = "Profile 99"
        clair["profiles"] = profiles
      }
    }

    // Removing Work's Space and then its profile drops its entry.
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    browser.element("clair.spaceHeader").rightClick()
    browser.ui.menuItems["Delete Space"].click()
    if browser.dialog.waitForExistence(timeout: 5) {
      browser.dialogButton("clair.dialogDefault").click()
    }
    _ = await browser.waitForSpace("Home")
    try browser.openProfilesPage()
    browser.profileRow("Work")?.click()
    browser.settingsElement("clair.profilesRemove").click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Remove didn't ask")
    let field = browser.dialogElement("clair.deleteProfileName")
    field.click()
    field.typeText("Work")
    browser.dialogElement("clair.dialogDefault").click()
    _ = await Harness.wait(for: 30) { browser.profileRow("Work") == nil }
    try await browser.relaunch()
    let remaining = try browser.clairState()["profiles"] as? [String: String] ?? [:]
    XCTAssertEqual(
      Array(remaining.values), ["Default"],
      "The removed profile's entry, or the one for a missing directory, stayed: \(remaining)")
  }
}

/// Folders in folders, and what a closed folder lists (nest-tab-folders),
/// from records written into Local State while Clair is quit.
@MainActor
final class NestedFoldersTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// clair.pins' records, made one by one, each after the last in its folder.
  struct Records {
    private(set) var items: [String: [String: Any]] = [:]

    private mutating func add(_ record: [String: Any], in folder: String?) -> String {
      let id = String(format: "00000000-0000-4000-8000-%012d", items.count + 1)
      var record = record
      if let folder { record["group"] = folder }
      record["order"] = record["order"] ?? "a\(items.values.filter { $0["group"] as? String == folder }.count)"
      items[id] = record
      return id
    }

    @discardableResult
    mutating func folder(_ name: String, in folder: String? = nil) -> String {
      add(["kind": "group", "name": name], in: folder)
    }

    @discardableResult
    mutating func pin(_ title: String, _ url: String, in folder: String? = nil) -> String {
      add(["kind": "pin", "title": title, "url": url], in: folder)
    }

    mutating func split(_ panes: [(title: String, url: String)], in folder: String? = nil) {
      let split = add(["kind": "split", "ratio": 0.5], in: folder)
      for (index, pane) in panes.enumerated() {
        let id = add(["kind": "pin", "title": pane.title, "url": pane.url], in: nil)
        items[id]?["order"] = nil
        items[id]?["split"] = split
        items[id]?["index"] = index
      }
    }

    /// Puts the folder `id` in another, which may hold it.
    mutating func move(_ id: String, into folder: String) { items[id]?["group"] = folder }
  }

  private func write(_ records: Records, closed: [String], in browser: Browser) throws {
    let space = try XCTUnwrap(try browser.spaceRecords().first { $0.value["name"] as? String == "Home" }?.key)
    try browser.editClairState { clair in
      clair["pins"] = ["version": 1, "items": records.items.mapValues { record in
        // A split's pin names its split, not a place.
        record["split"] == nil ? record.merging(["space": space]) { old, _ in old } : record
      }]
      clair["closed_groups"] = closed
    }
  }

  /// Starts Clair with the page "Counter home" in Today, and `records` as its
  /// pinned section.
  private func start(
    with records: Records, closed: [String] = [], arguments: [String] = []
  ) async throws -> Browser {
    try Harness.setRestoreWindows(true)
    let (browser, home) = try await startWithPage("counter.html?home", arguments: arguments)
    home.close()
    try await Task.sleep(for: .seconds(3))
    try await browser.quit()
    try write(records, closed: closed, in: browser)
    try await browser.start(arguments: arguments)
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let back = await browser.waitForTabs(30) { $0.contains("Counter home") }
    try require(back, "Counter home didn't come back: \(browser.tabTitles)")
    return browser
  }

  private func expect(
    _ section: [String], in browser: Browser, _ message: String, file: StaticString = #filePath, line: UInt = #line
  ) async {
    let listed = await browser.waitForPinnedSection { $0 == section }
    XCTAssertTrue(listed, "\(message): \(browser.pinnedSection)", file: file, line: line)
  }

  private func select(_ title: String, in browser: Browser) async throws {
    browser.pinRow(title).click()
    let selected = await Harness.wait(for: 15) { browser.pinRow(title).isSelected }
    try require(selected, "\(title) isn't selected: \(browser.pinnedSection)")
  }

  private func selectHome(in browser: Browser) async throws {
    browser.tabRow("Counter home")?.click()
    let selected = await browser.waitForActiveRow("Counter home")
    try require(selected, "Counter home isn't selected: \(browser.activeRow ?? "none")")
  }

  /// Makes the tab whose URL ends with `suffix` active, as the tab switcher or
  /// the command bar does, without its row.
  private func switchTo(_ suffix: String, in browser: Browser) async throws {
    let target = try await browser.target(endingWith: suffix)
    let session = try await browser.browserSession()
    defer { session.close() }
    _ = try await session.send("Target.activateTarget", ["targetId": try XCTUnwrap(target).id])
  }

  /// D1: a store without nesting lists and saves as before; nested folders
  /// load in their folders; and a folder whose outer folder is missing, two
  /// that hold each other, and an eighth go to the top level.
  func testLoadingNestedFolders() async throws {
    executionTimeAllowance = 420
    var flat = Records()
    let trip = flat.folder("Trip")
    flat.pin("Flights", counter("flights"), in: trip)
    flat.pin("Hotels", counter("hotels"), in: trip)
    flat.pin("Mail", counter("mail"))
    let browser = try await start(with: flat)
    await expect(["[Trip]", "  Flights", "  Hotels", "Mail"], in: browser, "A store without nesting lists")
    // Another pin saves the store.
    try await browser.pinWithCmdD("Counter home")

    var nested = Records()
    let outer = nested.folder("Outer")
    let inner = nested.folder("Inner", in: outer)
    nested.pin("Deep", counter("deep"), in: inner)
    let orphan = nested.folder("Orphan")
    nested.move(orphan, into: "00000000-0000-4000-8000-999999999999")
    let first = nested.folder("Loop 1")
    let second = nested.folder("Loop 2")
    nested.move(first, into: second)
    nested.move(second, into: first)
    nested.pin("Looped", counter("looped"), in: second)
    var saved: [String: [String: Any]] = [:]
    try await browser.relaunch {
      saved = try browser.pinRecords()
      try write(nested, closed: [], in: browser)
    }
    let space = try XCTUnwrap(saved.values.compactMap { $0["space"] as? String }.first)
    for (id, record) in flat.items {
      XCTAssertEqual(
        NSDictionary(dictionary: saved[id] ?? [:]),
        NSDictionary(dictionary: record.merging(["space": space]) { old, _ in old }), "Saving changed a record")
    }
    let top = await browser.waitForPinnedSection(30) { $0.contains("    Deep") && $0.contains("  Looped") }
    XCTAssertTrue(top, "The nested store lists \(browser.pinnedSection)")
    let section = browser.pinnedSection
    XCTAssertEqual(section.filter { $0.hasPrefix("[") }.sorted(), ["[Loop 1]", "[Loop 2]", "[Orphan]", "[Outer]"])
    XCTAssertEqual(
      section.firstIndex(of: "[Outer]").map { Array(section[($0 + 1)...].prefix(2)) }, ["  [Inner]", "    Deep"])

    var chain = Records()
    var last: String?
    for depth in 1...8 { last = chain.folder("\(depth)", in: last) }
    chain.pin("Eighth", counter("eighth"), in: last)
    try await browser.relaunch { try write(chain, closed: [], in: browser) }
    // The eighth, with its pin, at the top level, beside the first.
    let seven = (1...7).map { String(repeating: "  ", count: $0 - 1) + "[\($0)]" }
    let eighth = ["[8]", "  Eighth"]
    let placed = await browser.waitForPinnedSection(30) { $0 == seven + eighth || $0 == eighth + seven }
    XCTAssertTrue(placed, "Eight folders deep lists \(browser.pinnedSection)")
  }

  /// spaces spec, "Tab commands and folders": the rows of open folders at
  /// every depth, in the sidebar's order, and a tab moving past a folder.
  func testTabCommandsInNestedFolders() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    records.pin("Counter s", counter("s"), in: docs)
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter t", counter("t"), in: drafts)
    let browser = try await start(with: records)
    let section = ["[Docs]", "  Counter s", "  [Drafts]", "    Counter t"]
    await expect(section, in: browser, "The nested folder lists")
    try await select("Counter s", in: browser)
    browser.ui.typeKey(.downArrow, modifierFlags: [.command, .option])
    let next = await Harness.wait(for: 15) { browser.pinRow("Counter t").isSelected }
    XCTAssertTrue(next, "Opt+Cmd+Down didn't go into the nested folder")
    browser.ui.typeKey("1", modifierFlags: .command)
    let first = await Harness.wait(for: 15) { browser.pinRow("Counter s").isSelected }
    XCTAssertTrue(first, "Cmd+1 isn't the outer folder's tab")
    browser.ui.typeKey("2", modifierFlags: .command)
    let second = await Harness.wait(for: 15) { browser.pinRow("Counter t").isSelected }
    XCTAssertTrue(second, "Cmd+2 isn't the nested folder's tab")
    browser.ui.typeKey("3", modifierFlags: .command)
    let third = await browser.waitForActiveRow("Counter home")
    XCTAssertTrue(third, "Cmd+3 isn't the first Today tab")

    // S past Drafts and back, staying in Docs.
    try await select("Counter s", in: browser)
    browser.ui.typeKey(.pageDown, modifierFlags: [.control, .shift])
    await expect(["[Docs]", "  [Drafts]", "    Counter t", "  Counter s"], in: browser, "Moved down, S is")
    browser.ui.typeKey(.pageDown, modifierFlags: [.control, .shift])
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.pinnedSection.last, "  Counter s", "S left its folder")
    browser.ui.typeKey(.pageUp, modifierFlags: [.control, .shift])
    await expect(section, in: browser, "Moved up, S is")

    // Closed from another tab, Docs lists neither, though both pages are
    // open, and the commands pass over them.
    let last = try await browser.open(counter("last"))
    defer { last.close() }
    let lastShown = await browser.waitForActiveRow("Counter last")
    try require(lastShown, "Counter last isn't selected: \(browser.activeRow ?? "none")")
    browser.folderRow("Docs").click()
    await expect(["[Docs]"], in: browser, "Closed, Docs lists")
    let firstToday = try XCTUnwrap(browser.tabTitles.first)
    let other = try XCTUnwrap(browser.tabTitles.last)
    browser.tabRow(other)?.click()
    _ = await browser.waitForActiveRow(other)
    browser.ui.typeKey("1", modifierFlags: .command)
    let firstActive = await browser.waitForActiveRow(firstToday)
    XCTAssertTrue(firstActive, "Cmd+1 isn't the first Today tab: \(browser.activeRow ?? "none")")
    let open = try await browser.target(endingWith: "?t")
    XCTAssertNotNil(open, "Closing the folder closed a page")
  }

  /// tab-folders spec, "What a closed folder lists", "Close This Folder" and
  /// "Opening a folder that lists the shown tab".
  func testWhatAClosedFolderLists() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    records.pin("Counter spec", counter("spec"), in: docs)
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    let browser = try await start(with: records)
    let open = ["[Docs]", "  Counter spec", "  [Drafts]", "    Counter plan"]
    await expect(open, in: browser, "Open, Docs lists")
    try await select("Counter plan", in: browser)
    try await select("Counter spec", in: browser)

    // The tab the window shows, also once another is selected.
    browser.folderRow("Docs").click()
    await expect(["[Docs]", "  Counter spec"], in: browser, "Closed on Spec, Docs lists")
    try await selectHome(in: browser)
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.pinnedSection, ["[Docs]", "  Counter spec"], "Docs let go of Spec")
    let icon = browser.folderRow("Docs").descendants(matching: .any).matching(identifier: "clair.folderIcon").firstMatch
    XCTAssertEqual(icon.label, "Closed, with open tabs")

    // Closed from another tab, nothing, with both pages open and no −.
    browser.folderRow("Docs").click()
    await expect(open, in: browser, "Opened, Docs lists")
    browser.folderRow("Docs").click()
    await expect(["[Docs]"], in: browser, "Closed from Home, Docs lists")
    XCTAssertEqual(icon.label, "Closed")
    browser.folderRow("Docs").hover()
    try await Task.sleep(for: .seconds(1))
    XCTAssertFalse(browser.element("clair.folderClose").exists, "A folder that lists nothing shows −")
    for name in ["?spec", "?plan"] {
      let page = try await browser.target(endingWith: name)
      XCTAssertNotNil(page, "Closing the folder closed \(name)")
    }

    // A tab deeper in, shown from elsewhere: listed right under Docs.
    try await switchTo("?plan", in: browser)
    await expect(["[Docs]", "  Counter plan"], in: browser, "Switched to Plan, Docs lists")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "Switching to Plan opened Docs")

    // A click opens a folder that lists the shown tab.
    browser.folderRow("Docs").click()
    await expect(open, in: browser, "A click on Docs lists")
    browser.folderRow("Docs").click()
    await expect(["[Docs]", "  Counter plan"], in: browser, "Closed on Plan, Docs lists")

    // − closes Plan's page, not Spec's, and both tabs stay.
    browser.folderRow("Docs").hover()
    let minus = browser.element("clair.folderClose")
    try require(minus.waitForExistence(timeout: 10), "Docs shows no Close This Folder")
    minus.click()
    let closed = await browser.waitForTarget("?plan", open: false)
    XCTAssertTrue(closed, "Close This Folder left Plan's page open")
    await expect(["[Docs]"], in: browser, "Emptied, Docs lists")
    let spec = try await browser.target(endingWith: "?spec")
    XCTAssertNotNil(spec, "Close This Folder closed a page Docs didn't list")

    // A listed page that closes leaves the list.
    try await switchTo("?spec", in: browser)
    await expect(["[Docs]", "  Counter spec"], in: browser, "Switched to Spec, Docs lists")
    browser.ui.typeKey("w", modifierFlags: .command)
    await expect(["[Docs]"], in: browser, "With Spec's page closed, Docs lists")
    browser.folderRow("Docs").click()
    await expect(open, in: browser, "Both tabs are where they were")
  }

  /// tab-folders spec, "The popover beside a closed folder"
  /// (add-folder-hover-list): resting on a closed folder shows its tabs, at
  /// any depth; typing and Return show one, which the folder, still closed,
  /// then lists; × and − act and leave the popover open; Esc gives the
  /// keyboard back to the page's field; an open folder shows none.
  func testAClosedFoldersPopover() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    records.pin("Counter spec", counter("spec"), in: docs)
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    records.pin("Counter kiwi", counter("kiwi"), in: docs)
    let browser = try await start(with: records, closed: [docs])
    await expect(["[Docs]"], in: browser, "Closed, Docs lists")
    let field = browser.ui.descendants(matching: .any).matching(identifier: "clair.folderPopoverField").firstMatch
    let rows = browser.ui.descendants(matching: .any).matching(identifier: "clair.folderPopoverRow")
    func popoverTitles() -> [String] { rows.allElementsBoundByIndex.map(\.label) }
    // Off the row first: resting on it again needs the pointer to arrive.
    func showPopover(_ message: String) async throws {
      browser.element("clair.newTabRow").hover()
      browser.folderRow("Docs").hover()
      try require(field.waitForExistence(timeout: 10), message)
    }

    // Its tabs, flat, in the sidebar's order.
    try await showPopover("Resting on Docs showed no popover")
    let listed = await Harness.wait(for: 10) { popoverTitles() == ["Counter spec", "Counter plan", "Counter kiwi"] }
    XCTAssertTrue(listed, "The popover lists \(popoverTitles())")

    // The field has the keyboard: typing searches, and Return shows the tab.
    browser.ui.typeText("ki")
    let searched = await Harness.wait(for: 10) { popoverTitles() == ["Counter kiwi"] }
    XCTAssertTrue(searched, "Searching \"ki\" lists \(popoverTitles())")
    browser.ui.typeKey(.return, modifierFlags: [])
    let kiwi = await browser.waitForTarget("?kiwi")
    try require(kiwi, "Return didn't open Kiwi's page")
    let gone = await Harness.wait(for: 10) { !field.exists }
    XCTAssertTrue(gone, "The popover stayed after Return")
    await expect(["[Docs]", "  Counter kiwi"], in: browser, "Docs, still closed, lists")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "Choosing a tab opened Docs")

    // × removes a tab, − closes the selected one's page, and it stays.
    try await showPopover("Docs showed no popover again")
    let plan = rows.matching(NSPredicate(format: "label == 'Counter plan'")).firstMatch
    plan.hover()
    let remove = browser.ui.descendants(matching: .any).matching(identifier: "clair.folderPopoverRemove").firstMatch
    try require(remove.waitForExistence(timeout: 10), "Plan's row shows no ×")
    remove.click()
    let removed = await Harness.wait(for: 10) { popoverTitles() == ["Counter spec", "Counter kiwi"] }
    XCTAssertTrue(removed, "× left \(popoverTitles())")
    XCTAssertTrue(field.exists, "× closed the popover")
    let kiwiRow = rows.matching(NSPredicate(format: "label == 'Counter kiwi'")).firstMatch
    kiwiRow.hover()
    let close = browser.ui.descendants(matching: .any).matching(identifier: "clair.folderPopoverClose").firstMatch
    try require(close.waitForExistence(timeout: 10), "The selected Kiwi's row shows no −")
    close.click()
    let closed = await browser.waitForTarget("?kiwi", open: false)
    XCTAssertTrue(closed, "− didn't close Kiwi's page")
    XCTAssertTrue(field.exists, "− closed the popover")
    XCTAssertEqual(popoverTitles(), ["Counter spec", "Counter kiwi"], "− removed Kiwi")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let escaped = await Harness.wait(for: 10) { !field.exists }
    XCTAssertTrue(escaped, "Esc didn't close the popover")

    // Esc gives the keyboard back to the page's field it was in.
    try await selectHome(in: browser)
    let home = try await browser.session(endingWith: "?home")
    defer { home.close() }
    // A click in the page gives it the keyboard, as selecting its row doesn't
    // always; then the field takes the page's focus.
    browser.cardPoint(0.5, 0.8).click()
    let pageHasKeyboard = await Harness.wait(for: 10) { try await home.evaluate("document.hasFocus()") as? Bool == true }
    try require(pageHasKeyboard, "A click in Home's page didn't give it the keyboard")
    _ = try await home.evaluate(
      "document.body.insertAdjacentHTML('beforeend', '<input id=note>'); document.getElementById('note').focus()")
    browser.ui.typeText("a")
    let before = await Harness.wait(for: 10) {
      try await home.evaluate("document.getElementById('note').value") as? String == "a"
    }
    try require(before, "Before the popover, typing didn't reach the page's field")
    try await showPopover("Docs showed no popover over Home")
    browser.ui.typeKey(.escape, modifierFlags: [])
    _ = await Harness.wait(for: 10) { !field.exists }
    // The pointer is still on the row: no popover until it leaves. (It came
    // back as the keyboard passed from the panel to the window, which ended
    // the row's hover for a moment.)
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertFalse(field.exists, "The popover came back after Esc with the pointer on the row")
    browser.ui.typeText("hi")
    let typed = await Harness.wait(for: 10) {
      try await home.evaluate("document.getElementById('note').value") as? String == "ahi"
    }
    let value = try await home.evaluate("document.getElementById('note').value") as? String
    XCTAssertTrue(typed, "After Esc, typing didn't reach the page's field, which holds \(value ?? "nothing")")

    // An open folder shows none.
    browser.folderRow("Docs").click()
    _ = await Harness.wait(for: 10) { browser.isFolderOpen("Docs") }
    browser.folderRow("Docs").hover()
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertFalse(field.exists, "An open folder showed its popover")
  }

  /// tab-folders spec, "A closed folder keeps a playing or recording tab
  /// listed", with Chromium's fake camera, which macOS doesn't ask about.
  func testAClosedFolderListsPlayingAndRecordingTabs() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let media = records.folder("Media")
    let song = "Clair runtime audio page"
    records.pin(song, url("audio.html"), in: media)
    records.pin("Counter call", counter("call"), in: media)
    let browser = try await start(with: records, arguments: ["--use-fake-device-for-media-stream"])
    // Allowed here rather than with Chromium's fake prompt, which leaves the
    // tab without its recording indicator.
    let permissions = try await browser.browserSession()
    defer { permissions.close() }
    _ = try await permissions.send(
      "Browser.grantPermissions", ["permissions": ["videoCapture"], "origin": fixture.baseURL])
    await expect(["[Media]", "  \(song)", "  Counter call"], in: browser, "Media lists")
    try await select(song, in: browser)
    let audio = try await browser.session(endingWith: "audio.html")
    defer { audio.close() }
    try await select("Counter call", in: browser)
    let call = try await browser.session(endingWith: "?call")
    defer { call.close() }
    try await selectHome(in: browser)

    // Playing as the folder closes.
    let state = try await audio.evaluate("startTone()") as? String
    try require(state == "running", "The tone didn't start: \(state ?? "nil")")
    let plays = await Harness.wait(for: 15) { browser.element("clair.tabSpeaker").exists }
    XCTAssertTrue(plays, "The pinned tab's row shows no speaker")
    browser.folderRow("Media").click()
    await expect(["[Media]", "  \(song)"], in: browser, "Closed as it plays, Media lists")
    XCTAssertTrue(browser.element("clair.tabSpeaker").exists, "The row listed shows no speaker")
    // The speaker mutes it, and the row stays.
    browser.element("clair.tabSpeaker").click()
    let muted = await Harness.wait(for: 10) { browser.element("clair.tabSpeaker").label == "Unmute this tab" }
    XCTAssertTrue(muted, "The speaker didn't mute the tab: \(browser.element("clair.tabSpeaker").label)")
    XCTAssertEqual(browser.pinnedSection, ["[Media]", "  \(song)"])
    browser.element("clair.tabSpeaker").click()
    // It stops.
    _ = try await audio.evaluate("stopTone()")
    await expect(["[Media]"], in: browser, "Once it's quiet, Media lists")
    let page = try await browser.target(endingWith: "audio.html")
    XCTAssertNotNil(page, "The page closed with its sound")
    // Starting in a closed folder.
    _ = try await audio.evaluate("startTone()")
    await expect(["[Media]", "  \(song)"], in: browser, "Playing in a closed folder, Media lists")
    _ = try await audio.evaluate("stopTone()")
    await expect(["[Media]"], in: browser, "Quiet again, Media lists")

    // A camera in use.
    let camera =
      try await call.evaluate(
        "navigator.mediaDevices.getUserMedia({ video: true }).then((s) => { window.stream = s; return 'on'; })") as? String
    try require(camera == "on", "The fake camera didn't start: \(camera ?? "nil")")
    await expect(["[Media]", "  Counter call"], in: browser, "Using the camera, Media lists")
    XCTAssertTrue(browser.element("clair.recordingDot").exists, "The row listed shows no recording dot")
    _ = try await call.evaluate("window.stream.getTracks().forEach((track) => track.stop())")
    await expect(["[Media]"], in: browser, "With the camera off, Media lists")
  }

  /// Every window agrees (nest-tab-folders D10): a folder that closes lists
  /// the tab each window shows.
  func testAClosedFolderListsTheTabOfEachWindow() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    for name in ["one", "two", "three"] { records.pin("Counter \(name)", counter(name), in: docs) }
    let browser = try await start(with: records)
    let a = try await browser.session(endingWith: "?home")
    defer { a.close() }
    try await select("Counter three", in: browser)
    try await select("Counter one", in: browser)
    let b = try await browser.open(counter("b"), newWindow: true)
    defer { b.close() }
    _ = try await browser.waitForNativeWindows(2)
    let one = try await browser.session(endingWith: "?one")
    defer { one.close() }
    try await tile([one, b], in: browser)
    try await Task.sleep(for: .seconds(1))
    let windows = try await browser.waitForNativeWindows(2).sorted { $0.frame.minX < $1.frame.minX }
    func row(_ identifier: String, _ title: String, in window: NativeWindow) -> XCUIElement {
      window.element.descendants(matching: .any)
        .matching(NSPredicate(format: "identifier == %@ AND label == %@", identifier, title)).firstMatch
    }
    row("clair.pinRow", "Counter two", in: windows[1]).click()
    let shown = await Harness.wait(for: 15) { row("clair.pinRow", "Counter two", in: windows[1]).isSelected }
    try require(shown, "The second window doesn't show Two")
    row("clair.folderRow", "Docs", in: windows[1]).click()
    for window in windows {
      let listed = await Harness.wait(for: 15) {
        (try? window.element.snapshot()).map(Browser.pinnedSection) == ["[Docs]", "  Counter one", "  Counter two"]
      }
      XCTAssertTrue(
        listed,
        "A window lists \((try? window.element.snapshot()).map(Browser.pinnedSection) ?? [])")
    }
  }

  /// tab-folders spec, "New Nested Folder" and "Folders inside folders": by
  /// the menu, down to the seventh, whose item is disabled, and all of it
  /// back after a relaunch.
  func testNewNestedFolderDownToTheLimit() async throws {
    executionTimeAllowance = 420
    var records = Records()
    let docs = records.folder("1")
    records.pin("Counter spec", counter("spec"), in: docs)
    let browser = try await start(with: records, closed: [docs])
    await expect(["[1]"], in: browser, "Closed, the folder lists")
    for depth in 2...7 {
      try browser.choose("New Nested Folder…", inMenuOf: browser.folderRow("\(depth - 1)"))
      let field = browser.element("clair.renameField")
      try require(field.waitForExistence(timeout: 10), "New Nested Folder… showed no name field")
      browser.ui.typeText("\(depth)\r")
      let added = await Harness.wait(for: 15) { browser.folderNames.contains("\(depth)") }
      try require(added, "There's no folder \(depth): \(browser.pinnedSection)")
    }
    let section =
      ["[1]", "  Counter spec"] + (2...7).map { String(repeating: "  ", count: $0 - 1) + "[\($0)]" }
    await expect(section, in: browser, "Nested to the limit")
    browser.folderRow("7").rightClick()
    let item = try XCTUnwrap(
      browser.ui.menuItems.matching(NSPredicate(format: "title == %@", "New Nested Folder…")).allElementsBoundByIndex.first)
    XCTAssertFalse(item.isEnabled, "The seventh folder offers New Nested Folder…")
    browser.ui.typeKey(.escape, modifierFlags: [])

    try await browser.relaunch()
    let back = await browser.waitForPinnedSection(30) { $0 == section }
    XCTAssertTrue(back, "The folders came back as \(browser.pinnedSection)")
  }

  /// Each closed folder lists what was shown since it closed itself: Docs
  /// closing around the closed Drafts, and opening again, leaves Drafts' list.
  func testAnOuterFolderLeavesAClosedOnesList() async throws {
    executionTimeAllowance = 240
    var records = Records()
    let docs = records.folder("Docs")
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    let browser = try await start(with: records)
    try await select("Counter plan", in: browser)
    browser.folderRow("Drafts").click()
    let listed = ["[Docs]", "  [Drafts]", "    Counter plan"]
    await expect(listed, in: browser, "Closed on Plan, Drafts lists")
    try await selectHome(in: browser)
    browser.folderRow("Docs").click()
    await expect(["[Docs]"], in: browser, "Closed from Home, Docs lists")
    browser.folderRow("Docs").click()
    await expect(listed, in: browser, "Docs' closing emptied Drafts' list")
    XCTAssertFalse(browser.isFolderOpen("Drafts"), "Opening Docs opened Drafts")
  }

  /// A folder three deep moves to another Space whole, also as Turn into Space
  /// moves it; and Close This Folder on an open pinned split closes both pages
  /// without taking the split apart.
  func testMovingATreeAndClosingItsSplit() async throws {
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    let drafts = records.folder("Drafts", in: docs)
    let notes = records.folder("Notes", in: drafts)
    records.pin("Counter plan", counter("plan"), in: notes)
    records.split([("Counter left", counter("left")), ("Counter right", counter("right"))], in: notes)
    let browser = try await start(with: records)
    let tree = [
      "[Docs]", "  [Drafts]", "    [Notes]", "      Counter plan", "      Counter left, Counter right",
    ]
    await expect(tree, in: browser, "The tree lists")

    // Closed on the split, − closes both pages, and the split stays.
    let split = browser.nativeWindow.descendants(matching: .any).matching(identifier: "clair.splitRow").firstMatch
    split.click()
    let opened = await browser.waitForTarget("?right")
    try require(opened, "The pinned split didn't open")
    browser.folderRow("Docs").click()
    await expect(["[Docs]", "  Counter left, Counter right"], in: browser, "Closed on the split, Docs lists")
    browser.folderRow("Docs").hover()
    let minus = browser.element("clair.folderClose")
    try require(minus.waitForExistence(timeout: 10), "Docs shows no Close This Folder")
    minus.click()
    let left = await browser.waitForTarget("?left", open: false)
    let right = await browser.waitForTarget("?right", open: false)
    XCTAssertTrue(left && right, "Close This Folder left a pane's page open")
    browser.folderRow("Docs").click()
    await expect(tree, in: browser, "Close This Folder took the split apart")

    // To Work, with everything in it.
    try await browser.createSpace("Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.folderRow("Docs").rightClick()
    let move = try XCTUnwrap(browser.visibleMenuItem("Move to Space"), "Docs' menu has no Move to Space")
    move.click()
    let work = try XCTUnwrap(browser.visibleMenuItem("Work"), "Move to Space has no Work")
    work.click()
    await expect([], in: browser, "Without Docs, Home lists")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    await expect(tree, in: browser, "Moved to Work, the tree lists")

    // And as a Space: Drafts with Notes and what Notes holds.
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    let turned = await browser.waitForSpace("Docs")
    XCTAssertTrue(turned, "Turn into Space didn't show the new Space")
    await expect(tree.dropFirst().map { String($0.dropFirst(2)) }, in: browser, "The new Space lists")
  }

  /// Duplicate, Delete, Restore Last Closed Tab, Move to Space and Turn into
  /// Space on a folder holding a split and a closed folder, and Restore once
  /// the outer folder is gone (tab-folders spec).
  func testFolderCommandsTakeEverythingInTheFolder() async throws {
    executionTimeAllowance = 420
    var records = Records()
    let docs = records.folder("Docs")
    records.pin("Counter spec", counter("spec"), in: docs)
    records.split([("Counter left", counter("left")), ("Counter right", counter("right"))], in: docs)
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    let browser = try await start(with: records, closed: [drafts])
    let inside = ["  Counter spec", "  Counter left, Counter right", "  [Drafts]"]
    await expect(["[Docs]"] + inside, in: browser, "Docs lists")

    // The copy is closed, and so is the folder in it.
    try browser.choose("Duplicate", inMenuOf: browser.folderRow("Docs"))
    await expect(["[Docs]"] + inside + ["[Docs]"], in: browser, "Duplicated, the section lists")
    let copy = browser.nativeWindow.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'clair.folderRow' AND label == 'Docs'")).element(boundBy: 1)
    copy.click()
    await expect(["[Docs]"] + inside + ["[Docs]"] + inside, in: browser, "Opened, the copy lists")
    copy.click()
    await expect(["[Docs]"] + inside + ["[Docs]"], in: browser, "Closed again, the copy lists")

    // Delete asks, for the tabs, and Restore brings everything back as it was.
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Docs"))
    try require(browser.dialog.waitForExistence(timeout: 10), "Deleting a folder with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    await expect(["[Docs]"], in: browser, "Deleted, the section lists")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    await expect(["[Docs]"] + inside + ["[Docs]"], in: browser, "Restored, the section lists")
    browser.folderRow("Drafts").click()
    await expect(
      ["[Docs]"] + inside + ["    Counter plan", "[Docs]"], in: browser, "Drafts came back without its tab")

    // The nested folder to another Space, out of Docs.
    try await browser.createSpace("Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.folderRow("Drafts").rightClick()
    let move = try XCTUnwrap(browser.visibleMenuItem("Move to Space"), "Drafts' menu has no Move to Space")
    move.click()
    try require(browser.visibleMenuItem("Work") != nil, "Move to Space has no Work")
    browser.visibleMenuItem("Work")?.click()
    await expect(["[Docs]"] + inside.dropLast() + ["[Docs]"], in: browser, "Without Drafts, Home lists")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    await expect(["[Drafts]", "  Counter plan"], in: browser, "Work lists")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")

    // Ideas, deleted from the first Docs, whose place then goes as Docs
    // turns into a Space: Restore puts it last in Home.
    try browser.choose("New Nested Folder…", inMenuOf: browser.folderRow("Docs"))
    try require(browser.element("clair.renameField").waitForExistence(timeout: 10), "No name field showed")
    browser.ui.typeText("Ideas\r")
    _ = await Harness.wait(for: 15) { browser.folderNames.contains("Ideas") }
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Ideas"))
    let gone = await Harness.wait(for: 15) { !browser.folderNames.contains("Ideas") }
    try require(gone, "Deleting an empty nested folder didn't happen at once")
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    let turned = await browser.waitForSpace("Docs")
    XCTAssertTrue(turned, "Turn into Space didn't show the new Space")
    await expect(["Counter spec", "Counter left, Counter right"], in: browser, "The new Space lists")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    await expect(["[Docs]", "[Ideas]"], in: browser, "With Docs gone, Ideas came back as")

    // The copy, which still holds Drafts, brings it along.
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    await expect(
      ["Counter spec", "Counter left, Counter right", "[Drafts]"], in: browser, "The copy's Space lists")
  }

  /// Dragging into, out of and between nested folders, and what can't go
  /// (tab-folders spec, "Dragging tabs into a folder", "Reordering folders",
  /// "Drops where nested folders end"). With the mouse's own events; skips
  /// where the runner may not post them.
  func testDraggingNestedFolders() async throws {
    guard CGPreflightPostEventAccess() else {
      throw XCTSkip("The test runner may not post mouse events, which drags in the sidebar need")
    }
    executionTimeAllowance = 300
    var records = Records()
    let docs = records.folder("Docs")
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    let trip = records.folder("Trip")
    records.pin("Counter flights", counter("flights"), in: trip)
    let browser = try await start(with: records)
    let trips = ["[Trip]", "  Counter flights"]
    await expect(["[Docs]", "  [Drafts]", "    Counter plan"] + trips, in: browser, "The section lists")

    // Just below Plan, which ends both folders: in the innermost.
    let home = { try XCTUnwrap(browser.tabRow("Counter home")) }
    try browser.drag(try home(), onto: browser.folderRow("Trip"), topEdge: true)
    await expect(
      ["[Docs]", "  [Drafts]", "    Counter plan", "    Counter home"] + trips, in: browser,
      "Dropped below Plan, Home is")
    // Out of Drafts, into Docs around it.
    try browser.drag(browser.pinRow("Counter home"), onto: browser.folderRow("Drafts"), topEdge: true)
    await expect(
      ["[Docs]", "  Counter home", "  [Drafts]", "    Counter plan"] + trips, in: browser,
      "Dropped above Drafts, Home is")
    // Docs among its own rows stays.
    try browser.drag(browser.folderRow("Docs"), onto: browser.pinRow("Counter plan"), topEdge: true)
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(
      browser.pinnedSection, ["[Docs]", "  Counter home", "  [Drafts]", "    Counter plan"] + trips,
      "Docs went into itself")
    // Trip, with its tab, onto the middle of the closed Drafts: first in it.
    browser.folderRow("Drafts").click()
    await expect(["[Docs]", "  Counter home", "  [Drafts]"] + trips, in: browser, "Closed, Drafts lists")
    try browser.drag(browser.folderRow("Trip"), onto: browser.folderRow("Drafts"))
    await expect(["[Docs]", "  Counter home", "  [Drafts]"], in: browser, "With Trip in Drafts, the section lists")
    browser.folderRow("Drafts").click()
    await expect(
      [
        "[Docs]", "  Counter home", "  [Drafts]", "    [Trip]", "      Counter flights", "    Counter plan",
      ], in: browser, "Drafts lists")
    // And out again, above Docs.
    try browser.drag(browser.folderRow("Trip"), onto: browser.folderRow("Docs"), topEdge: true)
    await expect(
      trips + ["[Docs]", "  Counter home", "  [Drafts]", "    Counter plan"], in: browser, "Dragged out, Trip is")
  }
}
