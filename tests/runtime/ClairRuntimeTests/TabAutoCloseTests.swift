// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Harness {
  /// Settings › General's "Automatically close unpinned tabs", in hours, 0
  /// for Off. Clair reads it on every sweep, so it may be written while Clair
  /// runs.
  static func setAutoCloseHours(_ hours: Int) throws {
    let result = try run(
      "/usr/bin/defaults", ["write", bundleID, "ClairCloseUnpinnedTabsAfterHours", "-int", String(hours)])
    try require(result.status == 0, "Couldn't set ClairCloseUnpinnedTabsAfterHours: \(result.output)")
  }

  /// The stored value, or nil when none is.
  static func autoCloseHours() throws -> Int? {
    let result = try run("/usr/bin/defaults", ["read", bundleID, "ClairCloseUnpinnedTabsAfterHours"])
    return result.status == 0 ? Int(result.output.trimmingCharacters(in: .whitespacesAndNewlines)) : nil
  }
}

extension Browser {
  /// When the saved session says the tab whose URL ends with `suffix` was last
  /// in use, read while Clair is quit: the newest value of its tag, in
  /// microseconds since 1601, as Chromium counts.
  func savedLastUse(endingWith suffix: String) throws -> Date {
    let data = try Data(contentsOf: try sessionFile())
    guard let tab = SessionCommands.tabs(in: data).last(where: { $0.url.hasSuffix(suffix) })?.id,
      let value = SessionCommands.tags(in: data, key: Self.lastUseTag).last(where: { $0.tab == tab })?.value,
      let microseconds = Double(value)
    else {
      throw HarnessError("The session doesn't say when \(suffix) was last in use")
    }
    return Date(timeIntervalSince1970: microseconds / 1_000_000 - Self.unixEpoch)
  }

  /// Has the saved session say `date` instead, as if that much more time had
  /// passed while Clair was quit: in Clair's tag and in Chromium's own time the
  /// tab was last active, the later of which counts.
  func setSavedLastUse(endingWith suffix: String, to date: Date) throws {
    let microseconds = Int64((date.timeIntervalSince1970 + Self.unixEpoch) * 1_000_000)
    try tagSavedTab(endingWith: suffix, Self.lastUseTag, String(microseconds))
    let file = try sessionFile()
    guard let tab = SessionCommands.tabs(in: try Data(contentsOf: file)).last(where: { $0.url.hasSuffix(suffix) })?.id
    else {
      throw HarnessError("The session has no tab at \(suffix)")
    }
    func bytes(_ value: some FixedWidthInteger) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    // kCommandLastActiveTime, a struct written as it lies in memory: the tab,
    // four bytes of padding and the time.
    let command = Data([21]) + bytes(tab) + bytes(Int32(0)) + bytes(microseconds)
    let handle = try FileHandle(forWritingTo: file)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: bytes(UInt16(command.count)) + command)
  }

  private static let lastUseTag = "clair_last_used"
  /// 1970 in seconds since 1601.
  private static let unixEpoch: TimeInterval = 11_644_473_600
}

extension SessionCommands {
  /// Each kCommandAddTabExtraData's tab and value for `key`, in the file's
  /// order.
  static func tags(in data: Data, key: String) -> [(tab: Int32, value: String)] {
    let bytes = [UInt8](data)
    func int32(_ at: Int) -> Int32 {
      Int32(bitPattern: (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[at + $1]) << (8 * UInt32($1)) })
    }
    var tags: [(Int32, String)] = []
    var next = 8  // "SNSS" and the version
    while next + 2 <= bytes.count {
      let start = next + 2
      next = start + Int(bytes[next]) + Int(bytes[next + 1]) << 8
      guard next > start, next <= bytes.count else { break }
      guard bytes[start] == 33, start + 9 <= next else { continue }
      // The pickle: its payload's size, the tab, and the key and the value,
      // each a length and bytes padded to four.
      var at = start + 9
      func string() -> String? {
        guard at + 4 <= next else { return nil }
        let length = Int(int32(at)), text = at + 4
        guard length >= 0, text + length <= next else { return nil }
        at = text + (length + 3) / 4 * 4
        return String(decoding: bytes[text..<(text + length)], as: UTF8.self)
      }
      guard string() == key, let value = string() else { continue }
      tags.append((int32(start + 5), value))
    }
    return tags
  }
}

/// Closing idle unpinned tabs, with one hour of the setting made one second,
/// so "12 hours" is 12 seconds and the sweep runs every second.
@MainActor
final class TabAutoCloseTests: NativeWindowTestCase {
  static let hourVariable = "CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS"
  static let hourSeconds = [hourVariable: "1"]
  let pinsTitle = "Clair pins page"

