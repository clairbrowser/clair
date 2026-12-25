// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// The open new tab pages.
  func newTabPages() async throws -> [Target] {
    try await pageTargets().filter { $0.url.hasPrefix("chrome://newtab") }
  }

  func newTabPageCount() async throws -> Int {
    try await newTabPages().count
  }

  /// Opens a tab straight at `url`, so its page has no history before it and
  /// may close itself with window.close(), and returns a session on it once
  /// it has loaded.
  func openAlone(_ url: String) async throws -> DevToolsSession {
    let browser = try await browserSession()
    defer { browser.close() }
    let result = try await browser.send("Target.createTarget", ["url": url])
    guard let targetID = result["targetId"] as? String else {
      throw HarnessError("Target.createTarget returned no targetId")
    }
    let page = try await session(onTarget: targetID)
    let loaded = await Harness.wait(for: 60) {
      try await page.evaluate("document.readyState") as? String == "complete"
    }
    try require(loaded, "\(url) didn't finish loading")
    return page
  }
}

/// The tab a window shows after a close, by the user, a page or an extension,
/// or none.
@MainActor
final class TabCloseTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Starts with Home on Counter home alone, which the launch lists no tab
  /// beside.
  func startInHome(arguments: [String] = []) async throws -> (Browser, DevToolsSession) {
    let (browser, home) = try await startWithPage("counter.html?home", arguments: arguments)
    let alone = await browser.waitForTabs { $0 == ["Counter home"] }
    try require(alone, "Home doesn't list Counter home alone: \(browser.tabTitles)")
    let none = await Harness.wait(for: 10) { try await browser.newTabPageCount() == 0 }
    try require(none, "The launch's hidden page is still open once a tab shows")
    return (browser, home)
  }

  /// Cmd+W on a Space's only tab, on its new tab page: with an open favorite,
  /// the favorite shows; closing that leaves the window with no tab and the
  /// command bar; and Cmd+W then closes the window, while another Space has
  /// tabs, which it reopens with (spaces spec, "Tab chosen after a close" and
  /// "Closing a window keeps its tabs").
  func testClosingAnEmptyingSpacesTabs() async throws {
    let (browser, home) = try await startInHome()
    defer { home.close() }
    let fav = try await browser.open(counter("fav"))
    defer { fav.close() }
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    let favorite = await browser.waitForFavorites { $0 == ["Counter fav"] }
    try require(favorite, "Pin to Favorites didn't add a tile: \(browser.favoriteTitles)")

    try await createSpace("Work", in: browser)
    try await browser.open("chrome://newtab/").close()
    let only = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(only, "Work doesn't list its new tab page alone: \(browser.tabTitles)")
    browser.ui.typeKey("w", modifierFlags: .command)
    let favShown = await Harness.wait(for: 15) { try await browser.visibility(of: fav) == "visible" }
    XCTAssertTrue(favShown, "Closing the new tab page didn't show the open favorite")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Closing the new tab page closed the window")
    XCTAssertEqual(browser.spaceName, "Work", "Closing the new tab page left Work")
    let none = try await browser.newTabPageCount()
    XCTAssertEqual(none, 0, "A new tab page is open beside the favorite")

    // The favorite closes onto no tab, and Cmd+W, with the command bar still
    // open, closes the window.
    browser.ui.typeKey("w", modifierFlags: .command)
    let empty = await browser.waitForNoTab()
    try require(empty, "Closing the last open favorite didn't leave the window with no tab: \(browser.tabTitles)")
    XCTAssertTrue(
      browser.element("clair.commandBarField").waitForExistence(timeout: 10), "The command bar didn't open")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 15) { browser.visibleNativeWindowCount == 0 }
    try require(closed, "Cmd+W with no tab didn't close the window")

    // Reopened, the window shows Work with no tab and the command bar, and Home
    // lists the tab it kept.
    try browser.clickDockIcon()
    let reopened = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    try require(reopened, "The Dock icon didn't reopen the window")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window reopened on \(browser.spaceName), not Work")
    let reopenedEmpty = await browser.waitForNoTab(seconds: 30)
    XCTAssertTrue(reopenedEmpty, "Work shows or lists a tab: \(browser.tabTitles)")
    XCTAssertTrue(
      browser.element("clair.commandBarField").waitForExistence(timeout: 10), "The reopened window opened no command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeKept = await browser.waitForTabs(30) { $0 == ["Counter home"] }
    XCTAssertTrue(homeKept, "Home doesn't list the tab it kept: \(browser.tabTitles)")
  }

  /// A tab on its new tab page closes as any tab does, and leaves the window
  /// open with no tab: one that went back to it, one loading a page entered in
  /// the command bar, and a pinned tab.
  func testClosingATabOnItsNewTabPage() async throws {
    executionTimeAllowance = 240
    let (browser, home) = try await startInHome()
    defer { home.close() }
    try await createSpace("Work", in: browser)

    /// Opens a tab on its new tab page, which Work lists alone, and returns a
    /// session on it.
    func openNewTabPage() async throws -> DevToolsSession {
      let tab = try await browser.open("chrome://newtab/")
      let only = await browser.waitForTabs { $0 == ["New Tab"] }
      try require(only, "Work doesn't list its new tab page alone: \(browser.tabTitles)")
      return tab
    }

    /// Cmd+W, then checks for no tab in Work and the command bar open, which it
    /// closes.
    func closeExpectingNoTab(_ what: String) async throws {
      browser.ui.typeKey("w", modifierFlags: .command)
      let empty = await browser.waitForNoTab()
      XCTAssertTrue(empty, "Closing \(what) didn't leave the window with no tab: \(browser.tabTitles)")
      XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Closing \(what) closed the window")
      XCTAssertEqual(browser.spaceName, "Work", "Closing \(what) left Work")
      try require(
        browser.element("clair.commandBarField").waitForExistence(timeout: 10),
        "Closing \(what) didn't open the command bar")
      browser.ui.typeKey(.escape, modifierFlags: [])
    }

    // A tab that went back to its new tab page.
    let tab = try await openNewTabPage()
    defer { tab.close() }
    try await tab.navigate(to: counter("visited"))
    _ = await browser.waitForActiveRow("Counter visited")
    _ = try await tab.evaluate("history.back(); 1")
    let back = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(back, "The tab didn't go back to its new tab page: \(browser.tabTitles)")
    try await closeExpectingNoTab("a tab that went back to its new tab page")

    // A new tab page loading a page entered in the command bar.
    try await openNewTabPage().close()
    browser.ui.typeKey("l", modifierFlags: .command)
    let field = browser.element("clair.commandBarField")
    try require(field.waitForExistence(timeout: 10), "Cmd+L didn't open the command bar")
    field.typeKey("a", modifierFlags: .command)
    field.typeText("\(fixture.baseURL)/slow-page\n")
    // The server has the request, which it answers 20 seconds later.
    let hits = try XCTUnwrap(URL(string: "\(fixture.baseURL)/hits?slow-page"))
    let loading = await Harness.wait(for: 10) {
      let (data, _) = try await URLSession.shared.data(from: hits)
      return (Int(String(decoding: data, as: UTF8.self)) ?? 0) > 0
    }
    try require(loading, "The new tab page didn't start loading the slow page")
    try await closeExpectingNoTab("a new tab page loading a page")
    let slowGone = try await browser.target(endingWith: "/slow-page")
    XCTAssertNil(slowGone, "The tab loading the slow page stayed open")

    // A pinned tab on the new tab page keeps its pin.
    try await openNewTabPage().close()
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["New Tab"] }
    try require(pinned, "Cmd+D didn't pin the new tab page: \(browser.pinTitles)")
    let unlisted = await browser.waitForTabs { $0.isEmpty }
    try require(unlisted, "The pinned new tab page is still a Today tab: \(browser.tabTitles)")
    try await closeExpectingNoTab("a pinned tab on the new tab page")
    XCTAssertEqual(browser.pinTitles, ["New Tab"], "Closing the pinned tab removed its pin")
  }

  /// A page that closes its own tab (window.close()): the window shows the
  /// tab a close by the user would, in the same Space, and never another
  /// Space's tab (spaces spec, "A tab closed by its page or an extension").
  /// On the way, with the Space the first close emptied: switching back to
  /// it shows no tab still. And at the end, a page that asks before leaving, the Space's only Today tab: Cmd+W, then staying,
  /// keeps it active and the only tab, though an open favorite could show
  /// instead (spaces spec, "Staying on a page that asks").
  ///
  /// A runtime test for the engine: it closes the tab, asks about the page
  /// and chooses the tab shown next.
  func testATabClosedByItsPageAndOneThatStays() async throws {
    executionTimeAllowance = 300
    let (browser, home) = try await startInHome()
    defer { home.close() }

    // The Space's last tab: no tab in Work, Home untouched.
    try await createSpace("Work", in: browser)
    let last = try await browser.openAlone(url("close-self.html?last"))
    defer { last.close() }
    _ = await browser.waitForActiveRow("Close last")
    try await last.click("close")
    let empty = await browser.waitForNoTab()
    XCTAssertTrue(empty, "The page closing Work's last tab didn't leave the window with no tab: \(browser.tabTitles)")
    XCTAssertEqual(browser.spaceName, "Work", "The page's close left Work")
    let homeHidden = try await browser.visibility(of: home)
    XCTAssertEqual(homeHidden, "hidden", "The page's close showed Home's tab")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The page's close closed the window")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // Switching back to Work, emptied, shows no tab.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("2", modifierFlags: .control)
    let backInWork = await browser.waitForSpace("Work")
    try require(backInWork, "Ctrl+2 didn't show Work: \(browser.spaceName)")
    let stillEmpty = await browser.waitForNoTab()
    XCTAssertTrue(stillEmpty, "Switched back to, Work shows or lists a tab: \(browser.tabTitles)")
    try require(
      browser.element("clair.commandBarField").waitForExistence(timeout: 10),
      "Switching to Work, which lists no tab, didn't open the command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // T above U, T not selected from another tab: U shows, in Work.
    let u = try await browser.open(counter("U"))
    defer { u.close() }
    _ = await browser.waitForActiveRow("Counter U")
    let t = try await browser.openAlone(url("close-self.html?T"))
    let x = try await browser.open(counter("X"))
    defer {
      t.close()
      x.close()
    }
    // X closes onto T, Clair's choice, which sets no tab T came from.
    _ = await browser.waitForActiveRow("Counter X")
    browser.ui.typeKey("w", modifierFlags: .command)
    let onT = await browser.waitForActiveRow("Close T")
    try require(onT, "Closing X didn't show T: \(browser.activeRow ?? "none")")
    let listed = await browser.waitForTabs { $0 == ["Close T", "Counter U"] }
    try require(listed, "Work doesn't list T above U: \(browser.tabTitles)")
    try await t.click("close")
    let onU = await browser.waitForActiveRow("Counter U")
    XCTAssertTrue(onU, "The page's close didn't show the row below: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.spaceName, "Work", "The page's close left Work")
    let uShown = try await browser.visibility(of: u)
    XCTAssertEqual(uShown, "visible", "U's page isn't shown")

    // With an open favorite and no other row, the favorite shows.
    try await createSpace("Travel", in: browser)
    let fav = try await browser.open(counter("fav"))
    defer { fav.close() }
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    _ = await browser.waitForFavorites { $0 == ["Counter fav"] }
    let alone = try await browser.openAlone(url("close-self.html?alone"))
    defer { alone.close() }
    let onAlone = await browser.waitForActiveRow("Close alone")
    try require(onAlone, "Travel doesn't show the page that closes itself: \(browser.activeRow ?? "none")")
    let favoritePagesBefore = try await browser.newTabPageCount()
    try await alone.click("close")
    let favShown = await Harness.wait(for: 15) { try await browser.visibility(of: fav) == "visible" }
    XCTAssertTrue(favShown, "The page's close didn't show the open favorite")
    let favoritePagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(favoritePagesAfter, favoritePagesBefore, "The page's close opened a new tab page")
    XCTAssertEqual(browser.spaceName, "Travel", "The page's close left Travel")

    // A page that asks, Travel's only Today tab now: Cmd+W, then staying.
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    let page = "Clair leave page"
    _ = await browser.waitForActiveRow(page)
    let only = await browser.waitForTabs { $0 == [page] }
    try require(only, "Travel doesn't list the page that asks alone: \(browser.tabTitles)")
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")

    let askingPagesBefore = try await browser.newTabPageCount()
    browser.ui.typeKey("w", modifierFlags: .command)
    let cancel = browser.ui.buttons["Cancel"]
    try require(cancel.waitForExistence(timeout: 15), "Closing the tab didn't ask about the page")
    cancel.click()
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.activeRow, page, "Staying on the page showed another tab")
    XCTAssertEqual(browser.tabTitles, [page], "Staying on the page changed Travel's list")
    let askingPagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(askingPagesAfter, askingPagesBefore, "Staying on the page opened a new tab page")
    XCTAssertEqual(browser.spaceName, "Travel", "Staying on the page left Travel")
    _ = try await asking.evaluate("window.guard = false; 1")
  }

  /// What an extension does to the active tab, which is a page Clair hides
  /// while the window shows no tab or a still. Removing it
  /// (chrome.tabs.remove) leaves the window as it was; removing a Space's only
  /// tab leaves the window with no tab; and loading a URL in the hidden page
  /// (chrome.tabs.update) lists it as a tab. Then a page that asks stays active
  /// when the user stays, and its next row shows when the user leaves.
  func testATabRemovedByAnExtension() async throws {
    executionTimeAllowance = 240
    let extensionPath = Fixture.directory.appending(path: "extensions/tab-remover").path
    let (browser, home) = try await startInHome(arguments: ["--load-extension=\(extensionPath)"])
    defer { home.close() }
    let worker = try await extensionWorker(browser, named: "Clair Test Tab Remover")
    defer { worker.close() }
    func removeActiveTab() async throws -> String {
      try await worker.evaluate("removeActiveTab()") as? String ?? ""
    }

    /// Has the extension remove the hidden page, and checks that another took
    /// its place.
    func removeHiddenPage(_ call: String, _ what: String) async throws {
      let old = try await browser.newTabPages().map(\.id)
      let removed = try await worker.evaluate(call) as? String ?? ""
      try require(removed.hasPrefix("chrome://newtab"), "The extension removed \(removed), not the hidden page \(what)")
      let replaced = await Harness.wait(for: 15) {
        let pages = try await browser.newTabPages()
        return pages.count == old.count && pages.map(\.id) != old
      }
      XCTAssertTrue(replaced, "The hidden page wasn't replaced \(what)")
    }

    // The hidden page of a window with no tab, while Home has tabs.
    try await createSpace("Work", in: browser)
    browser.ui.activate()
    try await removeHiddenPage("removeActiveTab()", "with no tab")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Removing the hidden page closed the window")
    XCTAssertEqual(browser.spaceName, "Work", "Removing the hidden page left Work")
    let stillEmpty = await browser.waitForNoTab()
    XCTAssertTrue(stillEmpty, "Removing the hidden page showed or listed a tab: \(browser.tabTitles)")

    // Loading a URL in it makes it Work's only tab, which is removed next.
    _ = try await worker.evaluate("openInActiveTab('\(counter("loaded"))')")
    let loaded = await browser.waitForActiveRow("Counter loaded")
    try require(loaded, "The page loaded in the hidden page isn't shown: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.tabTitles, ["Counter loaded"], "Work doesn't list the loaded page alone")
    _ = try await removeActiveTab()
    let emptied = await browser.waitForNoTab()
    XCTAssertTrue(emptied, "Removing Work's only tab didn't leave the window with no tab: \(browser.tabTitles)")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Removing Work's only tab closed the window")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // The hidden page under a still: a second window takes the first's tab.
    let next = try await browser.open(counter("next"))
    defer { next.close() }
    _ = await browser.waitForActiveRow("Counter next")
    let first = try XCTUnwrap(browser.nativeWindows.first)
    browser.ui.typeKey("n", modifierFlags: .command)
    let windows = try await browser.waitForNativeWindows(2)
    let second = try XCTUnwrap(windows.first { $0.frame != first.frame }, "Can't tell the new window")
    browser.ui.typeKey(.escape, modifierFlags: [])
    second.tabRow("Counter next")?.click()
    let still = await first.waitForStill()
    try require(still, "The first window shows no still of the tab the second took")
    try await removeHiddenPage("removeOtherWindowsActiveTab()", "under a still")
    XCTAssertTrue(first.showsStill, "Removing the hidden page ended the still")
    XCTAssertEqual(browser.nativeWindows.count, 2, "Removing the hidden page closed the window with the still")
    // The second window closes, and the first shows the tab again.
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    _ = try await browser.waitForNativeWindows(1)
    let backOnNext = await browser.waitForActiveRow("Counter next")
    try require(backOnNext, "The first window didn't get its tab back: \(browser.activeRow ?? "none")")

    // A page that asks, above Counter next.
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    let page = "Clair leave page"
    let listed = await browser.waitForTabs { $0 == [page, "Counter next"] }
    try require(listed, "Work doesn't list the page that asks above Counter next: \(browser.tabTitles)")
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")
    let pagesBefore = try await browser.newTabPageCount()

    browser.ui.activate()
    _ = try await removeActiveTab()
    let cancel = browser.ui.buttons["Cancel"]
    try require(cancel.waitForExistence(timeout: 15), "Removing the tab didn't ask about the page")
    cancel.click()
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.activeRow, page, "Staying on the page showed another tab")
    var pagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(pagesAfter, pagesBefore, "Staying on the page opened a new tab page")

    browser.ui.activate()
    _ = try await removeActiveTab()
    let leave = browser.ui.buttons["Leave"]
    try require(leave.waitForExistence(timeout: 15), "Removing the tab again didn't ask about the page")
    leave.click()
    let onNext = await browser.waitForActiveRow("Counter next")
    XCTAssertTrue(onNext, "Leaving the page didn't show the next row: \(browser.activeRow ?? "none")")
    let closed = await browser.waitForTabs { $0 == ["Counter next"] }
    XCTAssertTrue(closed, "The page that asked didn't close: \(browser.tabTitles)")
    pagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(pagesAfter, pagesBefore, "Leaving the page opened a new tab page")
    XCTAssertEqual(browser.spaceName, "Work", "Leaving the page left Work")
  }
}
