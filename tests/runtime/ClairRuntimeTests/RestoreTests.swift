// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Reopens Clair as a click on its Dock icon does: with no window open, it
  /// opens one (applicationShouldHandleReopen).
  func clickDockIcon() throws {
    let result = try Harness.run("/usr/bin/open", ["-a", appPath.path])
    try require(result.status == 0, "open -a didn't reopen Clair: \(result.output)")
  }

  /// Closes the key window, the last one, with Shift+Cmd+W, leaving a page
  /// that asks, and waits until no window and no page is left.
  func closeLastWindow() async throws {
    ui.typeKey("w", modifierFlags: [.command, .shift])
    let leave = ui.buttons["Leave"]
    if leave.waitForExistence(timeout: 3) {
      leave.click()
    }
    let closed = await Harness.wait(for: 30) {
      let pages = try await self.pageTargets()
      return self.visibleNativeWindowCount == 0 && pages.isEmpty
    }
    try require(closed, "The last window didn't close: \(try await pageTargets().map(\.url))")
  }

  /// keep-today-tabs-on-last-window-close D3: the profiles Local State lists
  /// as waiting for their kept tabs to come back, read while Clair isn't
  /// running.
  func reopenProfiles() throws -> [String] {
    let data = try Data(contentsOf: dataDirectory.appending(path: "Local State"))
    let state = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let clair = state?["clair"] as? [String: Any]
    return clair?["reopen_profiles"] as? [String] ?? []
  }

  /// Waits for one window, on `space`, showing `row`, which nothing else
  /// opened over it.
  func waitForReopenedWindow(on space: String, showing row: String, _ when: String) async throws {
    let one = await Harness.wait(for: 60) { self.visibleNativeWindowCount == 1 }
    try require(one, "No window opened \(when)")
    let onSpace = await waitForSpace(space, seconds: 30)
    XCTAssertTrue(onSpace, "The window shows \(spaceName), not \(space), \(when)")
    let onRow = await waitForActiveRow(row, seconds: 30)
    XCTAssertTrue(onRow, "The window shows \(activeRow ?? "none"), not \(row), \(when)")
  }
}

extension Browser {
  /// The default profile's newest session file, the one written in clear.
  func sessionFile() throws -> URL {
    let folder = dataDirectory.appending(path: "Default/Sessions")
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.hasPrefix("Session_") }
    guard let newest = files.max(by: { $0.lastPathComponent < $1.lastPathComponent }) else {
      throw HarnessError("The default profile has no session file")
    }
    return newest
  }

  /// Marks the saved tab whose URL ends with `suffix` as bound to `pin`, as
  /// an earlier version wrote a pinned tab's or favorite's page: Chromium's
  /// kCommandAddTabExtraData, appended to the session while Clair is quit,
  /// which a restore reads after the commands before it.
  func bindSavedTab(endingWith suffix: String, toPin pin: String) throws {
    let file = try sessionFile()
    let data = try Data(contentsOf: file)
    guard let tab = SessionCommands.tabs(in: data).last(where: { $0.url.hasSuffix(suffix) })?.id else {
      throw HarnessError("The session has no tab at \(suffix)")
    }
    var payload = Pickle()
    payload.int32(tab)
    payload.string("clair_pin")
    payload.string(pin)
    let body = payload.data()
    var command = Data()
    withUnsafeBytes(of: UInt16(body.count + 1).littleEndian) { command.append(contentsOf: $0) }
    command.append(33)  // kCommandAddTabExtraData
    command.append(body)
    let handle = try FileHandle(forWritingTo: file)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: command)
  }
}

/// Reads Chromium's session file (SNSS): each tab's saved navigations.
enum SessionCommands {
  /// Each kCommandUpdateTabNavigation's tab and URL, in the file's order.
  static func tabs(in data: Data) -> [(id: Int32, url: String)] {
    let bytes = [UInt8](data)
    func int32(_ at: Int) -> Int32? {
      guard at + 4 <= bytes.count else { return nil }
      return Int32(bitPattern: UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16
        | UInt32(bytes[at + 3]) << 24)
    }
    var tabs: [(Int32, String)] = []
    var at = 8  // "SNSS" and the version
    while at + 2 <= bytes.count {
      let size = Int(bytes[at]) | Int(bytes[at + 1]) << 8
      let start = at + 2
      at = start + size
      guard size > 0, at <= bytes.count else { break }
      // The pickle: its payload's size, then the tab, the index and the URL.
      guard bytes[start] == 6, let tab = int32(start + 5), let length = int32(start + 13), length >= 0,
        start + 17 + Int(length) <= at
      else { continue }
      let url = String(decoding: bytes[(start + 17)..<(start + 17 + Int(length))], as: UTF8.self)
      tabs.append((tab, url))
    }
    return tabs
  }
}

