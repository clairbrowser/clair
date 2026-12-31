// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension NativeWindow {
  /// Whether its header says "This Window", as a blank window's does, from one
  /// snapshot of the window: one found by index can turn into another as a
  /// query goes on.
  var isBlank: Bool {
    guard let window = try? element.snapshot() else { return false }
    func hasHeader(_ element: any XCUIElementSnapshot) -> Bool {
      element.identifier == "clair.blankWindowHeader" || element.children.contains(where: hasHeader)
    }
    return hasHeader(window)
  }
}

extension Browser {
  var blankWindows: [NativeWindow] { nativeWindows.filter(\.isBlank) }
  var regularWindows: [NativeWindow] { nativeWindows.filter { !$0.isBlank } }

  /// Waits for `regular` windows showing Spaces and `blank` blank ones.
  func waitForWindows(regular: Int, blank: Int, seconds: TimeInterval = 30) async -> Bool {
    await Harness.wait(for: seconds) {
      let blanks = self.nativeWindows.map(\.isBlank)
      return blanks.count == regular + blank && blanks.filter { $0 }.count == blank
    }
  }

  /// Opens a blank window with Ctrl+Cmd+N, and `pages`, each URL with its
  /// title, from its command bar, the last shown.
  @discardableResult
  func openBlankWindow(_ pages: [(url: String, title: String)]) async throws -> NativeWindow {
    let count = blankWindows.count
    ui.typeKey("n", modifierFlags: [.command, .control])
    let opened = await Harness.wait(for: 30) { self.blankWindows.count == count + 1 }
    try require(opened, "Ctrl+Cmd+N opened no blank window")
    // The new window is in front, so the first.
    let window = try XCTUnwrap(blankWindows.first)
    for (index, page) in pages.enumerated() {
      if index > 0 { ui.typeKey("t", modifierFlags: .command) }
      let field = window.element("clair.commandBarField")
      try require(field.takesKeyboard(within: 10), "The blank window has no command bar for \(page.title)")
      field.paste(page.url)
      field.typeText("\n")
      let shown = await window.waitForActiveRow(page.title)
      try require(shown, "The blank window didn't open \(page.title): \(window.activeRow ?? "none")")
    }
    return window
  }

  /// Makes the blank window key, or with `blank` false the regular one, with a
  /// click, and returns it. The two go side by side first, over DevTools: a new
  /// window covers most of the one it opened over.
  @discardableResult
  func bringForward(blank: Bool) async throws -> NativeWindow {
    let session = try await browserSession()
    defer { session.close() }
    var placed: [Int] = []
    for target in try await pageTargets() {
      let window = try await session.send("Browser.getWindowForTarget", ["targetId": target.id])
      guard let id = window["windowId"] as? Int, !placed.contains(id) else { continue }
      try await session.send(
        "Browser.setWindowBounds",
        ["windowId": id, "bounds": ["left": placed.count * 510, "top": 40, "width": 500, "height": 560]])
      placed.append(id)
    }
    var window: NativeWindow?
    let found = await Harness.wait(for: 10) {
      let windows = self.nativeWindows
      window = windows.first { $0.isBlank == blank }
      return window != nil && Set(windows.map(\.frame.minX)).count == windows.count
        && windows.allSatisfy { abs($0.frame.width - 500) <= 2 }
    }
    try require(found, "The windows didn't go side by side: \(nativeWindows.map { ($0.frame, $0.isBlank) })")
    let front = try XCTUnwrap(window)
    front.click()
    return front
  }

  /// Moves the blank window's tabs to `space` with "Move to…", and waits for it
  /// to close and for one regular window.
  func moveBlankWindow(to space: String) async throws {
    let window = try await bringForward(blank: true)
    window.element("clair.sidebar").hover()
    let move = window.element("clair.moveAllTabs")
    try require(move.appears(within: 10), "No Move to… shows under the pointer")
    move.click()
    // Not the Spaces menu's.
    try choose(await openMenuItem(space))
    let one = await waitForWindows(regular: 1, blank: 0)
    try require(one, "Moving its tabs didn't close the blank window")
  }

