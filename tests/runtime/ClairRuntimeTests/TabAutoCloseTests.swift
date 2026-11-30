// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Harness {
  /// Settings › General's "Automatically close unpinned tabs", in hours, 0
  /// for Off (auto-close-unpinned-tabs D2). Clair reads it on every sweep, so
  /// it may be written while Clair runs.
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

/// Closing idle unpinned tabs (auto-close-unpinned-tabs task 3.2), with one
/// hour of the setting made one second (D7), so "12 hours" is 12 seconds and
/// the sweep runs every second.
@MainActor
final class TabAutoCloseTests: NativeWindowTestCase {
  static let hourSeconds = ["CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS": "1"]
  let pinsTitle = "Clair pins page"

  /// Starts Clair with one tab showing `page`.
  func start(_ page: String = "index.html") async throws -> (Browser, DevToolsSession) {
    let browser = try await startBrowser(environment: Self.hourSeconds)
    let tab = try await browser.open(url(page))
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    return (browser, tab)
  }

  /// Relaunches Clair on the same profile, with the same clock.
  func relaunch(_ browser: Browser) async throws {
    try await browser.start(environment: Self.hourSeconds)
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
  }

  func isOpen(_ browser: Browser, _ suffix: String) async throws -> Bool {
    try await browser.target(endingWith: suffix) != nil
  }

