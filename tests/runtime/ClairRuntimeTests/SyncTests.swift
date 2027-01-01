// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The file that stands for iCloud in a package for tests (ClairUI's
/// `FolderTransport`), as another Mac writes and reads it.
struct TestCloud {
  let folder: URL
  private var file: URL { folder.appending(path: "cloud.json") }
  static let zone = "Sidebar-test"

  init() throws {
    folder = FileManager.default.temporaryDirectory.appending(path: "ClairSyncTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  private func read() throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
  }

  private func write(_ contents: [String: Any]) throws {
    try JSONSerialization.data(withJSONObject: contents).write(to: file, options: .atomic)
  }

  func upload(_ records: [[String: Any]]) throws {
    var items: [String: Any] = [:]
    for (index, record) in records.enumerated() {
      items[record["id"] as! String] = ["record": record, "version": index + 1]
    }
    try write([
      "index": ["zone": Self.zone, "version": 1], "zones": [Self.zone: items], "removed": [String: Any](),
      "clock": records.count,
    ])
  }

  /// iCloud can't be reached until the returned closure runs.
  func disconnect() throws -> () throws -> Void {
    let contents = try Data(contentsOf: file)
    try Data("offline".utf8).write(to: file)
    return { try contents.write(to: file) }
  }

  /// The items there are, by ID.
  func records() throws -> [String: [String: Any]] {
    let zones = try read()["zones"] as? [String: [String: [String: Any]]] ?? [:]
    return (zones[Self.zone] ?? [:]).compactMapValues { $0["record"] as? [String: Any] }
  }

  /// Another Mac changes an item, or with nil removes it.
  func change(_ id: String, _ edit: (([String: Any]) -> [String: Any])?) throws {
    var contents = try read()
    var zones = contents["zones"] as! [String: [String: [String: Any]]]
    let clock = (contents["clock"] as! Int) + 1
    contents["clock"] = clock
    if let edit, let record = zones[Self.zone]![id]!["record"] as? [String: Any] {
      zones[Self.zone]![id] = ["record": edit(record), "version": clock]
    } else {
      zones[Self.zone]![id] = nil
      var removed = contents["removed"] as? [String: [String: Int]] ?? [:]
      removed[Self.zone, default: [:]][id] = clock
      contents["removed"] = removed
    }
    contents["zones"] = zones
    try write(contents)
  }
}

/// Sync with other Macs, and restoring the sidebar, which need the engine: it
/// gives its tabs and pins as records, takes another Mac's, and keeps each tab's
/// ID across a relaunch.
@MainActor
final class SyncTests: NativeWindowTestCase {
  private var cloud: TestCloud!

  override func setUp() async throws {
    executionTimeAllowance = 300
    try await super.setUp()
    cloud = try TestCloud()
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: cloud.folder)
    try await super.tearDown()
  }

  private static func id(_ number: Int) -> String {
    "00000000-0000-4000-8000-\(String(format: "%012d", number))"
  }

  private let (profile, home, trip, pinned, first, second, inFolder, folder) = (
    id(1), id(2), id(3), id(4), id(5), id(6), id(7), id(8)
  )

  private func tab(_ id: String, _ kind: String, _ page: String, title: String, order: String) -> [String: Any] {
    ["id": id, "kind": kind, "space": home, "order": order, "url": url(page), "title": title]
  }