/// Quitting and relaunching, with "When opening Clair, restore windows from
/// previous session" on and off (add-spaces D11, add-profiles D6). Each test
/// sets up everything one relaunch checks, since the relaunch is what takes
/// the time; its steps check separate state, so a failure names what didn't
/// come back.
@MainActor
final class RestoreTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Adds a "Work" profile from Settings and a Space "Work" using it, and
  /// shows that Space.
  func addWorkSpace(_ browser: Browser) async throws {
    try browser.openProfilesPage()
    try await browser.addProfile("Work")
    browser.ui.windows["Profiles"].typeKey("w", modifierFlags: .command)
    browser.nativeWindow.click()
    try await browser.createSpace("Work", profile: "Work")
  }

  /// Moves and sizes the window that shows `tab`.
  func setBounds(of tab: DevToolsSession, in browser: Browser, _ bounds: [String: Int]) async throws {
    let session = try await browser.browserSession()
    defer { session.close() }
    let id = try await tab.targetID(in: browser) ?? ""
    let window = try await session.send("Browser.getWindowForTarget", ["targetId": id])
    try await session.send("Browser.setWindowBounds", ["windowId": window["windowId"] as? Int ?? 0, "bounds": bounds])
  }

  /// The native windows, left to right.
  func windowsLeftToRight(_ browser: Browser, count: Int, seconds: TimeInterval = 30) async throws -> [NativeWindow] {
    try await browser.waitForNativeWindows(count, seconds: seconds).sorted { $0.frame.minX < $1.frame.minX }
  }

  /// Whether a frame is `expected`, to assertFrame's accuracy.
  func isClose(_ frame: CGRect, _ expected: CGRect) -> Bool {
    abs(frame.minX - expected.minX) <= 2 && abs(frame.minY - expected.minY) <= 2
      && abs(frame.width - expected.width) <= 2 && abs(frame.height - expected.height) <= 2
  }

  /// Checks `window`'s frame against `expected`, naming `when`.
  func assertFrame(_ window: NativeWindow, _ expected: CGRect, _ when: String) {
    let frame = window.frame
    XCTAssertEqual(frame.minX, expected.minX, accuracy: 2, "A window came back elsewhere \(when): \(frame) vs \(expected)")
    XCTAssertEqual(frame.minY, expected.minY, accuracy: 2, "A window came back elsewhere \(when): \(frame) vs \(expected)")
    XCTAssertEqual(frame.width, expected.width, accuracy: 2, "A window came back at another width \(when): \(frame) vs \(expected)")
    XCTAssertEqual(frame.height, expected.height, accuracy: 2, "A window came back at another height \(when): \(frame) vs \(expected)")
  }

  /// With restoring on, one window of one profile comes back on the Space
  /// and tab it showed, both Spaces' tabs in order and a new tab page left
  /// in Home gone; Restore Last Closed Tab returns a tab to its Space and
  /// shows it.
  /// split-pins-by-copy D3: a Today split an earlier version saved with a
  /// favorite's own page comes back as its Today tab alone, in the split's
  /// place, and the page open with its favorite (tasks 4.3). The session is
  /// this version's, its tab marked as the favorite's while Clair is quit,
  /// as an earlier version wrote it.
  func testASavedSplitWithAFavoritesPageComesBackSeparated() async throws {
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(true)
    let browser = try await startBrowser()
    let pins = try await browser.open(url("pins.html"))
    pins.close()
    browser.ui.activate()
    _ = await browser.waitForActiveRow("Clair pins page")
    try browser.tabMenuItem("Pin to Favorites").click()
    let favorited = await browser.waitForFavorites { $0 == ["Clair pins page"] }
    try require(favorited, "Tabs › Pin to Favorites made no favorite: \(browser.favoriteTitles)")
    // Its page closes, keeping the favorite, so that the marked tab is its
    // only page.
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTarget("pins.html", open: false)
    try require(closed, "Cmd+W didn't close the favorite's page")

    for name in ["a", "b"] {
      let page = try await browser.open(url("counter.html?\(name)"))
      page.close()
    }
    let listed = await browser.waitForTabs { ["Counter a", "Counter b"].allSatisfy($0.contains) }
    try require(listed, "The counters didn't open: \(browser.tabTitles)")
    try browser.splitWithTab("Counter b", inMenuOf: try XCTUnwrap(browser.tabRow("Counter a")))
    let split = "Counter a, Counter b"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split: \(browser.splitRows)")
    let place = try XCTUnwrap(browser.todayRows.firstIndex(of: split))

    try await browser.relaunch {
      let favorite = try browser.pinRecords().first { ($0.value["url"] as? String)?.hasSuffix("pins.html") == true }
      try browser.bindSavedTab(endingWith: "counter.html?b", toPin: try XCTUnwrap(favorite?.key))
    }
    let separated = await Harness.wait(for: 30) {
      browser.todayRows.firstIndex(of: "Counter a") == place && browser.splitRows.isEmpty
    }
    XCTAssertTrue(separated, "The saved split didn't come back as Counter a alone, in its place: \(browser.todayRows)")
    XCTAssertFalse(browser.tabTitles.contains("Counter b"), "The favorite's page came back as a Today tab")
    let open = try await browser.target(endingWith: "counter.html?b")
    XCTAssertNotNil(open, "The favorite's page didn't come back open")
  }

  func testRestoringOnKeepsSpacesAndClosedTabs() async throws {
    try Harness.setRestoreWindows(true)
    let (browser, h1) = try await startWithPage("counter.html?h1")
    let h2 = try await browser.open(counter("h2"))
    try await browser.createSpace("Work")
    var work: [DevToolsSession] = []
    for name in ["w1", "w2", "w3"] {
      work.append(try await browser.open(counter(name)))
    }
    // Leave Work with its three tabs: close the new tab page it opened with.
    browser.tabRow("New Tab")?.click()
    if browser.tabTitles.count > 3 {
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let listed = await browser.waitForTabs { $0 == ["Counter w3", "Counter w2", "Counter w1"] }
    try require(listed, "Work doesn't list its three tabs: \(browser.tabTitles)")
    let workRows = browser.tabTitles
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    // A new tab page left open at quit doesn't come back (add-profiles D6).
    let homeRows = browser.tabTitles.filter { $0 != "New Tab" }
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    browser.tabRow("Counter w2")?.click()
    _ = await browser.waitForActiveRow("Counter w2")

    // Let session restore write the tabs.
    try await Task.sleep(for: .seconds(3))
    ([h1, h2] + work).forEach { $0.close() }
    try await browser.quit()
    try await browser.start()
    // What follows waits for what it checks.
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let restored = await browser.waitForSpace("Work", seconds: 60)
    try require(restored, "The window doesn't show the Space it showed: \(browser.spaceName)")
    let rowsBack = await browser.waitForTabs(60) { $0 == workRows }
    XCTAssertTrue(rowsBack, "Work's tabs didn't come back in order: \(browser.tabTitles) vs \(workRows)")
    let active = await browser.waitForActiveRow("Counter w2", seconds: 30)
    XCTAssertTrue(active, "The window came back on \(browser.activeRow ?? "none"), not Counter w2")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeBack = await browser.waitForTabs { $0 == homeRows }
    XCTAssertTrue(homeBack, "Home's tabs didn't come back: \(browser.tabTitles) vs \(homeRows)")

    // Restore Last Closed Tab returns a tab to its Space and shows it.
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    browser.tabRow("Counter w2")?.click()
    _ = await browser.waitForActiveRow("Counter w2")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTabs { !$0.contains("Counter w2") }
    try require(closed, "Cmd+W didn't close w2")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let back = await browser.waitForSpace("Work")
    XCTAssertTrue(back, "Restoring the tab didn't show its Space")
    let inWork = await browser.waitForTabs { $0.contains("Counter w2") }
    XCTAssertTrue(inWork, "The restored tab isn't in Work: \(browser.tabTitles)")
  }

  /// With restoring on, two windows of one profile come back where they
  /// were, at their size, on two relaunches: A on the tab it showed, B, which
  /// showed a new tab page, on its Space's most recently active tab A doesn't
  /// show (refine-tab-close-and-launch D5), with no new tab page, and the
  /// Space's tabs, opened in both, in order.
  func testRestoringOnKeepsTwoWindows() async throws {
    try Harness.setRestoreWindows(true)
    let (browser, h1) = try await startWithPage("counter.html?h1")
    let h2 = try await browser.open(counter("h2"))
    // A on the left, B on the right, at different sizes. Both fit the hosted
    // runner's 1024×768 screen, which would clamp them, and A's sidebar
    // stays clear of B.
    try await setBounds(of: h2, in: browser, ["left": 0, "top": 40, "width": 600, "height": 560])
    let bHome = try await browser.open(counter("b-home"), newWindow: true)
    _ = try await browser.waitForNativeWindows(2)
    try await setBounds(of: bHome, in: browser, ["left": 420, "top": 40, "width": 600, "height": 640])
    // B ends on a new tab page.
    let newTab = try await browser.open("chrome://newtab/")
    try await Task.sleep(for: .seconds(1))
    let windows = try await windowsLeftToRight(browser, count: 2)
    let onNewTab = await windows[1].waitForActiveRow("New Tab")
    try require(onNewTab, "B isn't on its new tab page: \(windows[1].activeRow ?? "none")")
    let onH2 = await windows[0].waitForActiveRow("Counter h2")
    try require(onH2, "A doesn't show Counter h2: \(windows[0].activeRow ?? "none")")
    let homeRows = windows[1].tabTitles.filter { $0 != "New Tab" }
    let frames = windows.map(\.frame)

    // Let session restore write the tabs and the windows' bounds.
    try await Task.sleep(for: .seconds(3))
    [h1, h2, bHome, newTab].forEach { $0.close() }
    for launch in ["first", "second"] {
      try await browser.quit()
      try await browser.start()
      let back = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 2 }
      try require(back, "Both windows didn't come back (\(launch) relaunch): \(browser.visibleNativeWindowCount)")
      // Until the windows take their frames; the checks below say which didn't.
      _ = await Harness.wait(for: 15) {
        let windows = browser.nativeWindows.sorted { $0.frame.minX < $1.frame.minX }
        return windows.count == 2 && zip(windows, frames).allSatisfy { self.isClose($0.frame, $1) }
      }
      let restored = try await windowsLeftToRight(browser, count: 2)
      for (window, frame) in zip(restored, frames) {
        assertFrame(window, frame, "(\(launch) relaunch)")
      }
      let aActive = await restored[0].waitForActiveRow("Counter h2", seconds: 30)
      XCTAssertTrue(aActive, "A came back on \(restored[0].activeRow ?? "none") (\(launch) relaunch)")
      let bActive = await restored[1].waitForActiveRow("Counter b-home", seconds: 30)
      XCTAssertTrue(bActive, "B came back on \(restored[1].activeRow ?? "none") (\(launch) relaunch)")
      let rows = await restored[1].waitForTabs(30) { $0 == homeRows }
      XCTAssertTrue(rows, "Home's tabs didn't come back in order (\(launch) relaunch): \(restored[1].tabTitles) vs \(homeRows)")
      let newTabPages = try await browser.newTabPageCount()
      XCTAssertEqual(newTabPages, 0, "A new tab page came back or opened (\(launch) relaunch)")
      // Let session restore write the restored windows before quitting again.
      if launch == "first" {
        try await Task.sleep(for: .seconds(3))
      }
    }
  }

  /// With restoring on, a window of two profiles, resized and quit while it
  /// shows Work, of the second profile, comes back as one window at its
  /// frame, on Work's tab, on two relaunches (add-profiles D6, #192); then
  /// Restore Last Closed Tab, chosen in Home, brings back a tab Work closed.
  func testRestoringOnKeepsAWindowOfTwoProfiles() async throws {
    try Harness.setRestoreWindows(true)
    let (browser, h1) = try await startWithPage("counter.html?h1")
    let h2 = try await browser.open(counter("h2"))
    try await addWorkSpace(browser)
    var work: [DevToolsSession] = []
    for name in ["w1", "w2", "w3"] {
      work.append(try await browser.open(counter(name)))
    }
    browser.tabRow("New Tab")?.click()
    if browser.tabTitles.count > 3 {
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let listed = await browser.waitForTabs { $0 == ["Counter w3", "Counter w2", "Counter w1"] }
    try require(listed, "Work doesn't list its three tabs: \(browser.tabTitles)")
    let workRows = browser.tabTitles
    browser.tabRow("Counter w2")?.click()
    _ = await browser.waitForActiveRow("Counter w2")
    // Resized while it shows Work.
    try await setBounds(of: work[1], in: browser, ["left": 0, "top": 40, "width": 600, "height": 560])
    try await Task.sleep(for: .seconds(1))
    let frame = try await windowsLeftToRight(browser, count: 1)[0].frame

    try await Task.sleep(for: .seconds(3))
    ([h1, h2] + work).forEach { $0.close() }
    for launch in ["first", "second"] {
      try await browser.quit()
      try await browser.start()
      try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back (\(launch) relaunch)")
      // Each profile restores in turn; give the later one time to join.
      try await Task.sleep(for: .seconds(5))
      XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The window came back split (\(launch) relaunch)")
      let window = try await windowsLeftToRight(browser, count: 1)[0]
      assertFrame(window, frame, "(\(launch) relaunch)")
      let onWork = await browser.waitForSpace("Work", seconds: 30)
      XCTAssertTrue(onWork, "The window doesn't show Work (\(launch) relaunch): \(browser.spaceName)")
      let rows = await browser.waitForTabs(30) { $0 == workRows }
      XCTAssertTrue(rows, "Work's tabs didn't come back in order (\(launch) relaunch): \(browser.tabTitles)")
      let active = await browser.waitForActiveRow("Counter w2", seconds: 30)
      XCTAssertTrue(active, "The window came back on \(browser.activeRow ?? "none") (\(launch) relaunch)")
      // Let session restore write the restored window before quitting again.
      if launch == "first" {
        try await Task.sleep(for: .seconds(3))
      }
    }

    // Restore Last Closed Tab, chosen while Home shows, brings back Work's
    // tab in Work, in the same window.
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTabs { !$0.contains("Counter w2") }
    try require(closed, "Cmd+W didn't close w2")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let toWork = await browser.waitForSpace("Work")
    XCTAssertTrue(toWork, "Restoring the tab didn't show its Space: \(browser.spaceName)")
    let inWork = await browser.waitForTabs { $0.contains("Counter w2") }
    XCTAssertTrue(inWork, "The restored tab isn't in Work: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Restoring the tab opened another window")
  }

  /// With restoring on, two windows showing tabs of Work, of the second
  /// profile, both come back on their tabs.
  func testRestoringOnKeepsTwoWindowsOfAnotherProfile() async throws {
    try Harness.setRestoreWindows(true)
    let (browser, home) = try await startWithPage("counter.html?home")
    try await addWorkSpace(browser)
    let work = try await browser.open(counter("work"))
    browser.tabRow("Counter work")?.click()
    _ = await browser.waitForActiveRow("Counter work")
    let other = try await browser.open(counter("other"), newWindow: true)
    _ = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 2 }
    try await Task.sleep(for: .seconds(3))
    [home, work, other].forEach { $0.close() }
    try await browser.quit()
    try await browser.start()
    let two = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 2 }
    XCTAssertTrue(two, "Both windows didn't come back: \(browser.visibleNativeWindowCount)")
    let expected = ["Counter other", "Counter work"]
    // Until each window shows its tab; the check below says what they show.
    _ = await Harness.wait(for: 15) { browser.nativeWindows.map { $0.activeRow ?? "" }.sorted() == expected }
    let rows = browser.nativeWindows.map { $0.activeRow ?? "" }.sorted()
    XCTAssertEqual(rows, expected, "The windows don't show their tabs: \(rows)")
  }

  /// With restoring off, pinned tabs, favorites and names come back with one
  /// window, on the Space last shown, on one of its tabs, with no new tab page
  /// and no command bar; the second window's tabs are in the Space it showed;
  /// and two profiles show no profile picker.
  func testRelaunchWithRestoringOff() async throws {
    try Harness.setRestoreWindows(false)
    let pinsTitle = "Clair pins page"
    let (browser, tab) = try await startWithPage("pins.html")
    _ = await browser.waitForActiveRow(pinsTitle)
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == [pinsTitle] }
    try require(pinned, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    let fav = try await browser.open(url("counter.html?fav"))
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    _ = await browser.waitForFavorites { $0 == ["Counter fav"] }
    let closed = try await browser.open(url("counter.html?closed"))
    _ = await browser.waitForActiveRow("Counter closed")
    browser.ui.typeKey("d", modifierFlags: .command)
    _ = await browser.waitForPins { $0.count == 2 }
    browser.ui.typeKey("w", modifierFlags: .command)
    _ = await browser.waitForTarget("?closed", open: false)
    let named = try await browser.open(url("counter.html?named"))
    _ = await browser.waitForActiveRow("Counter named")
    try browser.choose("Rename…", inMenuOf: try XCTUnwrap(browser.tabRow("Counter named")))
    let field = browser.element("clair.renameField")
    try require(field.waitForExistence(timeout: 5), "Rename… opened no field")
    try await Task.sleep(for: .seconds(0.5))
    field.typeText("Fruit Co\r")
    _ = await browser.waitForTabs { $0.contains("Fruit Co") }
    // The pinned tab navigated away from its pinned URL.
    try await tab.click("same")
    _ = await browser.waitForPins { $0.contains("Clair pins guide") }
    // "Open the New Tab page", set as the settings page would.
    let settings = try await browser.open("chrome://settings")
    _ = try await settings.evaluate(
      "(async () => { await chrome.settingsPrivate.setPref('session.restore_on_startup', 5); return 1; })()")
    // The sections, searched for through every shadow root once the page
    // has drawn them.
    let sections = """
      (() => { const find = (root, selector) => { const hit = root.querySelector(selector); if (hit) return hit;
        for (const element of root.querySelectorAll('*')) { if (element.shadowRoot) {
          const found = find(element.shadowRoot, selector); if (found) return found; } } return null; };
        const shown = (s) => { const a = find(document, s); return !!a && !a.hidden; };
        return [shown('a[href="/appearance"]'), shown('a[href="/onStartup"]')]; })()
      """
    var onStartup: [Bool]?
    _ = await Harness.wait(for: 15) {
      onStartup = try await settings.evaluate(sections) as? [Bool]
      return onStartup?.first == true
    }
    XCTAssertEqual(onStartup?.first, true, "Couldn't read chrome://settings' sections")
    XCTAssertEqual(onStartup?.last, false, "chrome://settings shows On startup")
    settings.close()

    // Work, of another profile, holds a tab; a second window opens on Work
    // and, last active, shows Home.
    try await addWorkSpace(browser)
    let work = try await browser.open(counter("work"))
    let other = try await browser.open(counter("other"), newWindow: true)
    _ = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 2 }
    browser.ui.typeKey("1", modifierFlags: .control)
    try await Task.sleep(for: .seconds(3))
    [tab, fav, closed, named, work, other].forEach { $0.close() }
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    let one = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 1 }
    XCTAssertTrue(one, "Clair didn't come back as one window: \(browser.visibleNativeWindowCount)")
    let picker = try await browser.pageTargets().contains { $0.url.hasPrefix("chrome://profile-picker") }
    XCTAssertFalse(picker, "Chromium's profile picker showed at launch")
    let onHome = await browser.waitForSpace("Home", seconds: 30)
    XCTAssertTrue(onHome, "The window doesn't show the Space last shown: \(browser.spaceName)")
    // Home has open tabs: it shows one of them, as switching to it would.
    XCTAssertFalse(
      browser.element("clair.commandBarField").waitForExistence(timeout: 3), "The launch opened the command bar")
    let noNewTabPage = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://newtab") }.isEmpty
    XCTAssertTrue(noNewTabPage, "The launch opened a new tab page in a Space with tabs")

    let pins = await browser.waitForPins(60) { $0 == ["Clair pins guide", "Counter closed"] }
    XCTAssertTrue(pins, "The pinned tabs didn't come back in order: \(browser.pinTitles)")
    let favorites = await browser.waitForFavorites { $0 == ["Counter fav"] }
    XCTAssertTrue(favorites, "The favorite didn't come back: \(browser.favoriteTitles)")
    let open = await browser.waitForTarget("pins-same.html", seconds: 30)
    XCTAssertTrue(open, "The open pinned tab didn't come back at the URL it showed")
    let favoriteOpen = await browser.waitForTarget("?fav")
    XCTAssertTrue(favoriteOpen, "The open favorite didn't come back open")
    let stillClosed = try await browser.target(endingWith: "?closed")
    XCTAssertNil(stillClosed, "A pinned tab without a page came back open")
    let name = await browser.waitForTabs { $0.contains("Fruit Co") }
    XCTAssertTrue(name, "The name didn't come back: \(browser.tabTitles)")

    // The second window opened on Work, the Space shown then.
    browser.ui.typeKey("2", modifierFlags: .control)
    let workBack = await browser.waitForTabs(30) { $0.contains("Counter work") && $0.contains("Counter other") }
    XCTAssertTrue(workBack, "Work doesn't list its tabs: \(browser.tabTitles)")
  }

  /// With restoring off, a relaunch onto a Space with tabs shows the tab last
  /// active in it, here not its top row, with no new tab page and no command
  /// bar (browser-window spec, "Windows restored at launch").
  func testRelaunchShowsTheSpacesLastActiveTab() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?a")
    _ = await browser.waitForActiveRow("Counter a")
    let other = try await browser.open(counter("b"))
    _ = await browser.waitForActiveRow("Counter b")
    // "Counter b", the newer, is the top row; "Counter a" is shown last.
    try XCTUnwrap(browser.tabRow("Counter a")).click()
    let onA = await browser.waitForActiveRow("Counter a")
    try require(onA, "Clicking Counter a's row didn't show it: \(browser.activeRow ?? "none")")
    try await Task.sleep(for: .seconds(3))
    [home, other].forEach { $0.close() }
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    let shown = await browser.waitForActiveRow("Counter a", seconds: 30)
    XCTAssertTrue(shown, "The relaunch doesn't show Home's last active tab: \(browser.activeRow ?? "none")")
    XCTAssertFalse(
      browser.element("clair.commandBarField").waitForExistence(timeout: 3), "The launch opened the command bar")
    let newTabPages = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://newtab") }.count
    XCTAssertEqual(newTabPages, 0, "The launch opened a new tab page in a Space with tabs")
    XCTAssertFalse(browser.tabTitles.contains("New Tab"), "Home lists a new tab page: \(browser.tabTitles)")
  }

  /// With restoring off (refine-tab-close-and-launch D5): a relaunch onto a
  /// Space with tabs, while another Space has tabs too, shows a restored tab
  /// with no new tab page in either list; a relaunch onto an empty Space
  /// while a favorite is open shows the favorite, with no new tab page and
  /// the command bar closed (browser-window spec, "Windows restored at
  /// launch").
  func testRelaunchWithRestoringOffPrefersARestoredTabOrAFavorite() async throws {
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?a")
    _ = await browser.waitForActiveRow("Counter a")
    try await browser.createSpace("Work")
    let work = try await browser.open(counter("w"))
    _ = await browser.waitForActiveRow("Counter w")
    browser.tabRow("New Tab")?.click()
    if browser.tabTitles.count > 1 {
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let workRows = await browser.waitForTabs { $0 == ["Counter w"] }
    try require(workRows, "Work doesn't list Counter w alone: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(3))
    [home, work].forEach { $0.close() }
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window doesn't show the Space last shown: \(browser.spaceName)")
    let shown = await browser.waitForActiveRow("Counter w", seconds: 30)
    XCTAssertTrue(shown, "The relaunch doesn't show Work's restored tab: \(browser.activeRow ?? "none")")
    XCTAssertFalse(
      browser.element("clair.commandBarField").waitForExistence(timeout: 3), "The launch opened the command bar")
    var newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 0, "The launch opened a new tab page in a Space with tabs")
    XCTAssertEqual(browser.tabTitles, ["Counter w"], "Work's list isn't its restored tab")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeRows = await browser.waitForTabs { $0 == ["Counter a"] }
    XCTAssertTrue(homeRows, "Home doesn't list its restored tab alone: \(browser.tabTitles)")

    // An empty Space last shown, with an open favorite.
    let fav = try await browser.open(counter("fav"))
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    let favorite = await browser.waitForFavorites { $0 == ["Counter fav"] }
    try require(favorite, "Pin to Favorites didn't add a tile: \(browser.favoriteTitles)")
    try await browser.createSpace("Travel")
    let empty = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(empty, "Travel doesn't list its new tab page alone: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(3))
    fav.close()
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    let onTravel = await browser.waitForSpace("Travel", seconds: 30)
    XCTAssertTrue(onTravel, "The window doesn't show the empty Space last shown: \(browser.spaceName)")
    var favoritePage: DevToolsSession?
    let favShown = await Harness.wait(for: 30) {
      guard let target = try await browser.target(endingWith: "?fav") else { return false }
      favoritePage = try await browser.session(onTarget: target.id)
      return try await browser.visibility(of: try XCTUnwrap(favoritePage)) == "visible"
    }
    favoritePage?.close()
    XCTAssertTrue(favShown, "The relaunch onto the empty Space doesn't show the open favorite")
    XCTAssertFalse(
      browser.element("clair.commandBarField").waitForExistence(timeout: 3), "The launch opened the command bar")
    newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 0, "The launch opened a new tab page beside the favorite")
    XCTAssertTrue(browser.tabTitles.isEmpty, "Travel lists \(browser.tabTitles)")
  }

  /// With restoring on, a window quit on a new tab page comes back on its
  /// Space's restored tab; with none, on one new tab page with the command
  /// bar; with none but an open favorite, on the favorite (browser-window
  /// spec, "New tab pages aren't restored").
  func testRestoringOnAWindowQuitOnANewTabPage() async throws {
    executionTimeAllowance = 400
    try Harness.setRestoreWindows(true)
    let (browser, docs) = try await startWithPage("counter.html?docs")
    _ = await browser.waitForActiveRow("Counter docs")
    // Home lists Docs and the launch's new tab page, which the window shows.
    try require(browser.tabRow("New Tab") != nil, "Home lists no new tab page: \(browser.tabTitles)")
    browser.tabRow("New Tab")?.click()
    let onNewTab = await browser.waitForActiveRow("New Tab")
    try require(onNewTab, "The window doesn't show its new tab page: \(browser.activeRow ?? "none")")
    try await Task.sleep(for: .seconds(3))
    docs.close()
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let onDocs = await browser.waitForActiveRow("Counter docs", seconds: 30)
    XCTAssertTrue(onDocs, "The window came back on \(browser.activeRow ?? "none"), not Docs")
    var newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 0, "A new tab page came back or opened beside Docs")
    XCTAssertEqual(browser.tabTitles, ["Counter docs"], "Home doesn't list Docs alone")

    // A Space with no other tab, and no open favorite.
    try await browser.createSpace("Work")
    let onlyPage = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(onlyPage, "Work doesn't list its new tab page alone: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(3))
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window doesn't show Work: \(browser.spaceName)")
    let one = await browser.waitForTabs(30) { $0 == ["New Tab"] }
    XCTAssertTrue(one, "Work doesn't list one new tab page: \(browser.tabTitles)")
    newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 1, "\(newTabPages) new tab pages are open")
    XCTAssertTrue(
      browser.element("clair.commandBarField").waitForExistence(timeout: 10), "The command bar isn't open")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeRows = await browser.waitForTabs { $0 == ["Counter docs"] }
    XCTAssertTrue(homeRows, "Home doesn't list Docs: \(browser.tabTitles)")

    // A Space with no other tab, while a favorite is open.
    let fav = try await browser.open(counter("fav"))
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    let favorite = await browser.waitForFavorites { $0 == ["Counter fav"] }
    try require(favorite, "Pin to Favorites didn't add a tile: \(browser.favoriteTitles)")
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    let workPage = await browser.waitForActiveRow("New Tab")
    try require(workPage, "Work doesn't show its new tab page: \(browser.activeRow ?? "none")")
    try await Task.sleep(for: .seconds(3))
    fav.close()
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let backOnWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(backOnWork, "The window doesn't show Work: \(browser.spaceName)")
    var favoritePage: DevToolsSession?
    let favShown = await Harness.wait(for: 30) {
      guard let target = try await browser.target(endingWith: "?fav") else { return false }
      favoritePage = try await browser.session(onTarget: target.id)
      return try await browser.visibility(of: try XCTUnwrap(favoritePage)) == "visible"
    }
    favoritePage?.close()
    XCTAssertTrue(favShown, "The window didn't come back on the open favorite")
    newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 0, "A new tab page opened beside the favorite")
  }

  /// With restoring off and two profiles, the start-up profile's Spaces
  /// empty and the last Space the other profile's: the window shows that
  /// Space's restored tab, with the command bar closed, though that profile
  /// restores after the window shows (D10), and the first profile's Space
  /// then shows one new tab page, not two (refine-tab-close-and-launch D9).
  func testRelaunchOntoAnotherProfilesSpace() async throws {
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?home")
    try await addWorkSpace(browser)
    let work = try await browser.open(counter("work"))
    _ = await browser.waitForActiveRow("Counter work")
    browser.tabRow("New Tab")?.click()
    if browser.tabTitles.count > 1 {
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let workRows = await browser.waitForTabs { $0 == ["Counter work"] }
    try require(workRows, "Work doesn't list Counter work alone: \(browser.tabTitles)")
    // Home keeps only the launch's new tab page, which isn't restored.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.tabRow("Counter home")?.click()
    _ = await browser.waitForActiveRow("Counter home")
    browser.ui.typeKey("w", modifierFlags: .command)
    let emptied = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(emptied, "Home doesn't list a new tab page alone: \(browser.tabTitles)")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    try await Task.sleep(for: .seconds(3))
    [home, work].forEach { $0.close() }
    try await browser.quit()
    try await browser.start()

    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    // Each profile restores in turn; give the later one time to join.
    try await Task.sleep(for: .seconds(5))
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window doesn't show Work: \(browser.spaceName)")
    let shown = await browser.waitForActiveRow("Counter work", seconds: 30)
    XCTAssertTrue(shown, "The relaunch doesn't show Work's restored tab: \(browser.activeRow ?? "none")")
    let barClosed = browser.element("clair.commandBarField").waitForNonExistence(timeout: 10)
    XCTAssertTrue(barClosed, "The launch's command bar stays open over Work's restored tab")
    XCTAssertFalse(browser.tabTitles.contains("New Tab"), "Work lists a new tab page: \(browser.tabTitles)")
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Ctrl+1 didn't show Home: \(browser.spaceName)")
    let one = await browser.waitForTabs(30) { $0 == ["New Tab"] }
    XCTAssertTrue(one, "Home doesn't list one new tab page: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(2))
    let newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 1, "\(newTabPages) new tab pages are open")
  }

  /// A launch with nothing to restore, and a relaunch after quitting on only
  /// its new tab page, each list one new tab page, not Chromium's as well as
  /// Clair's, with the command bar open. Then a launch that opens a page, as a
  /// link from another app does, shows that page in place of a new tab page,
  /// whether windows are restored or not (browser-window spec, "Windows
  /// restored at launch").
  func testLaunchesShowOneNewTabPageOrTheirPage() async throws {
    try Harness.setRestoreWindows(false)
    let browser = try await startBrowser()
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair shows no native window")
    func assertOneNewTabPage(_ when: String) async {
      let one = await browser.waitForTabs(30) { $0 == ["New Tab"] }
      XCTAssertTrue(one, "The sidebar lists \(browser.tabTitles) \(when)")
      let pages = try? await browser.pageTargets().filter { $0.url.hasPrefix("chrome://newtab") }.count
      XCTAssertEqual(pages, 1, "\(pages ?? 0) new tab pages are open \(when)")
      // Opened once, not opened and closed again by a second request.
      try? await Task.sleep(for: .seconds(2))
      XCTAssertTrue(
        browser.element("clair.commandBarField").waitForExistence(timeout: 10),
        "The window didn't open the command bar \(when)")
    }
    await assertOneNewTabPage("at launch")
    try await browser.quit()
    try await browser.start()
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    await assertOneNewTabPage("after the relaunch")

    try await browser.quit()
    try await browser.start(arguments: [url("index.html?launched")])
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back with a page")
    try await assertShowsLaunchedPage(browser, "with restoring off")

    try Harness.setRestoreWindows(true)
    try await browser.quit()
    try await browser.start(arguments: [url("index.html?launched-again")])
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    try await assertShowsLaunchedPage(browser, "with restoring on", suffix: "?launched-again")
  }

  /// keep-today-tabs-on-last-window-close: closing the last window keeps its
  /// Today tabs, and its open pinned tab and favorite come back not open
  /// after a quit with no window open; a later quit with the window open
  /// brings an opened pin back open (browser-window, "Tabs restored after a
  /// quit with no window open"). Local State lists the profile until its tabs
  /// are back.
  func testQuittingWithNoWindowUnloadsPins() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, first) = try await startWithPage("counter.html?pin")
    first.close()
    _ = await browser.waitForActiveRow("Counter pin")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["Counter pin"] }
    try require(pinned, "Cmd+D didn't pin the tab: \(browser.pinTitles)")
    let fav = try await browser.open(counter("fav"))
    fav.close()
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    let favorite = await browser.waitForFavorites { $0 == ["Counter fav"] }
    try require(favorite, "Pin to Favorites didn't add a tile: \(browser.favoriteTitles)")
    for name in ["a", "b"] {
      try await browser.open(counter(name)).close()
    }
    if browser.tabRow("New Tab") != nil {
      browser.tabRow("New Tab")?.click()
      _ = await browser.waitForActiveRow("New Tab")
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let today = await browser.waitForTabs { $0 == ["Counter b", "Counter a"] }
    try require(today, "Home doesn't list the two Today tabs alone: \(browser.tabTitles)")
    browser.tabRow("Counter b")?.click()
    _ = await browser.waitForActiveRow("Counter b")
    // The window closes showing the open pinned tab.
    browser.pinRow("Counter pin").click()
    try await Task.sleep(for: .seconds(1))
    let pinWasOpen = try await browser.target(endingWith: "?pin") != nil
    let favWasOpen = try await browser.target(endingWith: "?fav") != nil
    try require(pinWasOpen && favWasOpen, "The pinned tab and the favorite aren't both open")

    // Let session restore write the tabs.
    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    try await browser.quit()
    XCTAssertEqual(try browser.reopenProfiles().count, 1, "Local State doesn't list the profile whose tabs were kept")
    try await browser.start()
    try await browser.waitForReopenedWindow(on: "Home", showing: "Counter b", "after the relaunch")
    let rows = await browser.waitForTabs(30) { $0 == ["Counter b", "Counter a"] }
    XCTAssertTrue(rows, "The Today tabs didn't come back in order: \(browser.tabTitles)")
    XCTAssertEqual(browser.pinTitles, ["Counter pin"], "The pinned tab isn't listed")
    XCTAssertEqual(browser.favoriteTitles, ["Counter fav"], "The favorite has no tile")
    let pinOpen = try await browser.target(endingWith: "?pin") != nil
    let favOpen = try await browser.target(endingWith: "?fav") != nil
    XCTAssertFalse(pinOpen, "The pinned tab came back open")
    XCTAssertFalse(favOpen, "The favorite came back open")
    let newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 0, "A new tab page opened after the relaunch")

    // A later quit with the window open restores an opened pin as usual.
    browser.pinRow("Counter pin").click()
    let opened = await browser.waitForTarget("?pin")
    try require(opened, "Selecting the pinned tab didn't open it")
    try await Task.sleep(for: .seconds(3))
    try await browser.quit()
    XCTAssertEqual(try browser.reopenProfiles(), [], "Local State still lists a profile after its tabs came back")
    try await browser.start()
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    let pinBack = await browser.waitForTarget("?pin", seconds: 60)
    XCTAssertTrue(pinBack, "The pinned tab opened before a quit with the window open didn't come back open")
  }

  /// keep-today-tabs-on-last-window-close D5: with no window open, the Dock
  /// icon and Cmd+N each open one window as a launch does: on the Space and
  /// tab it showed, its Today tabs in order, with no new tab page and the
  /// command bar closed; closed on an open pinned tab, on the Space's last
  /// active Today tab, the pin listed and not open; and closed with no Today
  /// tab in the Space, on one new tab page with the command bar open.
  func testReopeningTheLastWindow() async throws {
    executionTimeAllowance = 300
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?home")
    home.close()
    try await createSpace("Work", in: browser)
    for name in ["maps", "docs", "spec"] {
      try await browser.open(counter(name)).close()
    }
    browser.tabRow("New Tab")?.click()
    _ = await browser.waitForActiveRow("New Tab")
    browser.ui.typeKey("w", modifierFlags: .command)
    // Spec becomes Work's pinned tab.
    browser.tabRow("Counter spec")?.click()
    _ = await browser.waitForActiveRow("Counter spec")
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["Counter spec"] }
    try require(pinned, "Cmd+D didn't pin Counter spec: \(browser.pinTitles)")
    let listed = await browser.waitForTabs { $0 == ["Counter docs", "Counter maps"] }
    try require(listed, "Work doesn't list its two Today tabs alone: \(browser.tabTitles)")
    let workRows = browser.tabTitles
    browser.tabRow("Counter docs")?.click()
    _ = await browser.waitForActiveRow("Counter docs")
    try await Task.sleep(for: .seconds(3))

    for (way, reopen) in [
      ("from the Dock", { try browser.clickDockIcon() }),
      ("with Cmd+N", { browser.ui.typeKey("n", modifierFlags: .command) }),
    ] as [(String, () throws -> Void)] {
      try await browser.closeLastWindow()
      try reopen()
      try await browser.waitForReopenedWindow(on: "Work", showing: "Counter docs", way)
      let rows = await browser.waitForTabs(30) { $0 == workRows }
      XCTAssertTrue(rows, "Work's Today tabs didn't come back in order \(way): \(browser.tabTitles)")
      try await Task.sleep(for: .seconds(2))
      let newTabPages = try await browser.newTabPageCount()
      XCTAssertEqual(newTabPages, 0, "A new tab page opened \(way)")
      XCTAssertFalse(browser.element("clair.commandBarField").exists, "The command bar opened \(way)")
      XCTAssertEqual(browser.visibleNativeWindowCount, 1, "A second window opened \(way)")
      let homeKept = try await browser.target(endingWith: "?home") != nil
      XCTAssertTrue(homeKept, "Home's Today tab didn't come back \(way)")
    }

    // Closed on the open pinned tab: the Space's last active Today tab shows.
    browser.pinRow("Counter spec").click()
    let specOpen = await browser.waitForTarget("?spec")
    try require(specOpen, "Selecting the pinned tab didn't open it")
    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    try await browser.waitForReopenedWindow(on: "Work", showing: "Counter docs", "after closing on the pinned tab")
    XCTAssertEqual(browser.pinTitles, ["Counter spec"], "The pinned tab isn't listed")
    try await Task.sleep(for: .seconds(2))
    let specReopened = try await browser.target(endingWith: "?spec") != nil
    XCTAssertFalse(specReopened, "The pinned tab came back open")

    // Closed with no Today tab in Work: one new tab page, with the command
    // bar, as a launch shows an empty Space.
    for row in ["Counter docs", "Counter maps"] {
      browser.tabRow(row)?.click()
      _ = await browser.waitForActiveRow(row)
      browser.ui.typeKey("w", modifierFlags: .command)
      _ = await browser.waitForTabs { !$0.contains(row) }
    }
    browser.pinRow("Counter spec").click()
    _ = await browser.waitForTarget("?spec")
    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    let one = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    try require(one, "No window opened for an emptied Space")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window shows \(browser.spaceName), not Work")
    let newTab = await browser.waitForTabs(30) { $0 == ["New Tab"] }
    XCTAssertTrue(newTab, "Work doesn't show one new tab page: \(browser.tabTitles)")
    XCTAssertTrue(
      browser.element("clair.commandBarField").waitForExistence(timeout: 15),
      "The command bar didn't open on the emptied Space's new tab page")
    let homeKept = await browser.waitForTarget("?home", seconds: 30)
    XCTAssertTrue(homeKept, "Home's Today tab didn't come back with the emptied Space")
  }

  /// keep-today-tabs-on-last-window-close D7: with no window open, the first
  /// Cmd+Shift+T reopens the window, without the tab closed before it, and the
  /// second brings that tab back, the window's tabs listed once; with no tab
  /// closed before, Cmd+Shift+T alone reopens the window.
  func testRestoreLastClosedTabAfterTheLastWindowCloses() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, docs) = try await startWithPage("counter.html?docs")
    docs.close()
    try await browser.open(counter("old")).close()
    _ = await browser.waitForActiveRow("Counter old")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closedOld = await browser.waitForTarget("?old", open: false)
    try require(closedOld, "Cmd+W didn't close Counter old")
    if browser.tabRow("New Tab") != nil {
      browser.tabRow("New Tab")?.click()
      _ = await browser.waitForActiveRow("New Tab")
      browser.ui.typeKey("w", modifierFlags: .command)
    }
    let alone = await browser.waitForTabs { $0 == ["Counter docs"] }
    try require(alone, "Home doesn't list Counter docs alone: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(3))

    try await browser.closeLastWindow()
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    try await browser.waitForReopenedWindow(on: "Home", showing: "Counter docs", "for the first Cmd+Shift+T")
    try await Task.sleep(for: .seconds(2))
    XCTAssertEqual(browser.tabTitles, ["Counter docs"], "The first Cmd+Shift+T didn't reopen the window alone")
    let oldEarly = try await browser.target(endingWith: "?old") != nil
    XCTAssertFalse(oldEarly, "The first Cmd+Shift+T brought back the tab closed before the window")

    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let oldBack = await browser.waitForTarget("?old", seconds: 30)
    XCTAssertTrue(oldBack, "The second Cmd+Shift+T didn't bring back Counter old")
    let both = await browser.waitForTabs { $0.sorted() == ["Counter docs", "Counter old"] }
    XCTAssertTrue(both, "Home doesn't list each tab once: \(browser.tabTitles)")
    XCTAssertEqual(browser.tabTitles.filter { $0 == "Counter docs" }.count, 1, "Counter docs is listed twice")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Cmd+Shift+T opened a second window")

    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    let one = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    XCTAssertTrue(one, "Cmd+Shift+T alone didn't reopen the window")
    let reopened = await browser.waitForTabs(30) { $0.sorted() == ["Counter docs", "Counter old"] }
    XCTAssertTrue(reopened, "The reopened window doesn't list its tabs once: \(browser.tabTitles)")
  }

  private func assertShowsLaunchedPage(
    _ browser: Browser, _ when: String, suffix: String = "?launched"
  ) async throws {
    var page: DevToolsSession?
    let opened = await Harness.wait(for: 30) {
      guard let target = try await browser.pageTargets().first(where: { $0.url.hasSuffix(suffix) }) else {
        return false
      }
      page = try await browser.session(onTarget: target.id)
      return true
    }
    try require(opened, "The launch didn't open its page \(when)")
    let tab = try XCTUnwrap(page)
    defer { tab.close() }
    let shown = await Harness.wait(for: 30) {
      let ready = try await tab.evaluate("document.readyState") as? String
      let visibility = try await browser.visibility(of: tab)
      return ready == "complete" && visibility == "visible"
    }
    XCTAssertTrue(shown, "The launched page isn't loaded and shown \(when)")
    let newTabPages = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://newtab") }.count
    XCTAssertEqual(newTabPages, 0, "A new tab page opened \(when)")
    XCTAssertFalse(browser.element("clair.commandBarField").exists, "The command bar opened \(when)")
  }
}
