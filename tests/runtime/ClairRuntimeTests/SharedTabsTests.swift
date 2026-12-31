// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// One of Clair's native windows, found by its frame, which these tests never
/// change: the order XCUITest lists windows in follows which is in front.
@MainActor
struct NativeWindow {
  let browser: Browser
  let frame: CGRect

  var element: XCUIElement {
    let windows = browser.ui.nativeWindowQuery.allElementsBoundByIndex
    return windows.first { $0.frame == frame }
      ?? browser.ui.windows.matching(identifier: "clair.noSuchWindow").firstMatch
  }

  func element(_ identifier: String) -> XCUIElement { browser.element(identifier, in: element) }

  var tabRows: [XCUIElement] {
    element.descendants(matching: .any).matching(identifier: "clair.tabRow").allElementsBoundByIndex
  }

  func tabRow(_ title: String) -> XCUIElement? { tabRows.first { $0.label == title } }

  /// The window as one snapshot of the app has it, or nil when none has its
  /// frame. What's only read comes from it: finding `element` asks every
  /// window for its frame first, each a query of its own.
  var snapshot: (any XCUIElementSnapshot)? {
    browser.nativeWindowSnapshots.first { $0.frame == frame }
  }

  /// The rows' titles.
  var tabTitles: [String] { snapshot?.all("clair.tabRow").map(\.label) ?? [] }
  var activeRow: String? { snapshot?.all("clair.tabRow").first(where: \.isSelected)?.label }
  var spaceName: String { snapshot?.all("clair.spaceName").first?.value as? String ?? "" }
  /// The faded still of a tab another window took.
  var still: XCUIElement { element("clair.still") }

  /// Whether the window shows a still: one of the app's stills lies in the
  /// window's frame. Found app-wide, since a window found by index can turn
  /// into another once the other comes to the front.
  var showsStill: Bool {
    browser.ui.descendants(matching: .any).matching(identifier: "clair.still").allElementsBoundByIndex.contains {
      frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
    }
  }
  var urlField: XCUIElement { element("clair.urlField") }
  var peekBadge: XCUIElement { element("clair.peekBadge") }

  func waitForTabs(_ seconds: TimeInterval = 15, _ condition: @escaping ([String]) -> Bool) async -> Bool {
    await Harness.wait(for: seconds) { condition(self.tabTitles) }
  }

  func waitForActiveRow(_ title: String, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.activeRow == title }
  }

  func waitForStill(_ shown: Bool = true, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.showsStill == shown }
  }

  /// Makes the window key with a click on its sidebar's empty space below
  /// the rows, which selects nothing. A window showing a still takes its tab
  /// back.
  func click() {
    element("clair.sidebar").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).click()
  }
}

extension XCUIElementSnapshot {
  /// The elements below this one with `identifier`, in the tree's order.
  func all(_ identifier: String) -> [any XCUIElementSnapshot] {
    children.flatMap { ($0.identifier == identifier ? [$0] : []) + $0.all(identifier) }
  }
}

extension Browser {
  /// Every native window, as `nativeWindowQuery` tells them, from one
  /// snapshot of the app.
  var nativeWindowSnapshots: [any XCUIElementSnapshot] {
    guard let app = try? ui.snapshot() else { return [] }
    return app.children.filter {
      $0.elementType == .window && (!$0.all("clair.card").isEmpty || !$0.all("clair.pane.0").isEmpty)
    }
  }

  /// Every native window, in no particular order.
  var nativeWindows: [NativeWindow] {
    nativeWindowSnapshots.map { NativeWindow(browser: self, frame: $0.frame) }
  }

  /// Waits for `count` native windows and returns them.
  func waitForNativeWindows(_ count: Int, seconds: TimeInterval = 30) async throws -> [NativeWindow] {
    let opened = await Harness.wait(for: seconds) { self.nativeWindows.count == count }
    try require(opened, "Clair doesn't show \(count) windows: \(nativeWindows.count)")
    return nativeWindows
  }
}

