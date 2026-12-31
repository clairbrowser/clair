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

  /// Changes a record of clair.pins while Clair isn't running.
  func editPin(_ id: String, _ change: (inout [String: Any]) -> Void) throws {
    var records = try pinRecords()
    guard var record = records[id] else { throw HarnessError("clair.pins has no \(id)") }
    change(&record)
    records[id] = record
    try editClairState { clair in
      var pins = clair["pins"] as? [String: Any] ?? [:]
      pins["items"] = records
      clair["pins"] = pins
    }
  }

  /// clair.spaces' records, by ID.
  func spaceRecords() throws -> [String: [String: Any]] {
    (try clairState()["spaces"] as? [String: Any])?["spaces"] as? [String: [String: Any]] ?? [:]
  }

  /// Has a new data folder start with the Spaces Home and `names`, in that
  /// order, all on the default profile, as the New Space form would leave them
  /// in Local State. Called before the first launch, which shows Home.
  /// `spaceRecords()` then gives their IDs. A Space on a second profile is
  /// `seedWorkProfile()`'s.
  func seedSpaces(_ names: [String] = []) throws {
    let profile = "11111111-1111-4111-8111-111111111111"
    var spaces: [String: [String: Any]] = [:]
    for (index, name) in (["Home"] + names).enumerated() {
      spaces[String(format: "00000000-0000-4000-9000-%012d", index + 1)] = [
        "name": name, "profile": profile, "order": "a\(index)",
      ]
    }
    let localState: [String: Any] = [
      "profile": ["info_cache": ["Default": ["name": "Your Clair"]]],
      "clair": ["profiles": [profile: "Default"], "spaces": ["version": 1, "spaces": spaces]],
    ]
    try FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: localState).write(to: dataDirectory.appending(path: "Local State"))
  }

  /// Quits, which writes Local State and the session (see `quit()`), and
  /// runs `body` before starting again.
  func relaunch(between body: () throws -> Void = {}) async throws {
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
    guard let found else { throw HarnessError("The menu has no \(title)") }
    try choose(found)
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
  /// so no test here drags; the unit tests cover the drops.
  /// Returns every record as it wrote them.
  @discardableResult
  func fileIntoFolder(_ titles: [String], folder name: String) async throws -> [String: [String: Any]] {
    var missing: [String] = []
    var written: [String: [String: Any]] = [:]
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
        written = items
      }
    }
    try require(missing.isEmpty, "Local State has no \(missing)")
    return written
  }

  /// New Folder in the footer's plus menu, named `name` in its field: in
  /// one press, as Arc's allows, pressing the plus button, moving onto New
  /// Folder while holding and releasing there (sidebar spec, "Opening the
  /// plus menu"). The popover isn't there before the press, so the row's
  /// place is worked out from the button's: its middle is 157 pt above the
  /// button's, past the 16 pt gap, the padding, New Tab, New Split and the
  /// line, and 60 pt towards the sidebar's leading edge is inside the
  /// popover at any sidebar width.
  func newFolderFromPlusMenu(_ name: String) throws {
    let plus = element("clair.footerNew")
    let start = plus.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.click(
      forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: -60, dy: -157)), withVelocity: .slow,
      thenHoldForDuration: 0.3)
    let field = element("clair.renameField")
    try require(field.takesKeyboard(within: 10), "New Folder showed no name field")
    ui.typeText("\(name)\r")
  }

  /// Tabs › New Folder…, named `name` in its dialog.
  func newFolderFromTabMenu(_ name: String) throws {
    try choose(tabMenuItem("New Folder…"))
    try require(dialog.appears(within: 10), "Tabs › New Folder… opened no dialog")
    let field = element("clair.newFolderField", in: dialog)
    try require(field.takesKeyboard(within: 5), "The New Folder dialog has no field")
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

/// Folders in the pinned section, driven through the sidebar, the menu bar
/// and the keyboard, and what the stores save, read from Local State after
/// quitting.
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

  /// Creating through the plus menu and Tabs › New Folder…, closing, the tab
  /// commands over a closed and an open folder, Close This Folder, and Delete
  /// with its confirmation and Restore Last Closed Tab with a page open, across
  /// a relaunch (tab-folders spec, "Creating a folder in place", "New Folder
  /// dialog", "Opening and closing a folder", "Close This Folder", "Folders
  /// after a relaunch"; spaces spec, "Tab commands and folders"). The rest of
  /// a folder's menu is NestedFoldersTests'
  /// testFolderCommandsTakeEverythingInTheFolder's.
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

    try browser.newFolderFromTabMenu("Docs")
    let docs = await browser.waitForPinnedSection { $0 == order + ["[Trip]", "[Docs]"] }
    try require(docs, "Tabs › New Folder… didn't add Docs last: \(browser.pinnedSection)")

    // Docs' tabs, as a later launch reads them from their records.
    try await browser.fileIntoFolder(["Counter plan", "Counter spec"], folder: "Docs")
    let filed = await browser.waitForPinnedSection(30) {
      $0 == ["Counter home", "[Trip]", "[Docs]", "  Counter plan", "  Counter spec"]
    }
    try require(filed, "Docs doesn't list its tabs: \(browser.pinnedSection)")
    let x = await browser.waitForTabs(30) { $0.contains("Counter x") }
    try require(x, "X didn't come back: \(browser.tabTitles)")

    // Closed, Docs lists only the tab the window shows, also once another is
    // selected, as Arc does, and shows "•••". Plan's page is open too.
    browser.pinRow("Counter plan").click()
    let planOpen = await browser.waitForTarget("?plan")
    try require(planOpen, "Plan's page isn't open")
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

    // Close This Folder closes the page the closed folder lists, not Plan's,
    // and keeps the tabs.
    browser.folderRow("Docs").hover()
    let minus = browser.element("clair.folderClose")
    try require(minus.appears(within: 10), "Docs shows no Close This Folder")
    minus.click()
    let specClosed = await browser.waitForTarget("?spec", open: false)
    XCTAssertTrue(specClosed, "Close This Folder didn't close the page it listed")
    let planKept = try await browser.target(endingWith: "?plan")
    XCTAssertNotNil(planKept, "Close This Folder closed a page the folder didn't list")
    let emptied = await browser.waitForPinnedSection { $0.last == "[Docs]" }
    XCTAssertTrue(emptied, "Docs still lists \(browser.pinnedSection)")

    // Delete asks first, then removes the folder and its tabs, whose page
    // closes; Restore Last Closed Tab brings it back in place, with its page.
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Docs"))
    try require(browser.dialog.appears(within: 10), "Deleting a folder with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    let deleted = await browser.waitForPinnedSection { $0 == ["Counter home", "[Trip]"] }
    try require(deleted, "Delete didn't remove the folder: \(browser.pinnedSection)")
    let planClosed = await browser.waitForTarget("?plan", open: false)
    XCTAssertTrue(planClosed, "Deleting the folder didn't close its tab's page")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let restored = await browser.waitForPinnedSection { $0.prefix(3) == ["Counter home", "[Trip]", "[Docs]"] }
    try require(restored, "Restore Last Closed Tab didn't bring the folder back: \(browser.pinnedSection)")
    let planReopened = await browser.waitForTarget("?plan")
    XCTAssertTrue(planReopened, "Restore Last Closed Tab didn't reopen the folder's page")
    XCTAssertFalse(browser.isFolderOpen("Docs"), "Docs, closed when it was deleted, came back open")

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

  /// Each item is its own record: a pin moving up a row rewrites only its own
  /// record and keeps its place across a relaunch, a folder moving to another
  /// Space rewrites its record and its pins', and a pinned tab whose folder's
  /// record is gone lists at its Space's top level. Placing keys in any order
  /// is scripts/engine/order-key.test.sh's.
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

    // A folder of two pins, to move to another Space. What this launch reads
    // is what the moves' changes are told from.
    try browser.newFolderFromPlusMenu("Trip")
    _ = await Harness.wait(for: 10) { browser.folderNames == ["Trip"] }
    try await browser.createSpace("Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Ctrl+1 didn't show Home: \(browser.spaceName)")
    let beforeMove = try await browser.fileIntoFolder(["Counter end1", "Counter end2"], folder: "Trip")
    let filed = await browser.waitForPinnedSection(30) {
      $0 == ["Counter end3", "Counter end4", "[Trip]", "  Counter end1", "  Counter end2"]
    }
    try require(filed, "Trip doesn't hold End 1 and 2: \(browser.pinnedSection)")

    // End 4 up a row, then Trip to Work.
    browser.pinRow("Counter end4").click()
    _ = await Harness.wait(for: 10) { browser.pinRow("Counter end4").isSelected }
    browser.ui.typeKey(.pageUp, modifierFlags: [.control, .shift])
    let up = await browser.waitForPinnedSection { $0.prefix(2) == ["Counter end4", "Counter end3"] }
    try require(up, "Ctrl+Shift+PageUp didn't move End 4 up: \(browser.pinnedSection)")
    browser.folderRow("Trip").rightClick()
    browser.visibleMenuItem("Move to")?.click()
    try browser.choose(XCTUnwrap(browser.visibleMenuItem("Work"), "Move to has no Work"))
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

  /// The records that differ between two reads.
  func changed(_ before: [String: [String: Any]], _ after: [String: [String: Any]]) -> Set<String> {
    Set(after.keys).union(before.keys).filter {
      !NSDictionary(dictionary: before[$0] ?? [:]).isEqual(to: after[$0] ?? [:])
    }
  }

  /// Profile IDs: one per profile in clair.profiles, kept across a launch,
  /// saved by the Spaces and favorites in place of directories, dropped with
  /// the profile, and an entry for a missing directory dropped at the next
  /// launch. Before its profile goes, a Space whose only item is an empty
  /// folder asks before it's deleted, and takes the folder with it (spaces
  /// spec, "Deleting a Space").
  func testProfileIDs() async throws {
    // A relaunch and a last quit.
    executionTimeAllowance = 300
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
    try browser.moveToFavorites(try XCTUnwrap(browser.tabRow("Counter fav")))
    _ = await browser.waitForFavorites { $0 == ["Counter fav"] }
    fav.close()
    browser.element("clair.spaceHeader").rightClick()
    let newFolder = browser.ui.menuItems["New Folder"]
    try require(newFolder.appears(within: 5), "The header's menu has no New Folder")
    try browser.choose(newFolder)
    try require(browser.element("clair.renameField").takesKeyboard(within: 10), "New Folder showed no field")
    browser.ui.typeText("Ideas\r")
    let ideas = await browser.waitForPinnedSection { $0 == ["[Ideas]"] }
    try require(ideas, "New Folder didn't add Ideas to Work: \(browser.pinnedSection)")

    // Read while Clair is quit, with an entry added for a directory that
    // doesn't exist, which this launch drops: checked at the end.
    var profiles: [String: String] = [:]
    try await browser.relaunch {
      profiles = try browser.clairState()["profiles"] as? [String: String] ?? [:]
      try browser.editClairState { clair in
        clair["profiles"] = profiles.merging(["0f0e0d0c-0b0a-4908-8706-050403020100": "Profile 99"]) { old, _ in old }
      }
    }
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

    // Removing Work's Space and then its profile drops its entry.
    let folderBack = await browser.waitForPinnedSection { $0 == ["[Ideas]"] }
    XCTAssertTrue(folderBack, "Work's folder didn't come back: \(browser.pinnedSection)")
    browser.element("clair.spaceHeader").rightClick()
    try browser.choose(browser.ui.menuItems["Delete Space"])
    try require(browser.dialog.appears(within: 10), "Deleting a Space with a folder didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Deleting Work didn't show Home: \(browser.spaceName)")
    try browser.openProfilesPage()
    browser.profileRow("Work")?.click()
    browser.settingsElement("clair.profilesRemove").click()
    try require(browser.dialog.appears(within: 10), "Remove didn't ask")
    let field = browser.dialogElement("clair.deleteProfileName")
    field.click()
    field.typeText("Work")
    browser.dialogElement("clair.dialogDefault").click()
    _ = await Harness.wait(for: 30) { browser.profileRow("Work") == nil }
    // What this launch saved as it quit is what the next would read: no
    // third relaunch only to read the file. The sleep lets the profile's
    // removal finish: its row goes when the removal is scheduled, and
    // nothing shows when Chromium has removed the profile, which is when
    // its entry leaves Local State.
    try await Task.sleep(for: .seconds(3))
    try await browser.quit()
    // Clair saved the ID it launched with for the profile left, and neither
    // of the others'.
    let remaining = try browser.clairState()["profiles"] as? [String: String] ?? [:]
    XCTAssertEqual(
      remaining, profiles.filter { $0.value == "Default" },
      "The removed profile's entry, or the one for a missing directory, stayed, or the ID changed: \(remaining)")
    let records = try browser.pinRecords()
    XCTAssertFalse(
      records.values.contains { $0["name"] as? String == "Ideas" }, "The deleted Space's folder is still saved")
  }
}

/// Folders in folders, and what a closed folder lists, from records written
/// into Local State before Clair starts.
@MainActor
final class NestedFoldersTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// clair.pins' records, made one by one, each after the last in its folder.
  struct Records {
    /// The name of the Space the next records go in.
    var space = "Home"
    private(set) var items: [String: [String: Any]] = [:]

    private mutating func add(_ record: [String: Any], in folder: String?) -> String {
      let id = String(format: "00000000-0000-4000-8000-%012d", items.count + 1)
      var record = record
      record["space"] = space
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
        // A split's pin names its split, not a place.
        items[id]?["order"] = nil
        items[id]?["space"] = nil
        items[id]?["split"] = split
        items[id]?["index"] = index
      }
    }

    /// Puts the folder `id` in another, which may hold it.
    mutating func move(_ id: String, into folder: String) { items[id]?["group"] = folder }
  }

  /// `records` as Local State keeps them, each with its Space's ID.
  private func stored(_ records: Records, in browser: Browser) throws -> [String: [String: Any]] {
    let spaces = try browser.spaceRecords()
    return try records.items.mapValues { record in
      guard let name = record["space"] as? String else { return record }
      let id = spaces.first { $0.value["name"] as? String == name }?.key
      return record.merging(["space": try XCTUnwrap(id, "Local State has no Space \(name)")]) { _, new in new }
    }
  }

  /// Starts Clair with the page "Counter home" in Today, and with `records` as
  /// its pinned sections, the folders `closed` and, after Home, the Spaces
  /// `spaces` already in the data folder.
  private func start(
    with records: Records, closed: [String] = [], spaces: [String] = [], arguments: [String] = []
  ) async throws -> Browser {
    try Harness.setRestoreWindows(true)
    let (browser, home) = try await startWithPage("counter.html?home", arguments: arguments) { browser in
      try browser.seedSpaces(spaces)
      let items = try stored(records, in: browser)
      try browser.editClairState { clair in
        clair["pins"] = ["version": 1, "items": items]
        clair["closed_groups"] = closed
      }
    }
    home.close()
    let listed = await browser.waitForActiveRow("Counter home")
    try require(listed, "Counter home isn't in Today: \(browser.tabTitles)")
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

  /// Stored folders load in their folders, and an eighth goes to the top level
  /// with what it holds, as do, in a second Space, a folder whose outer folder
  /// is missing and two that hold each other. The seventh offers no nested
  /// folder, and the sixth, closed, opens for one ("New Nested Folder" and
  /// "Folders inside folders" in the tab-folders spec). All of it comes back
  /// after a relaunch ("Folders after a relaunch"), for which the records of
  /// folders and tabs without nesting were saved as they were.
  ///
  /// A runtime test for the engine, which loads, checks and saves the records.
  func testLoadingFoldersAndNestingToTheLimit() async throws {
    executionTimeAllowance = 240
    var records = Records()
    var last: String?
    for depth in 1...8 { last = records.folder("\(depth)", in: last) }
    records.pin("Eighth", counter("eighth"), in: last)
    // In a Space of its own: the window lists about a dozen rows at once.
    records.space = "Work"
    let trip = records.folder("Trip")
    let flat = [
      trip, records.pin("Flights", counter("flights"), in: trip), records.pin("Hotels", counter("hotels"), in: trip),
      records.pin("Mail", counter("mail")),
    ]
    let orphan = records.folder("Orphan")
    records.move(orphan, into: "00000000-0000-4000-8000-999999999999")
    let first = records.folder("Loop 1")
    let second = records.folder("Loop 2")
    records.move(first, into: second)
    records.move(second, into: first)
    records.pin("Looped", counter("looped"), in: second)
    let browser = try await start(with: records, spaces: ["Work"])

    // The eighth, with its pin, at the top level, beside the first.
    let seven = (1...7).map { String(repeating: "  ", count: $0 - 1) + "[\($0)]" }
    let eighth = ["[8]", "  Eighth"]
    let placed = await browser.waitForPinnedSection { $0 == seven + eighth || $0 == eighth + seven }
    XCTAssertTrue(placed, "Eight folders deep lists \(browser.pinnedSection)")

    browser.folderRow("7").rightClick()
    let item = try XCTUnwrap(
      browser.ui.menuItems.matching(NSPredicate(format: "title == %@", "New Nested Folder…")).allElementsBoundByIndex.first)
    XCTAssertFalse(item.isEnabled, "The seventh folder offers New Nested Folder…")
    browser.ui.typeKey(.escape, modifierFlags: [])

    browser.folderRow("6").click()
    let closed = await browser.waitForPinnedSection { !$0.contains(seven[6]) }
    try require(closed, "A click on the sixth folder didn't close it: \(browser.pinnedSection)")
    try browser.choose("New Nested Folder…", inMenuOf: browser.folderRow("6"))
    let field = browser.element("clair.renameField")
    try require(field.takesKeyboard(within: 10), "New Nested Folder… showed no name field")
    browser.ui.typeText("Added\r")
    let nested = seven + [String(repeating: "  ", count: 6) + "[Added]"]
    func waitForHome(_ seconds: TimeInterval = 15) async -> Bool {
      await browser.waitForPinnedSection(seconds) { $0 == nested + eighth || $0 == eighth + nested }
    }
    let added = await waitForHome()
    XCTAssertTrue(added, "The sixth folder didn't open with the added one last: \(browser.pinnedSection)")

    func checkWork(_ when: String) async {
      let listed = await browser.waitForPinnedSection(30) { $0.contains("  Looped") && $0.contains("Mail") }
      let section = browser.pinnedSection
      XCTAssertTrue(listed, "Work lists \(section) \(when)")
      XCTAssertEqual(
        Array(section.prefix(4)), ["[Trip]", "  Flights", "  Hotels", "Mail"], "The folder without nesting \(when)")
      XCTAssertEqual(
        section.filter { $0.hasPrefix("[") }.sorted(), ["[Loop 1]", "[Loop 2]", "[Orphan]", "[Trip]"],
        "The top level's folders \(when)")
      XCTAssertEqual(
        section.firstIndex(of: "[Loop 2]").map { Array(section[($0 + 1)...].prefix(1)) }, ["  Looped"],
        "The second folder's tab \(when)")
    }
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    try require(work, "Ctrl+2 didn't show Work: \(browser.spaceName)")
    await checkWork("at first")

    // Adding the folder saved the store.
    var saved: [String: [String: Any]] = [:]
    try await browser.relaunch { saved = try browser.pinRecords() }
    let expected = try stored(records, in: browser)
    for id in flat {
      XCTAssertEqual(
        NSDictionary(dictionary: saved[id] ?? [:]), NSDictionary(dictionary: expected[id] ?? [:]),
        "Saving changed a record")
    }
    let workAgain = await browser.waitForSpace("Work", seconds: 30)
    try require(workAgain, "The window came back on \(browser.spaceName), not Work")
    await checkWork("after the relaunch")
    browser.ui.typeKey("1", modifierFlags: .control)
    let home = await browser.waitForSpace("Home")
    try require(home, "Ctrl+1 didn't show Home: \(browser.spaceName)")
    let back = await waitForHome(30)
    XCTAssertTrue(back, "The nested folders came back as \(browser.pinnedSection)")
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
  /// "Opening a folder that lists the shown tab". Each closed folder lists what
  /// was shown since it closed itself ("A closed folder in it"), and, with two
  /// windows, the tab each of them shows.
  ///
  /// A runtime test for the engine, which decides what a closed folder lists.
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
    try require(minus.appears(within: 10), "Docs shows no Close This Folder")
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

    // Docs closing around the closed Drafts, and opening again, leaves
    // Drafts' list.
    try await select("Counter plan", in: browser)
    browser.folderRow("Drafts").click()
    let draftsClosed = await Harness.wait(for: 10) { !browser.isFolderOpen("Drafts") }
    try require(draftsClosed, "A click on Drafts didn't close it")
    await expect(open, in: browser, "Closed on Plan, Drafts lists")
    try await selectHome(in: browser)
    browser.folderRow("Docs").click()
    await expect(["[Docs]"], in: browser, "Closed from Home around Drafts, Docs lists")
    browser.folderRow("Docs").click()
    await expect(open, in: browser, "Docs' closing emptied Drafts' list")
    XCTAssertFalse(browser.isFolderOpen("Drafts"), "Opening Docs opened Drafts")

    // Closed in a second window, which shows Plan, while the first shows Spec.
    try await select("Counter spec", in: browser)
    let b = try await browser.open(counter("b"), newWindow: true)
    defer { b.close() }
    _ = try await browser.waitForNativeWindows(2)
    let shownSpec = try await browser.session(endingWith: "?spec")
    defer { shownSpec.close() }
    try await tile([shownSpec, b], in: browser)
    try await Task.sleep(for: .seconds(1))
    let windows = try await browser.waitForNativeWindows(2).sorted { $0.frame.minX < $1.frame.minX }
    func row(_ identifier: String, _ title: String) -> XCUIElement {
      windows[1].element.descendants(matching: .any)
        .matching(NSPredicate(format: "identifier == %@ AND label == %@", identifier, title)).firstMatch
    }
    row("clair.pinRow", "Counter plan").click()
    let shown = await Harness.wait(for: 15) { row("clair.pinRow", "Counter plan").isSelected }
    try require(shown, "The second window doesn't show Plan")
    row("clair.folderRow", "Docs").click()
    for window in windows {
      let listed = await Harness.wait(for: 15) {
        (try? window.element.snapshot()).map(Browser.pinnedSection) == ["[Docs]", "  Counter spec", "  Counter plan"]
      }
      XCTAssertTrue(
        listed,
        "With a tab shown in each window, one lists \((try? window.element.snapshot()).map(Browser.pinnedSection) ?? [])")
    }
  }

  /// tab-folders spec, "The popover beside a closed folder": resting on a
  /// closed folder shows its tabs, at any depth; typing and Return show one,
  /// which the folder, still closed, then lists; Esc gives the keyboard back to
  /// the page's field; and a click on the row opens the folder. Its rows' × and
  /// −, and that an open folder shows none, are ClairUITests'
  /// FolderPopoverViewTests and FolderPopoverControllerTests.
  ///
  /// A runtime test for the keyboard, which crosses between a page, the window
  /// and the popover's panel.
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
      try require(field.appears(within: 10), message)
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
    XCTAssertTrue(field.disappears(within: 10), "Esc didn't close the popover")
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

    // One click on the row opens the folder while the popover has the
    // keyboard, which the click has to bring back to the window first.
    try await showPopover("Docs showed no popover before the click that opens it")
    browser.folderRow("Docs").click()
    let opened = await Harness.wait(for: 10) { browser.isFolderOpen("Docs") }
    try require(opened, "A click on Docs' row with its popover showing didn't open it")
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

  /// Close This Folder on an open pinned split, which closes both pages
  /// without taking the split apart. Then Duplicate, Delete, Restore Last Closed
  /// Tab, Move to and Turn into Space on a folder holding a split and a closed
  /// folder, which holds another, and Restore once the outer folder is gone
  /// (tab-folders spec).
  ///
  /// A runtime test for the engine, which acts on everything in the folder.
  func testFolderCommandsTakeEverythingInTheFolder() async throws {
    executionTimeAllowance = 420
    var records = Records()
    let docs = records.folder("Docs")
    records.pin("Counter spec", counter("spec"), in: docs)
    records.split([("Counter left", counter("left")), ("Counter right", counter("right"))], in: docs)
    let drafts = records.folder("Drafts", in: docs)
    records.pin("Counter plan", counter("plan"), in: drafts)
    let notes = records.folder("Notes", in: drafts)
    records.pin("Counter kiwi", counter("kiwi"), in: notes)
    records.split([("Counter east", counter("east")), ("Counter west", counter("west"))], in: notes)
    let browser = try await start(with: records, closed: [drafts], spaces: ["Work"])
    let inside = ["  Counter spec", "  Counter left, Counter right", "  [Drafts]"]
    let inDrafts = ["  Counter plan", "  [Notes]", "    Counter kiwi", "    Counter east, Counter west"]
    await expect(["[Docs]"] + inside, in: browser, "Docs lists")

    // Closed on the split, − closes both pages, and the split stays.
    let split = browser.nativeWindow.descendants(matching: .any).matching(identifier: "clair.splitRow").firstMatch
    split.click()
    let opened = await browser.waitForTarget("?right")
    try require(opened, "The pinned split didn't open")
    browser.folderRow("Docs").click()
    await expect(["[Docs]", "  Counter left, Counter right"], in: browser, "Closed on the split, Docs lists")
    browser.folderRow("Docs").hover()
    let minus = browser.element("clair.folderClose")
    try require(minus.appears(within: 10), "Docs shows no Close This Folder")
    minus.click()
    let left = await browser.waitForTarget("?left", open: false)
    let right = await browser.waitForTarget("?right", open: false)
    XCTAssertTrue(left && right, "Close This Folder left a pane's page open")
    browser.folderRow("Docs").click()
    await expect(["[Docs]"] + inside, in: browser, "Close This Folder took the split apart")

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
    try require(browser.dialog.appears(within: 10), "Deleting a folder with tabs didn't ask")
    browser.dialogButton("clair.dialogDefault").click()
    await expect(["[Docs]"], in: browser, "Deleted, the section lists")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    await expect(["[Docs]"] + inside + ["[Docs]"], in: browser, "Restored, the section lists")
    browser.folderRow("Drafts").click()
    await expect(
      ["[Docs]"] + inside + inDrafts.map { "  " + $0 } + ["[Docs]"], in: browser, "Drafts came back without what it holds")

    // The nested folder to another Space, out of Docs, with the one in it.
    browser.folderRow("Drafts").rightClick()
    let move = try XCTUnwrap(browser.visibleMenuItem("Move to"), "Drafts' menu has no Move to")
    move.click()
    try browser.choose(XCTUnwrap(browser.visibleMenuItem("Work"), "Move to has no Work"))
    await expect(["[Docs]"] + inside.dropLast() + ["[Docs]"], in: browser, "Without Drafts, Home lists")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    await expect(["[Drafts]"] + inDrafts, in: browser, "Work lists")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")

    // Ideas, deleted from the first Docs, whose place then goes as Docs
    // turns into a Space: Restore puts it last in Home.
    try browser.choose("New Nested Folder…", inMenuOf: browser.folderRow("Docs"))
    try require(browser.element("clair.renameField").takesKeyboard(within: 10), "No name field showed")
    browser.ui.typeText("Ideas\r")
    _ = await Harness.wait(for: 15) { browser.folderNames.contains("Ideas") }
    try browser.chooseOnScreen("Delete", inMenuOf: browser.folderRow("Ideas"))
    let gone = await Harness.wait(for: 15) { !browser.folderNames.contains("Ideas") }
    try require(gone, "Deleting an empty nested folder didn't happen at once")
    XCTAssertFalse(browser.dialog.exists, "Deleting an empty nested folder asked")
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    let turned = await browser.waitForSpace("Docs")
    XCTAssertTrue(turned, "Turn into Space didn't show the new Space")
    await expect(["Counter spec", "Counter left, Counter right"], in: browser, "The new Space lists")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    await expect(["[Docs]", "[Ideas]"], in: browser, "With Docs gone, Ideas came back as")

    // The copy, which still holds Drafts, brings it along, and Notes in it,
    // both closed since they were copied.
    try browser.choose("Turn “Docs” into Space", inMenuOf: browser.folderRow("Docs"))
    let copied = ["Counter spec", "Counter left, Counter right", "[Drafts]"]
    await expect(copied, in: browser, "The copy's Space lists")
    browser.folderRow("Drafts").click()
    await expect(copied + inDrafts.prefix(2), in: browser, "Opened, the copy's Drafts lists")
    browser.folderRow("Notes").click()
    await expect(copied + inDrafts, in: browser, "Opened, the copy's Notes lists")
  }
}