  /// Idle Today tabs close, one asking before leaving among them, without a
  /// dialog; the shown tab, a pinned tab and a tab playing sound stay;
  /// Restore Last Closed Tab brings one back; and the sound's tab closes once
  /// it has been silent long enough.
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
    _ = try await browser.open(url("pins.html"))
    let pinsActive = await browser.waitForActiveRow(pinsTitle)
    try require(pinsActive, "The pins page isn't active: \(browser.activeRow ?? "none")")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == [self.pinsTitle] }
    try require(pinned, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    _ = try await browser.open(url("counter.html?shown"))
    let shownActive = await browser.waitForActiveRow("Counter shown")
    try require(shownActive, "Counter shown isn't active: \(browser.activeRow ?? "none")")

    // tab-auto-close, "An idle tab" and "A page that would ask".
    let closed = await Harness.wait(for: 45) {
      let idle = try await self.isOpen(browser, "counter.html?idle")
      let asking = try await self.isOpen(browser, "beforeunload.html")
      return !idle && !asking
    }
    XCTAssertTrue(closed, "The idle tabs didn't close: \(browser.tabTitles)")
    XCTAssertFalse(browser.ui.buttons["Leave"].exists, "Closing the idle page asked before leaving")
    // "The tab a window shows", "Playing sound", "A pinned tab".
    let shownOpen = try await isOpen(browser, "counter.html?shown")
    XCTAssertTrue(shownOpen, "The shown tab closed")
    let audioOpen = try await isOpen(browser, "audio.html")
    XCTAssertTrue(audioOpen, "The tab playing sound closed")
    let pinsOpen = try await isOpen(browser, "pins.html")
    XCTAssertTrue(pinsOpen, "The pinned tab's page closed")
    XCTAssertEqual(browser.pinTitles, [pinsTitle], "The pin went")

    // "Restoring": the last tab closed comes back.
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let restored = await Harness.wait(for: 15) {
      let idle = try await self.isOpen(browser, "counter.html?idle")
      let asking = try await self.isOpen(browser, "beforeunload.html")
      return idle || asking
    }
    XCTAssertTrue(restored, "Restore Last Closed Tab brought nothing back: \(browser.tabTitles)")

    // "Sound stops": silent and hidden for 12 more seconds, it closes.
    _ = try await audio.evaluate("stopTone()")
    let silentStays = try await isOpen(browser, "audio.html")
    XCTAssertTrue(silentStays, "The tab closed as soon as its sound stopped")
    let silentCloses = await Harness.wait(for: 45) { try await !self.isOpen(browser, "audio.html") }
    XCTAssertTrue(silentCloses, "The silent tab didn't close: \(browser.tabTitles)")
  }

  /// Off keeps idle tabs; choosing a time while Clair runs closes them; a tab
  /// with a Peek closes with its Peek; and an incognito window's tabs stay.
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

    // An incognito window with two pages, the first hidden.
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let incognito = await Harness.wait(for: 30) { browser.nativeWindows.count == 2 }
    try require(incognito, "No incognito window opened")
    browser.ui.typeText(url("index.html?private-a") + "\n")
    let first = await browser.waitForTarget("index.html?private-a")
    try require(first, "The incognito window didn't open its first page")
    browser.ui.typeKey("t", modifierFlags: .command)
    let field = browser.ui.descendants(matching: .any).matching(identifier: "clair.commandBarField").firstMatch
    let ready = await Harness.wait(for: 15) { field.exists && field.isHittable }
    try require(ready, "Cmd+T didn't open the command bar in the incognito window")
    browser.ui.typeText(url("index.html?private-b") + "\n")
    let second = await browser.waitForTarget("index.html?private-b")
    try require(second, "The incognito window didn't open its second page")

    // tab-auto-close, "Off".
    try await Task.sleep(for: .seconds(16))
    let offIdle = try await isOpen(browser, "counter.html?idle")
    XCTAssertTrue(offIdle, "An idle tab closed while the setting is Off")

    // "Shortening the time": 12 hours, chosen while Clair runs.
    try Harness.setAutoCloseHours(12)
    let closed = await Harness.wait(for: 30) {
      let idle = try await self.isOpen(browser, "counter.html?idle")
      let peek = try await self.isOpen(browser, "peek-target.html?plain")
      let parent = try await self.isOpen(browser, "peek.html")
      return !idle && !peek && !parent
    }
    XCTAssertTrue(closed, "Choosing 12 hours didn't close the idle tabs and the Peek: \(browser.tabTitles)")
    let shownOpen = try await isOpen(browser, "counter.html?shown")
    XCTAssertTrue(shownOpen, "The shown tab closed")
    // "Incognito".
    let privateOpen = try await isOpen(browser, "index.html?private-a")
    XCTAssertTrue(privateOpen, "The incognito window's hidden tab closed")
  }

  /// A Today split closes as one row, once both its pages are idle.
  func testASplitClosesAsOne() async throws {
    executionTimeAllowance = 300
    try Harness.setAutoCloseHours(12)
    let (browser, _) = try await start("counter.html?a")
    _ = try await browser.open(url("split.html"))
    let active = await browser.waitForActiveRow(SplitViewTests.links)
    try require(active, "The page of links isn't active: \(browser.activeRow ?? "none")")
    try browser.splitWithTabFromMenuBar("Counter a")
    let split = await browser.waitForSplitRows { $0.count == 1 }
    try require(split, "No split row: \(browser.splitRows)")
    _ = try await browser.open(url("counter.html?shown"))
    let shown = await browser.waitForActiveRow("Counter shown")
    try require(shown, "Counter shown isn't active: \(browser.activeRow ?? "none")")

    // tab-auto-close, "Both idle".
    let closed = await Harness.wait(for: 45) {
      let a = try await self.isOpen(browser, "counter.html?a")
      let links = try await self.isOpen(browser, "split.html")
      return !a && !links
    }
    XCTAssertTrue(closed, "The idle split didn't close: \(browser.tabTitles) \(browser.splitRows)")
    XCTAssertTrue(browser.splitRows.isEmpty, "The split's row stayed: \(browser.splitRows)")
  }

  /// Idle time survives a relaunch: a tab shown for longer than the setting
  /// and hidden just before quitting stays after the relaunch, and a tab
  /// that went idle before quitting closes once the time while quit adds up.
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
    _ = try await browser.open(url("counter.html?other"))
    let otherActive = await browser.waitForActiveRow("Counter other")
    try require(otherActive, "Counter other isn't active: \(browser.activeRow ?? "none")")
    try await browser.quit()
    try await relaunch(browser)

    // design D3: hidden just now, it counts from when it was hidden, not
    // from when it was first shown.
    let restored = await browser.waitForTarget("counter.html?long", seconds: 30)
    try require(restored, "Counter long wasn't restored")
    try await Task.sleep(for: .seconds(3))
    let stays = try await isOpen(browser, "counter.html?long")
    try require(stays, "A tab hidden just before quitting closed at launch")

    // tab-auto-close, "Time while quit"; browser-window, "Tabs idle past
    // the chosen time": still open when Clair quits, it closes after the
    // launch.
    try await browser.quit()
    try await Task.sleep(for: .seconds(26))
    try await relaunch(browser)
    let restoredAgain = await browser.waitForTarget("pins.html", seconds: 30)
    try require(restoredAgain, "The session wasn't restored: the pinned page didn't come back")
    let closed = await Harness.wait(for: 30) { try await !self.isOpen(browser, "counter.html?long") }
    XCTAssertTrue(closed, "The tab idle while Clair was quit didn't close after the launch")
  }

  /// Settings › General: a card of its own with the five choices, 3 days by
  /// default, and a choice kept across a relaunch (settings-window,
  /// "Automatically close unpinned tabs row" and "… preference").
  func testTheSettingsRow() async throws {
    executionTimeAllowance = 240
    let (browser, tab) = try await start()
    defer { tab.close() }
    browser.ui.typeKey(",", modifierFlags: .command)
    let general = browser.ui.windows["General"]
    try require(general.waitForExistence(timeout: 15), "Settings didn't open on General")
    let picker = general.popUpButtons.matching(identifier: "clair.autoCloseTabsPicker").firstMatch
    try require(picker.waitForExistence(timeout: 10), "General has no Automatically close unpinned tabs menu")
    XCTAssertEqual(picker.value as? String, "3 days", "The menu doesn't show 3 days by default")
    XCTAssertTrue(
      picker.label == "Automatically close unpinned tabs"
        || general.staticTexts["Automatically close unpinned tabs"].exists,
      "The row isn't labelled Automatically close unpinned tabs")
    let location = general.descendants(matching: .any).matching(identifier: "clair.locationBar").firstMatch
    XCTAssertGreaterThan(picker.frame.minY, location.frame.maxY, "The menu isn't below the first card")

    picker.click()
    let titles = picker.menuItems.allElementsBoundByIndex.map(\.title)
    XCTAssertEqual(titles, ["Off", "12 hours", "24 hours", "3 days", "7 days"], "The menu's choices")
    picker.menuItems["12 hours"].click()
    let chosen = await Harness.wait(for: 5) { try Harness.autoCloseHours() == 12 }
    XCTAssertTrue(chosen, "Choosing 12 hours didn't store 12")

    try await browser.quit()
    try await relaunch(browser)
    browser.ui.typeKey(",", modifierFlags: .command)
    let again = browser.ui.windows["General"]
    try require(again.waitForExistence(timeout: 15), "Settings didn't open on General")
    let kept = again.popUpButtons.matching(identifier: "clair.autoCloseTabsPicker").firstMatch
    try require(kept.waitForExistence(timeout: 10), "General has no Automatically close unpinned tabs menu")
    XCTAssertEqual(kept.value as? String, "12 hours", "The choice wasn't kept across a relaunch")
  }
}