  /// Closes the last regular window with Shift+Cmd+W, leaving `blank` blank
  /// windows open.
  func closeRegularWindow(leaving blank: Int) async throws {
    try await bringForward(blank: false)
    ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await waitForWindows(regular: 0, blank: blank)
    try require(closed, "Shift+Cmd+W didn't close the regular window alone")
  }
}

/// Blank windows, whose tabs are in no Space. Runtime tests for the engine,
/// which lists the tabs, moves them, and keeps the last regular window's.
@MainActor
final class BlankWindowTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }
  func page(_ name: String) -> (url: String, title: String) { (counter(name), "Counter \(name)") }

  /// A blank window's tabs are in no Space; a link from another app opens in
  /// the regular window behind it; and "Move to…" moves them to the top of a
  /// Space without reloading them, closes the window, and shows the tab it
  /// showed, also with no regular window open (blank-window spec, "Tabs of its own", "Pages opened from outside"
  /// and "Moving every tab").
  func testTabsOfItsOwnAndMovingThemToASpace() async throws {
    executionTimeAllowance = 240
    let (browser, home) = try await startWithPage("counter.html?home")
    home.close()
    try await createSpace("Work", in: browser)
    try await browser.open(counter("docs")).close()
    _ = await browser.waitForActiveRow("Counter docs")

    let blank = try await browser.openBlankWindow([page("a"), page("b")])
    var regular = try XCTUnwrap(browser.regularWindows.first)
    XCTAssertEqual(blank.tabTitles, ["Counter b", "Counter a"], "The blank window doesn't list its two tabs alone")
    XCTAssertEqual(regular.tabTitles, ["Counter docs"], "Work lists a blank window's tab")

    try await browser.openFromAnotherApp(counter("link"))
    let linked = await regular.waitForActiveRow("Counter link")
    XCTAssertTrue(linked, "A link from another app didn't open in the regular window: \(regular.tabTitles)")
    XCTAssertEqual(blank.tabTitles, ["Counter b", "Counter a"], "The link joined the blank window")

    // Home, so that the move has to show Work.
    regular = try await browser.bringForward(blank: false)
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await Harness.wait(for: 15) { [regular] in regular.spaceName == "Home" }
    try require(onHome, "Ctrl+1 didn't show Home: \(regular.spaceName)")
    XCTAssertEqual(regular.tabTitles, ["Counter home"], "Home lists a blank window's tab")

    let a = try await browser.session(endingWith: "?a"), b = try await browser.session(endingWith: "?b")
    defer {
      a.close()
      b.close()
    }
    for tab in [a, b] { _ = try await tab.evaluate("window.counter = 7; 1") }
    try await browser.moveBlankWindow(to: "Work")
    let shown = await browser.waitForActiveRow("Counter b")
    XCTAssertTrue(shown, "The regular window doesn't show the moved tab: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.spaceName, "Work", "The regular window doesn't show the Space chosen")
    XCTAssertEqual(
      browser.tabTitles, ["Counter b", "Counter a", "Counter link", "Counter docs"],
      "The moved tabs aren't at Work's top, in their order")
    for (name, tab) in [("a", a), ("b", b)] {
      let count = try await tab.evaluate("window.counter") as? Double
      XCTAssertEqual(count, 7, "Moving Counter \(name) reloaded it")
    }

    // With no regular window open, a new one shows the moved tab, above what
    // the last one kept. A split it showed, as Chromium moves one active, once
    // took the window from the tab.
    try browser.splitWithTab("Counter a", inMenuOf: try XCTUnwrap(browser.tabRow("Counter b")))
    let split = await Harness.wait(for: 15) { browser.splitRows.count == 1 }
    try require(split, "Split with Tab made no split")
    try await browser.openBlankWindow([page("c")])
    try await browser.closeRegularWindow(leaving: 1)
    try await browser.moveBlankWindow(to: "Work")
    let kept = await browser.waitForTabs(30) { $0 == ["Counter c", "Counter link", "Counter docs"] }
    XCTAssertTrue(kept, "The moved tab isn't above the tabs the last window kept: \(browser.tabTitles)")
    XCTAssertEqual(browser.splitRows.count, 1, "The split the last window kept didn't come back")
    let stays = await browser.waitForActiveRow("Counter c")
    XCTAssertTrue(stays, "The window doesn't show the moved tab: \(browser.activeRow ?? "none")")
  }

  /// A blank window doesn't keep the last regular one open: Cmd+N in it brings
  /// that window's tabs back, Restore Last Closed Tab brings back whichever
  /// closed last, and a quit with only a blank window open brings back the
  /// regular window's tabs alone (blank-window spec, "Restoring with no regular
  /// window open" and "The last regular window's tabs with a blank window
  /// open").
  func testTheLastRegularWindowWithABlankWindowOpen() async throws {
    executionTimeAllowance = 240
    try Harness.setRestoreWindows(false)
    let (browser, docs) = try await startWithPage("counter.html?docs")
    docs.close()
    _ = await browser.waitForActiveRow("Counter docs")
    let blankRows = ["Counter b", "Counter a"]
    try await browser.openBlankWindow([page("a"), page("b")])

    func expect(regular: Int, blank: Int, _ step: String) async throws {
      let open = await browser.waitForWindows(regular: regular, blank: blank)
      try require(open, "\(step): \(browser.regularWindows.count) regular and \(browser.blankWindows.count) blank")
      for window in browser.regularWindows {
        let listed = await window.waitForTabs { $0 == ["Counter docs"] }
        XCTAssertTrue(listed, "\(step): the regular window lists \(window.tabTitles)")
      }
    }
    func expectBlank(_ titles: [String], _ step: String) async throws {
      let window = try XCTUnwrap(browser.blankWindows.first, step)
      let listed = await window.waitForTabs { $0 == titles }
      XCTAssertTrue(listed, "\(step): the blank window lists \(window.tabTitles)")
    }

    // Closed with a blank window open, Cmd+N there brings its tabs back.
    try await browser.closeRegularWindow(leaving: 1)
    browser.ui.typeKey("n", modifierFlags: .command)
    try await expect(regular: 1, blank: 1, "Cmd+N in the blank window")
    try await expectBlank(blankRows, "Cmd+N in the blank window")

    // The regular window closed last: it comes back first, then the tab.
    try await browser.bringForward(blank: true)
    browser.ui.typeKey("w", modifierFlags: .command)
    try await expectBlank(["Counter a"], "Cmd+W")
    try await browser.closeRegularWindow(leaving: 1)
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    try await expect(regular: 1, blank: 1, "Restoring after the regular window closed last")
    try await expectBlank(["Counter a"], "Restoring after the regular window closed last")
    try await browser.bringForward(blank: true)
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    try await expectBlank(blankRows, "Restoring again")
    try await expect(regular: 1, blank: 1, "Restoring again")

    // The blank window closed last: it comes back first, then the other.
    try await browser.closeRegularWindow(leaving: 1)
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let none = await Harness.wait(for: 15) { browser.visibleNativeWindowCount == 0 }
    try require(none, "Shift+Cmd+W didn't close the blank window")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    try await expect(regular: 0, blank: 1, "Restoring after the blank window closed last")
    try await expectBlank(blankRows, "Restoring after the blank window closed last")
    browser.ui.typeKey("t", modifierFlags: [.command, .shift])
    try await expect(regular: 1, blank: 1, "Restoring the regular window after it")

    // Quit with only the blank window open.
    try await browser.closeRegularWindow(leaving: 1)
    try await browser.quit()
    try await browser.start()
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    try await expect(regular: 1, blank: 0, "After the relaunch")
    for name in ["?a", "?b"] {
      let back = try await browser.target(endingWith: name)
      XCTAssertNil(back, "The blank window's Counter \(name) came back in the relaunch")
    }
  }
}