  /// Another app comes forward and then Clair, which asks iCloud then.
  private func comeBack(_ browser: Browser) async throws {
    XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
    let away = await Harness.wait(for: 10) { browser.ui.state == .runningBackground }
    try require(away, "Clair stayed in front")
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 15), "Clair didn't come forward")
  }

  /// Turns sync on in Settings, and takes iCloud's sidebar.
  private func takeCloud(_ browser: Browser) async throws {
    browser.ui.typeKey(",", modifierFlags: .command)
    let general = browser.ui.windows["General"]
    try require(general.appears(within: 15), "Settings didn't open on General")
    let toggle = general.descendants(matching: .any).matching(identifier: "clair.syncToggle").firstMatch
    try require(toggle.appears(within: 10), "General has no Sync with iCloud")
    toggle.click()
    let asked = await browser.waitForDialogTitle("Which sidebar do you want to use?")
    try require(asked, "Turning sync on didn't ask which sidebar to use: \(browser.dialogTitle ?? "no dialog")")
    browser.dialogButton("clair.dialogDefault").click()
    let status = general.descendants(matching: .any).matching(identifier: "clair.syncStatus").firstMatch
    let synced = await Harness.wait(for: 30) { status.exists && (status.value as? String ?? status.label) == "Up to date" }
    XCTAssertTrue(synced, "The card doesn't say Up to date")
    browser.ui.typeKey("w", modifierFlags: .command)
  }

  /// tab-auto-close, "Use on another Mac counts" and "Nothing closes before
  /// iCloud is heard", with one hour of the setting made one second: a tab idle
  /// on both Macs closes, and there too; one another Mac used stays; and with
  /// iCloud out of reach at a launch, an idle tab stays until it's heard.
  func testIdleTabsCountTheOtherMac() async throws {
    let now = Date.now.timeIntervalSince1970 * 1000
    var idle = tab(first, "tab", "counter.html?idle", title: "Idle", order: "a1")
    idle["used"] = now - 3_600_000
    var elsewhere = tab(second, "tab", "counter.html?elsewhere", title: "Elsewhere", order: "a2")
    elsewhere["used"] = now + 3_600_000
    var shown = tab(inFolder, "tab", "counter.html?shown", title: "Shown", order: "a3")
    shown["used"] = now + 3_600_000
    try cloud.upload([
      ["id": profile, "kind": "profile", "name": "Synced", "default": true],
      ["id": home, "kind": "space", "name": "Synced Home", "profile": profile, "order": "a0"],
      ["id": "settings", "kind": "settings", "closesUnpinnedTabsAfterHours": 12],
      idle, elsewhere, shown,
    ])
    let environment = ["CLAIR_TEST_SYNC_FOLDER": cloud.folder.path, TabAutoCloseTests.hourVariable: "1"]
    let browser = try await startBrowser(environment: environment)
    browser.ui.activate()
    try await takeCloud(browser)
    XCTAssertEqual(try Harness.autoCloseHours(), 12, "The time for automatic closing didn't come from iCloud")
    _ = try await browser.open(url("counter.html?mine"))
    let closed = await Harness.wait(for: 30) { try self.cloud.records()[self.first] == nil }
    XCTAssertTrue(closed, "The tab idle on both Macs didn't close, or stayed in iCloud: \(browser.tabTitles)")
    XCTAssertTrue(
      browser.tabTitles.contains { $0.lowercased().hasSuffix("elsewhere") },
      "The tab another Mac uses closed: \(browser.tabTitles)")

    _ = try await browser.open(url("counter.html?last"))
    let last = await Harness.wait(for: 15) { browser.activeRow?.hasSuffix("last") == true }
    try require(last, "The last tab isn't active: \(browser.activeRow ?? "none")")
    try await browser.quit()
    let connect = try cloud.disconnect()
    try await browser.start(environment: environment)
    browser.ui.activate()
    let restored = await browser.waitForTabs(30) { $0.contains { $0.hasSuffix("mine") } }
    try require(restored, "The idle tab didn't come back: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(15))  // Only time passing shows a tab staying.
    XCTAssertTrue(
      browser.tabTitles.contains { $0.hasSuffix("mine") }, "An idle tab closed before iCloud was heard: \(browser.tabTitles)")
    try connect()
    try await comeBack(browser)
    let gone = await browser.waitForTabs(30) { !$0.contains { $0.hasSuffix("mine") } }
    XCTAssertTrue(gone, "The idle tab stayed once iCloud was heard: \(browser.tabTitles)")
  }

  /// A sidebar from iCloud takes this Mac's place without loading its tabs;
  /// what another Mac changes and removes arrives, and what is closed here goes
  /// there; the tabs are the same items after a relaunch; and the sidebar there
  /// was before comes back from its backup, on every Mac.
  func testASidebarSyncsAndComesBackFromItsBackup() async throws {
    var nested = tab(inFolder, "pin", "counter.html?nested", title: "Nested", order: "a0")
    nested["folder"] = folder
    try cloud.upload([
      ["id": profile, "kind": "profile", "name": "Synced", "default": true],
      ["id": home, "kind": "space", "name": "Synced Home", "profile": profile, "order": "a0"],
      ["id": trip, "kind": "space", "name": "Trip", "icon": "🌴", "profile": profile, "order": "a1"],
      ["id": folder, "kind": "folder", "space": home, "order": "a0", "name": "Plans"],
      nested,
      tab(pinned, "pin", "counter.html?pinned", title: "Synced pin", order: "a1"),
      tab(first, "tab", "counter.html?first", title: "Synced first", order: "a0"),
      tab(second, "tab", "counter.html?second", title: "Synced second", order: "a1"),
    ])
    let environment = ["CLAIR_TEST_SYNC_FOLDER": cloud.folder.path]
    let browser = try await startBrowser(environment: environment)
    _ = try await browser.open(url("counter.html?local"))
    browser.ui.activate()
    let local = await browser.waitForActiveRow("Counter local")
    try require(local, "This Mac's tab isn't active: \(browser.activeRow ?? "none")")

    // icloud-sync, "Using iCloud's".
    try await takeCloud(browser)
    // The window shows one of them, which loads. The other has the title it came
    // with.
    let replaced = await browser.waitForTabs { $0 == ["Synced first", "Counter second"] }
    try require(replaced, "iCloud's Today tabs aren't listed: \(browser.tabTitles)")
    let space = await browser.waitForSpace("Synced Home")
    XCTAssertTrue(space, "The window shows another Space: \(browser.spaceName)")
    XCTAssertTrue(browser.pinTitles.contains("Synced pin"), "iCloud's pinned tab isn't listed: \(browser.pinTitles)")

    // "Another Mac's changes": a new name, and a removal.
    try cloud.change(pinned) { $0.merging(["name": "Renamed there"]) { $1 } }
    try cloud.change(first, nil)
    try await comeBack(browser)
    let renamed = await browser.waitForPins { $0.contains("Renamed there") }
    XCTAssertTrue(renamed, "Another Mac's name didn't arrive: \(browser.pinTitles)")
    let removed = await browser.waitForTabs { $0 == ["Counter second"] }
    XCTAssertTrue(removed, "The tab another Mac closed stayed: \(browser.tabTitles)")

    // A tab in use stays, whatever another Mac does, until another is selected;
    // and one opened here gets there.
    try cloud.change(second, nil)
    try await comeBack(browser)
    try await Task.sleep(for: .seconds(5))  // Only time passing shows a tab staying.
    XCTAssertEqual(browser.tabTitles, ["Counter second"], "A tab the window shows closed")
    _ = try await browser.open(url("counter.html?new"))
    let opened = await browser.waitForActiveRow("Counter new")
    try require(opened, "The new tab isn't active: \(browser.activeRow ?? "none")")
    let sent = await Harness.wait(for: 30) {
      try self.cloud.records().values.contains { ($0["url"] as? String)?.hasSuffix("counter.html?new") == true }
    }
    XCTAssertTrue(sent, "A tab opened here didn't get to iCloud")

    let left = await browser.waitForTabs { $0 == ["Counter new"] }
    XCTAssertTrue(left, "The tab another Mac closed stayed once it was left: \(browser.tabTitles)")
    _ = try await browser.open(url("counter.html?last"))
    let last = await browser.waitForActiveRow("Counter last")
    try require(last, "The last tab isn't active: \(browser.activeRow ?? "none")")
    try await comeBack(browser)

    // After a relaunch they are the same items: none is new, and closing one
    // removes it there.
    try await browser.quit()
    let before = Set(try cloud.records().keys)
    try await browser.start(environment: environment)
    browser.ui.activate()
    let restored = await browser.waitForTabs(30) { $0.count == 2 }
    try require(restored, "The tabs didn't come back: \(browser.tabTitles)")
    browser.tabRows.first { $0.label.hasSuffix("new") }?.click()
    // Its page needn't have loaded: the row has its address until then.
    let active = await Harness.wait(for: 15) { browser.activeRow?.hasSuffix("new") == true }
    try require(active, "The restored tab isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("w", modifierFlags: .command)
    try await comeBack(browser)
    let closedThere = await Harness.wait(for: 30) {
      try !self.cloud.records().values.contains { ($0["url"] as? String)?.hasSuffix("counter.html?new") == true }
    }
    XCTAssertTrue(closedThere, "A tab closed here stayed in iCloud")
    let after = Set(try cloud.records().keys)
    XCTAssertTrue(after.isSubset(of: before), "The relaunch made new items: \(after.subtracting(before))")

    // sidebar-backup, "Another Mac replaced it" and "Restoring with sync on":
    // the sidebar from before iCloud's.
    try await restoreNewestBackup(browser)
    let back = await browser.waitForTabs(30) { $0.count == 1 && $0[0].hasSuffix("local") }
    XCTAssertTrue(back, "The backup's tab didn't come back: \(browser.tabTitles)")
    XCTAssertTrue(browser.pinTitles.isEmpty, "iCloud's pinned tab stayed: \(browser.pinTitles)")

    // A page that isn't from the web comes back too, in the place of the same
    // tab's other page while that isn't loaded.
    try keepOnlyBackup(of: browser, withTab: "counter.html?local", movedTo: "data:text/html,kept", title: "Kept page")
    try await restoreNewestBackup(browser)
    let kept = await browser.waitForTabs(30) { $0 == ["Kept page"] }
    XCTAssertTrue(kept, "The backup's data: page didn't take the tab's place: \(browser.tabTitles)")
  }

  private func restoreNewestBackup(_ browser: Browser) async throws {
    browser.ui.menuBars.menuBarItems["Help"].click()
    let troubleshooting = browser.ui.menuBars.menuItems["Troubleshooting"]
    try require(troubleshooting.appears(within: 10), "The Help menu has no Troubleshooting")
    troubleshooting.hover()
    try browser.choose(browser.ui.menuBars.menuItems["Restore Sidebar…"])
    let restoring = await browser.waitForDialogTitle("Restore Sidebar")
    try require(restoring, "Restore Sidebar… opened no dialog")
    let backup = browser.dialogButton("clair.sidebarBackup")
    try require(backup.appears(within: 15), "The dialog lists no backup")
    backup.click()
    browser.dialogButton("clair.dialogDefault").click()
  }

  /// Leaves one backup, the one that has a tab at `page`, and gives the tab
  /// another address and title there.
  private func keepOnlyBackup(of browser: Browser, withTab page: String, movedTo address: String, title: String) throws {
    let folder = browser.dataDirectory.appending(path: "Sidebar Backups")
    var found = false
    for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
      var backup = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
      var items = backup["items"] as? [[String: Any]] ?? []
      let index = items.firstIndex { (($0["record"] as? [String: Any])?["url"] as? String)?.hasSuffix(page) == true }
      guard let index, !found, var record = items[index]["record"] as? [String: Any] else {
        try FileManager.default.removeItem(at: file)
        continue
      }
      found = true
      (record["url"], record["title"]) = (address, title)
      items[index]["record"] = record
      backup["items"] = items
      try JSONSerialization.data(withJSONObject: backup).write(to: file, options: .atomic)
    }
    try require(found, "No backup has the tab at \(page)")
  }
}