/// Tabs shared across windows, with the counter page, whose state shows that
/// a tab kept its page.
@MainActor
final class SharedTabsTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Starts Clair with Counter a in window A, then opens Counter b in a new
  /// window B, which is key, and puts A on the left and B on the right.
  /// `spaces` are startWithPage's.
  func startWithTwoWindows(
    spaces: [String] = []
  ) async throws -> (Browser, NativeWindow, NativeWindow, DevToolsSession, DevToolsSession) {
    let (browser, a) = try await startWithPage("counter.html?a", spaces: spaces)
    try require(browser.nativeWindows.count == 1, "Clair didn't start with one window")
    let b = try await browser.open(counter("b"), newWindow: true)
    _ = try await browser.waitForNativeWindows(2)
    try await tile([a, b], in: browser)
    try await Task.sleep(for: .seconds(1))
    let windows = try await browser.waitForNativeWindows(2).sorted { $0.frame.minX < $1.frame.minX }
    let windowA = windows[0], windowB = windows[1]
    let shown = await windowB.waitForActiveRow("Counter b")
    try require(shown, "Window B doesn't show Counter b: \(windowB.activeRow ?? "none")")
    return (browser, windowA, windowB, a, b)
  }

  func count(_ tab: DevToolsSession) async throws -> Double? {
    try await tab.evaluate("window.counter") as? Double
  }

  /// A tab no window shows opens live with no still; a window that takes a
  /// tab another shows keeps its page and leaves a still there; a click takes
  /// it back, and only takes it back in a window that isn't key; moving on
  /// gives it back; and closing the still's tab ends the still.
  func testTakingTabsAndStills() async throws {
    let (browser, windowA, windowB, a, b) = try await startWithTwoWindows()
    defer {
      a.close()
      b.close()
    }
    // A opens x, then shows a again: x shows nowhere, and B shows it live.
    windowA.click()
    let x = try await browser.open(counter("x"))
    defer { x.close() }
    _ = await windowA.waitForActiveRow("Counter x")
    windowA.tabRow("Counter a")?.click()
    _ = await windowA.waitForActiveRow("Counter a")
    windowB.click()
    windowB.tabRow("Counter x")?.click()
    let shownX = await windowB.waitForActiveRow("Counter x")
    XCTAssertTrue(shownX, "B didn't show Counter x")
    try await Task.sleep(for: .seconds(1))
    XCTAssertFalse(windowA.showsStill, "A shows a still of a tab it didn't show")
    XCTAssertEqual(windowA.activeRow, "Counter a", "A changed")

    windowA.click()
    _ = await windowA.waitForActiveRow("Counter a")
    _ = try await a.evaluate("window.counter = 7; 1")

    // B selects A's tab: B shows the live page, A a still of it.
    windowB.click()
    windowB.tabRow("Counter a")?.click()
    let taken = await windowB.waitForActiveRow("Counter a")
    try require(taken, "B didn't show Counter a: \(windowB.activeRow ?? "none")")
    let count = try await count(a)
    XCTAssertEqual(count, 7, "Taking the tab reloaded its page")
    var still = await windowA.waitForStill()
    try require(still, "A shows no still of the tab B took")
    XCTAssertEqual(windowA.activeRow, "Counter a", "A doesn't keep the tab's row highlighted")
    XCTAssertEqual(windowA.urlField.label, "Search or Enter URL…", "A's URL field isn't empty")
    XCTAssertFalse(windowA.element("clair.back").isEnabled, "A's back button is on")
    // A narrow window's toolbar leaves reload out.
    let reload = windowA.element("clair.reload")
    XCTAssertFalse(reload.exists && reload.isEnabled, "A's reload button is on")
    XCTAssertFalse(windowA.element("clair.forward").isEnabled, "A's forward button is on")

    // A click in A takes it back; B keeps the still now.
    windowA.click()
    var back = await windowA.waitForStill(false)
    XCTAssertTrue(back, "Clicking in A didn't take the tab back")
    var stillInB = await windowB.waitForStill()
    XCTAssertTrue(stillInB, "B shows no still once A took the tab back")
    let countBack = try await self.count(a)
    XCTAssertEqual(countBack, 7, "Taking the tab back reloaded its page")

    // A moves on to another row: B shows the tab live again, unclicked.
    windowA.tabRow("Counter b")?.click()
    _ = await windowA.waitForActiveRow("Counter b")
    var given = await windowB.waitForStill(false)
    XCTAssertTrue(given, "Moving on in A didn't give the tab back to B")
    XCTAssertEqual(windowB.activeRow, "Counter a", "B doesn't show the tab it got back")

    // A takes a again. A first click on another row in B, which isn't key,
    // only takes a back, as in Arc; the second selects the row, and A gets a
    // back.
    windowA.tabRow("Counter a")?.click()
    _ = await windowA.waitForActiveRow("Counter a")
    still = await windowB.waitForStill()
    try require(still, "B shows no still")
    windowB.tabRow("Counter b")?.click()
    back = await windowB.waitForStill(false)
    XCTAssertTrue(back, "A click in B didn't take the tab back")
    let stillInA = await windowA.waitForStill()
    XCTAssertTrue(stillInA, "A shows no still once B took the tab back")
    windowB.tabRow("Counter b")?.click()
    _ = await windowB.waitForActiveRow("Counter b")
    given = await windowA.waitForStill(false)
    XCTAssertTrue(given, "Moving on in B didn't give the tab back to A")
    XCTAssertEqual(windowA.activeRow, "Counter a", "A doesn't show the tab it got back")

    // Switching Space in a window showing a still needs the window key,
    // which takes the tab back first; the unit tests cover it
    // (StillTests.switchingSpaceEndsTheStill).

    // B takes a and closes it: A shows no tab, with the command bar.
    windowB.tabRow("Counter a")?.click()
    _ = await windowB.waitForActiveRow("Counter a")
    still = await windowA.waitForStill()
    try require(still, "A shows no still of a")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await windowA.waitForStill(false)
    XCTAssertTrue(closed, "Closing the still's tab left the still")
    XCTAssertTrue(
      windowA.element("clair.commandBarField").appears(within: 10),
      "A didn't open the command bar once its still's tab closed")
    XCTAssertEqual(windowA.tabTitles, ["Counter x", "Counter b"], "The closed tab is listed, or a new one")
    XCTAssertTrue(browser.showsNoTab(in: windowA.element), "A shows a tab once its still's closed")
    stillInB = windowB.showsStill
    XCTAssertFalse(stillInB, "B shows a still after closing the tab")
  }

  /// What a Space switch shows (spaces spec, "Showing a Space that has no tab
  /// here"): the tab this window last showed there, taken from the window that
  /// shows it now; in A, which Clair opened at launch, or else the Space's most
  /// recently active tab, shown elsewhere or not; and in B, which it didn't, or
  /// else no tab, with the command bar closed in a Space that lists tabs, from
  /// which a click on a row shows it and changes no list.
  ///
  /// A runtime test for the engine: it knows which window Clair opened at
  /// launch, chooses the tab and takes it.
  func testSwitchingToASpaceWhoseTabsAreElsewhere() async throws {
    let (browser, windowA, windowB, a, b) = try await startWithTwoWindows(spaces: ["Work", "Travel", "Play"])
    defer {
      a.close()
      b.close()
    }
    // B shows Work, opens w1, then w2, then shows Home: neither shows.
    windowB.click()
    try await browser.showSeededSpace("Work", 2)
    let w1 = try await browser.open(counter("w1"))
    let w2 = try await browser.open(counter("w2"))
    defer {
      w1.close()
      w2.close()
    }
    _ = await windowB.waitForActiveRow("Counter w2")
    browser.ui.typeKey("1", modifierFlags: .control)
    let backHome = await windowB.waitForActiveRow("Counter b")
    XCTAssertTrue(backHome, "B didn't go back to the tab it showed in Home: \(windowB.activeRow ?? "none")")

    // A, opened at launch, never showed Work: the more recently active of its
    // tabs, from B, which shows neither.
    windowA.click()
    browser.ui.typeKey("2", modifierFlags: .control)
    var shown = await windowA.waitForActiveRow("Counter w2")
    XCTAssertTrue(shown, "A didn't show Work's more recent tab: \(windowA.activeRow ?? "none")")
    XCTAssertFalse(windowB.showsStill, "B shows a still of a tab it didn't show")

    // B comes back to Work: the tab it showed there, which A shows now.
    windowB.click()
    browser.ui.typeKey("2", modifierFlags: .control)
    shown = await windowB.waitForActiveRow("Counter w2")
    XCTAssertTrue(shown, "B didn't go back to the tab it showed in Work: \(windowB.activeRow ?? "none")")
    var still = await windowA.waitForStill()
    XCTAssertTrue(still, "A shows no still of the tab B took back")

    // B opens one tab in Travel, which it shows: A falls back to it all the
    // same, its most recent, and B keeps a still.
    try await browser.showSeededSpace("Travel", 3)
    let t = try await browser.open(counter("t"))
    defer { t.close() }
    _ = await windowB.waitForActiveRow("Counter t")
    windowA.click()
    browser.ui.typeKey("3", modifierFlags: .control)
    shown = await windowA.waitForActiveRow("Counter t")
    XCTAssertTrue(shown, "A didn't show Travel's only tab, shown in B: \(windowA.activeRow ?? "none")")
    still = await windowB.waitForStill()
    XCTAssertTrue(still, "B shows no still of the tab A took")

    // A opens one tab in Play. B, which Clair didn't open at launch and which
    // never showed Play, shows no tab there, with the command bar closed.
    try await browser.showSeededSpace("Play", 4)
    let p = try await browser.open(counter("p"))
    defer { p.close() }
    _ = await windowA.waitForActiveRow("Counter p")
    windowB.click()
    browser.ui.typeKey("4", modifierFlags: .control)
    let empty = await Harness.wait(for: 15) {
      windowB.spaceName == "Play" && browser.showsNoTab(in: windowB.element)
    }
    XCTAssertTrue(empty, "B shows \(windowB.activeRow ?? "no row") in \(windowB.spaceName), not no tab in Play")
    XCTAssertEqual(windowB.tabTitles, ["Counter p"], "Play lists another tab")
    XCTAssertFalse(windowA.showsStill, "B took the tab A showed")
    XCTAssertFalse(windowB.element("clair.commandBarField").exists, "B's command bar opened in Play")

    // A click on the row, from no tab.
    windowB.tabRow("Counter p")?.click()
    shown = await windowB.waitForActiveRow("Counter p")
    XCTAssertTrue(shown, "Selecting a row with no tab shown didn't show it: \(windowB.activeRow ?? "none")")
    XCTAssertEqual(windowB.tabTitles, ["Counter p"], "Selecting a row with no tab shown changed the list")
  }

  /// The tab commands reach rows whose tab another window shows: Cmd+2 in A
  /// takes B's tab, and Next Tab goes on to A's own. Then Arc's close
  /// sequences (docs/reference/arc-spaces-and-profiles.md) with the row above
  /// held by another window, shown there and not; a tab B takes from A comes
  /// with its Peek, both pages as they were; and a Space's last tab closes.
  ///
  /// A runtime test for the engine: it moves a tab's page, and its Peek's,
  /// between windows without reloading them, and chooses the tab a close
  /// shows.
  func testTabCommandsClosesAndAPeekAcrossWindows() async throws {
    let (browser, windowA, windowB, a, b) = try await startWithTwoWindows(spaces: ["Work"])
    defer {
      a.close()
      b.close()
    }
    windowA.click()
    let x = try await browser.open(counter("x"))
    defer { x.close() }
    // Rows: x (A), b (B), a (A).
    var listed = await windowA.waitForTabs { $0 == ["Counter x", "Counter b", "Counter a"] }
    try require(listed, "The rows aren't x, b, a: \(windowA.tabTitles)")

    // Cmd+2 in A reaches B's tab; Next Tab then A's own.
    browser.ui.typeKey("2", modifierFlags: .command)
    var shown = await windowA.waitForActiveRow("Counter b")
    XCTAssertTrue(shown, "Cmd+2 didn't show B's tab in A")
    var still = await windowB.waitForStill()
    XCTAssertTrue(still, "B shows no still of the tab Cmd+2 took")
    browser.ui.typeKey(.downArrow, modifierFlags: [.command, .option])
    shown = await windowA.waitForActiveRow("Counter a")
    XCTAssertTrue(shown, "Next Tab didn't go to the next row")
    // A moved on, so B has its tab back for what follows
    // (testTakingTabsAndStills checks that it does).
    var given = await windowB.waitForStill(false)
    try require(given, "B didn't get its tab back")

    // Rows: w (A), x (A), b (B), a (A), with A showing w.
    let w = try await browser.open(counter("w"))
    defer { w.close() }
    listed = await windowB.waitForTabs { $0 == ["Counter w", "Counter x", "Counter b", "Counter a"] }
    try require(listed, "The rows aren't w, x, b, a: \(windowB.tabTitles)")
    shown = await windowA.waitForActiveRow("Counter w")
    try require(shown, "A doesn't show Counter w: \(windowA.activeRow ?? "none")")

    // The row above, x, is A's and not shown there: B shows it, A doesn't
    // change.
    windowB.click()
    browser.ui.typeKey("w", modifierFlags: .command)
    shown = await windowB.waitForActiveRow("Counter x")
    XCTAssertTrue(shown, "B didn't show the row above, held by A: \(windowB.activeRow ?? "none")")
    XCTAssertFalse(windowA.showsStill, "A shows a still of a tab it didn't show")

    // The row above, w, shows in A: B shows it, A keeps a still.
    browser.ui.typeKey("w", modifierFlags: .command)
    shown = await windowB.waitForActiveRow("Counter w")
    XCTAssertTrue(shown, "B didn't show the row above, shown in A: \(windowB.activeRow ?? "none")")
    still = await windowA.waitForStill()
    XCTAssertTrue(still, "A shows no still of the row B took")

    // A Peek moves with its tab. The click takes w back to A, which then
    // moves on from it.
    windowA.click()
    let links = try await browser.open(url("peek.html"))
    defer { links.close() }
    shown = await windowA.waitForActiveRow(PeekTests.links)
    try require(shown, "A doesn't show the page with links: \(windowA.activeRow ?? "none")")
    try await links.shiftClick("plain")
    let opened = await browser.waitForTarget("?plain")
    try require(opened, "Shift+clicking the link opened nothing")
    try require(windowA.element("clair.peek").appears(within: 15), "A shows no Peek")
    let peek = try await browser.session(endingWith: "?plain")
    defer { peek.close() }
    _ = try await links.evaluate("window.mark = 3; 1")
    _ = try await peek.evaluate("window.mark = 4; 1")

    // B takes the tab: it shows with its Peek, both pages as they were.
    windowB.click()
    windowB.tabRow(PeekTests.links)?.click()
    try require(windowB.element("clair.peek").appears(within: 15), "B shows the tab without its Peek")
    let marks = [try await links.evaluate("window.mark") as? Double, try await peek.evaluate("window.mark") as? Double]
    XCTAssertEqual(marks, [3, 4], "Taking the tab reloaded a page")
    still = await windowA.waitForStill()
    XCTAssertTrue(still, "A shows no still of the tab with the Peek")
    XCTAssertFalse(windowA.peekBadge.exists, "A's row shows the Peek's badge under the still")
    XCTAssertFalse(windowA.element("clair.peek").exists, "A's still shows the Peek")

    // A Space's last page: B stays on the Space, with no tab, and no tab of
    // Home is shown or moved.
    try await browser.showSeededSpace("Work", 2)
    given = await windowA.waitForStill(false)
    try require(given, "Leaving Home in B didn't give A its tab back")
    let page = try await browser.open(counter("page"))
    defer { page.close() }
    shown = await windowB.waitForActiveRow("Counter page")
    try require(shown, "B doesn't show Work's page: \(windowB.activeRow ?? "none")")
    browser.ui.typeKey("w", modifierFlags: .command)
    let stays = await Harness.wait(for: 15) {
      windowB.tabTitles.isEmpty && browser.showsNoTab(in: windowB.element)
    }
    XCTAssertTrue(stays, "Closing Work's only tab didn't leave the window with no tab: \(windowB.tabTitles)")
    XCTAssertEqual(windowB.spaceName, "Work", "Closing Work's only tab left Work")
    XCTAssertFalse(windowA.showsStill, "A tab of Home was taken")
  }

  func testQuittingWithAStill() async throws {
    let (browser, windowA, windowB, a, b) = try await startWithTwoWindows()
    windowB.tabRow("Counter a")?.click()
    _ = await windowB.waitForActiveRow("Counter a")
    let still = await windowA.waitForStill()
    try require(still, "A shows no still")
    a.close()
    b.close()
    try await browser.quit()
    // With windows restored, A, which held only the placeholder under its
    // still, doesn't come back: a window holding nothing but a new tab page
    // doesn't.
    try Harness.setRestoreWindows(true)
    try await browser.start()
    let windows = try await browser.waitForNativeWindows(1, seconds: 60)
    for window in windows {
      let once = await window.waitForTabs(30) { $0.filter { $0 == "Counter a" }.count == 1 }
      XCTAssertTrue(once, "Counter a isn't listed once: \(window.tabTitles)")
      XCTAssertFalse(window.showsStill, "A window shows a still after a relaunch")
    }
    // The session's windows come back in turn, so once both tabs are back, so
    // is any window.
    for name in ["?a", "?b"] {
      let back = await browser.waitForTarget(name, seconds: 30)
      XCTAssertTrue(back, "The tab at \(name) didn't come back")
    }
    XCTAssertEqual(browser.nativeWindows.count, 1, "The window that showed only a still came back")
  }
}

extension NativeWindowTestCase {
  /// Puts the windows of `tabs` side by side, left to right, so a click
  /// meant for one never lands on another.
  func tile(_ tabs: [DevToolsSession], in browser: Browser) async throws {
    let session = try await browser.browserSession()
    defer { session.close() }
    let screen = NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900)
    let width = Int(screen.width) / tabs.count
    let height = Int(min(900, screen.height - 80))
    for (index, tab) in tabs.enumerated() {
      guard let targetID = try await tab.targetID(in: browser) else {
        throw HarnessError("A tab to tile has no target")
      }
      let window = try await session.send("Browser.getWindowForTarget", ["targetId": targetID])
      guard let windowID = window["windowId"] as? Int else {
        throw HarnessError("A tab to tile has no window")
      }
      try await session.send(
        "Browser.setWindowBounds",
        ["windowId": windowID, "bounds": ["left": index * width, "top": 40, "width": width, "height": height]])
    }
  }
}