  /// Starts Clair with one tab showing `page`.
  func start(_ page: String = "index.html") async throws -> (Browser, DevToolsSession) {
    let browser = try await startBrowser(environment: Self.hourSeconds)
    let tab = try await browser.open(url(page))
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
    return (browser, tab)
  }

  /// Relaunches Clair on the same profile, with the same clock unless
  /// `hourSeconds` says how long an hour is.
  func relaunch(_ browser: Browser, hourSeconds: Int = 1) async throws {
    try await browser.start(environment: [Self.hourVariable: String(hourSeconds)])
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
  }

  func isOpen(_ browser: Browser, _ suffix: String) async throws -> Bool {
    try await browser.target(endingWith: suffix) != nil
  }

  /// Sleeps until `time`, and not at all once it has passed: for a tab that
  /// has to have been idle for a time, some of which the test's own steps
  /// took.
  func sleep(until time: Date) async throws {
    let left = time.timeIntervalSinceNow
    if left > 0 {
      try await Task.sleep(for: .seconds(left))
    }
  }

  /// Idle Today tabs close, one asking before leaving among them, without a
  /// dialog, and a split as one row; the shown tab, a pinned tab and a tab
  /// playing sound stay; Restore Last Closed Tab brings one back; and the
  /// sound's tab closes once it has been silent long enough.
  func testIdleTabsCloseAndTabsInUseStay() async throws {
    executionTimeAllowance = 300
    try Harness.setAutoCloseHours(12)
    let (browser, leave) = try await start("beforeunload.html")
    // The page asks only after a user gesture, which evaluate() gives.
    _ = try await leave.evaluate("window.guard")
    _ = try await browser.open(url("counter.html?idle"))
    let audio = try await browser.open(url("audio.html"))
    let state = try await audio.evaluate("startTone()") as? String
    try require(state == "running", "The tone didn't start: \(state ?? "nil")")
    _ = try await browser.open(url("counter.html?a"))
    _ = try await browser.open(url("split.html"))
    let linksActive = await browser.waitForActiveRow(SplitViewTests.links)
    try require(linksActive, "The page of links isn't active: \(browser.activeRow ?? "none")")
    try browser.splitWithTabFromMenuBar("Counter a")
    let split = await browser.waitForSplitRows { $0.count == 1 }
    try require(split, "No split row: \(browser.splitRows)")
    _ = try await browser.open(url("pins.html"))
    let pinsActive = await browser.waitForActiveRow(pinsTitle)
    try require(pinsActive, "The pins page isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == [self.pinsTitle] }
    try require(pinned, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    _ = try await browser.open(url("counter.html?shown"))
    let shownActive = await browser.waitForActiveRow("Counter shown")
    try require(shownActive, "Counter shown isn't active: \(browser.activeRow ?? "none")")

    // tab-auto-close, "An idle tab", "A page that would ask" and "Both idle".
    let closed = await Harness.wait(for: 45) {
      let idle = try await self.isOpen(browser, "counter.html?idle")
      let asking = try await self.isOpen(browser, "beforeunload.html")
      let a = try await self.isOpen(browser, "counter.html?a")
      let links = try await self.isOpen(browser, "split.html")
      return !idle && !asking && !a && !links
    }
    XCTAssertTrue(closed, "The idle tabs and split didn't close: \(browser.tabTitles) \(browser.splitRows)")
    XCTAssertTrue(browser.splitRows.isEmpty, "The split's row stayed: \(browser.splitRows)")
    XCTAssertFalse(browser.ui.buttons["Leave"].exists, "Closing the idle page asked before leaving")
    // "The tab a window shows", "Playing sound", "A pinned tab".
    let shownOpen = try await isOpen(browser, "counter.html?shown")
    XCTAssertTrue(shownOpen, "The shown tab closed")
    let audioOpen = try await isOpen(browser, "audio.html")
    XCTAssertTrue(audioOpen, "The tab playing sound closed")
    let pinsOpen = try await isOpen(browser, "pins.html")
    XCTAssertTrue(pinsOpen, "The pinned tab's page closed")
    XCTAssertEqual(browser.pinTitles, [pinsTitle], "The pin went")

    // "Restoring": the last tab closed, whichever it was, comes back.
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let restored = await Harness.wait(for: 15) {
      for page in ["counter.html?idle", "beforeunload.html", "counter.html?a", "split.html"]
      where try await self.isOpen(browser, page) {
        return true
      }
      return false
    }
    XCTAssertTrue(restored, "Restore Last Closed Tab brought nothing back: \(browser.tabTitles)")

    // "Sound stops": silent and hidden for 12 more seconds, it closes.
    _ = try await audio.evaluate("stopTone()")
    let silentStays = try await isOpen(browser, "audio.html")
    XCTAssertTrue(silentStays, "The tab closed as soon as its sound stopped")
    let silentCloses = await Harness.wait(for: 45) { try await !self.isOpen(browser, "audio.html") }
    XCTAssertTrue(silentCloses, "The silent tab didn't close: \(browser.tabTitles)")
  }

  /// Off keeps idle tabs; choosing a time in Settings › General while Clair
  /// runs closes them; a tab with a Peek closes with its Peek; and an
  /// incognito window's tabs stay. The menu's choices and its 3 days by
  /// default are ClairUITests' SettingsTests.
  func testOffShorteningPeeksAndIncognito() async throws {
    executionTimeAllowance = 300
    try Harness.setAutoCloseHours(0)
    let (browser, links) = try await start("peek.html")
    let listed = await browser.waitForActiveRow(PeekTests.links)
    try require(listed, "The page of links isn't active: \(browser.activeRow ?? "none")")
    try await links.shiftClick("plain")
    let peeked = await browser.waitForTarget("peek-target.html?plain")
    try require(peeked, "Shift+clicking the link opened no Peek")
    _ = try await browser.open(url("counter.html?idle"))
    _ = try await browser.open(url("counter.html?shown"))
    let shown = await browser.waitForActiveRow("Counter shown")
    try require(shown, "Counter shown isn't active: \(browser.activeRow ?? "none")")
    let idleSince = Date.now

    // An incognito window with two pages, the first hidden.
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let incognito = await Harness.wait(for: 30) { browser.nativeWindows.count == 2 }
    try require(incognito, "No incognito window opened")
    browser.ui.paste(url("index.html?private-a"))
    browser.ui.typeText("\n")
    let first = await browser.waitForTarget("index.html?private-a")
    try require(first, "The incognito window didn't open its first page")
    browser.ui.typeKey("t", modifierFlags: .command)
    let field = browser.ui.descendants(matching: .any).matching(identifier: "clair.commandBarField").firstMatch
    let ready = await Harness.wait(for: 15) { field.exists && field.isHittable }
    try require(ready, "Cmd+T didn't open the command bar in the incognito window")
    browser.ui.paste(url("index.html?private-b"))
    browser.ui.typeText("\n")
    let second = await browser.waitForTarget("index.html?private-b")
    try require(second, "The incognito window didn't open its second page")
    let privateIdleSince = Date.now

    // A blank window with two pages too (tab-auto-close, "Private windows").
    try await browser.openBlankWindow(["blank-a", "blank-b"].map { (url("counter.html?\($0)"), "Counter \($0)") })
    let blankIdleSince = Date.now

    // tab-auto-close, "Off". The sweep runs every second, and one that took
    // Off for no time at all would close the idle tab at its first: the tab
    // has been hidden through the incognito window's steps, and this makes
    // that six sweeps at least. Only time passing shows a tab staying.
    try await sleep(until: idleSince.addingTimeInterval(6))
    let offIdle = try await isOpen(browser, "counter.html?idle")
    XCTAssertTrue(offIdle, "An idle tab closed while the setting is Off")

    // Settings › General: a card of its own, below the first (settings-window,
    // "Automatically close unpinned tabs row" and "… preference").
    browser.ui.typeKey(",", modifierFlags: .command)
    let general = browser.ui.windows["General"]
    try require(general.appears(within: 15), "Settings didn't open on General")
    let picker = general.popUpButtons.matching(identifier: "clair.autoCloseTabsPicker").firstMatch
    try require(picker.appears(within: 10), "General has no Automatically close unpinned tabs menu")
    XCTAssertEqual(picker.value as? String, "Off", "The menu doesn't show the stored Off")
    XCTAssertTrue(
      picker.label == "Automatically close unpinned tabs"
        || general.staticTexts["Automatically close unpinned tabs"].exists,
      "The row isn't labelled Automatically close unpinned tabs")
    let location = general.descendants(matching: .any).matching(identifier: "clair.locationBar").firstMatch
    XCTAssertGreaterThan(picker.frame.minY, location.frame.maxY, "The menu isn't below the first card")

    // "Shortening the time": 12 hours, chosen while Clair runs.
    picker.click()
    try browser.choose(picker.menuItems["12 hours"])
    let chosen = await Harness.wait(for: 5) { try Harness.autoCloseHours() == 12 }
    XCTAssertTrue(chosen, "Choosing 12 hours didn't store 12")
    let closed = await Harness.wait(for: 30) {
      let idle = try await self.isOpen(browser, "counter.html?idle")
      let peek = try await self.isOpen(browser, "peek-target.html?plain")
      let parent = try await self.isOpen(browser, "peek.html")
      return !idle && !peek && !parent
    }
    XCTAssertTrue(closed, "Choosing 12 hours didn't close the idle tabs and the Peek: \(browser.tabTitles)")
    let shownOpen = try await isOpen(browser, "counter.html?shown")
    XCTAssertTrue(shownOpen, "The shown tab closed")
    // "Incognito": hidden for the 12 seconds and two sweeps more, where a
    // regular window's tab would have closed.
    try await sleep(until: privateIdleSince.addingTimeInterval(14))
    let privateOpen = try await isOpen(browser, "index.html?private-a")
    XCTAssertTrue(privateOpen, "The incognito window's hidden tab closed")
    try await sleep(until: blankIdleSince.addingTimeInterval(14))
    let blankOpen = try await isOpen(browser, "counter.html?blank-a")
    XCTAssertTrue(blankOpen, "The blank window's hidden tab closed")
  }

  /// Idle time survives a relaunch: a tab shown for longer than the setting
  /// and hidden just before quitting stays after the relaunch, and a tab
  /// that went idle before quitting closes once the time while quit adds up.
  ///
  /// How soon a launched Clair closes a tab says little: one that started every
  /// tab's idle time again would close it too, only later. So the time a tab was
  /// last in use is read from the saved session, and has to be the same after a
  /// relaunch, and the last launch's setting is far longer than the test waits.
  func testIdleTimeAcrossARelaunch() async throws {
    executionTimeAllowance = 400
    // 24 seconds, so a relaunch takes well under the setting.
    try Harness.setAutoCloseHours(24)
    // A pinned page, never closed this way, comes back with each restore and
    // shows that it has run.
    let (browser, _) = try await start("pins.html")
    let pinsActive = await browser.waitForActiveRow(pinsTitle)
    try require(pinsActive, "The pins page isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == [self.pinsTitle] }
    try require(pinned, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    _ = try await browser.open(url("counter.html?long"))
    let longActive = await browser.waitForActiveRow("Counter long")
    try require(longActive, "Counter long isn't active: \(browser.activeRow ?? "none")")
    try await Task.sleep(for: .seconds(27))
    let hiding = Date.now
    _ = try await browser.open(url("counter.html?other"))
    let otherActive = await browser.waitForActiveRow("Counter other")
    try require(otherActive, "Counter other isn't active: \(browser.activeRow ?? "none")")
    let hidden = Date.now
    try await browser.quit()
    let lastUse = try browser.savedLastUse(endingWith: "counter.html?long")
    // The sweep marks the shown tab every second, and hiding it marks it again.
    XCTAssertTrue(
      lastUse > hiding.addingTimeInterval(-2) && lastUse <= hidden,
      "The session has Counter long last in use at \(lastUse), not between \(hiding) and \(hidden), as it was hidden")
    try await relaunch(browser)

    // Hidden just now, it counts from when it was hidden, not from when it
    // was first shown.
    let restored = await browser.waitForTarget("counter.html?long", seconds: 30)
    try require(restored, "Counter long wasn't restored")
    try await Task.sleep(for: .seconds(3))
    let stays = try await isOpen(browser, "counter.html?long")
    try require(stays, "A tab hidden just before quitting closed at launch")

    // Its idle time didn't start again with that launch.
    try await browser.quit()
    let lastUseAgain = try browser.savedLastUse(endingWith: "counter.html?long")
    XCTAssertEqual(lastUseAgain, lastUse, "The relaunch changed when Counter long was last in use")

    // tab-auto-close, "Time while quit"; browser-window, "Tabs idle past
    // the chosen time": still open when Clair quits, it closes after the
    // launch. The setting is 24 minutes for this one, and the tab's last use an
    // hour earlier, so only a tab that counts the time while Clair was quit can
    // close within the wait, however slow the launch.
    try browser.setSavedLastUse(endingWith: "counter.html?long", to: lastUse.addingTimeInterval(-3600))
    try await relaunch(browser, hourSeconds: 60)
    let restoredAgain = await browser.waitForTarget("pins.html", seconds: 30)
    try require(restoredAgain, "The session wasn't restored: the pinned page didn't come back")
    let closed = await Harness.wait(for: 30) { try await !self.isOpen(browser, "counter.html?long") }
    XCTAssertTrue(closed, "The tab idle while Clair was quit didn't close after the launch")
  }
}
