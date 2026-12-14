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
/// and the emptied Space's new tab page (refine-tab-close-and-launch).
@MainActor
final class TabCloseTests: NativeWindowTestCase {
  func counter(_ name: String) -> String { url("counter.html?\(name)") }

  /// Creates a Space, which opens on a new tab page, and closes the command
  /// bar it opens with.
  func createSpace(_ name: String, in browser: Browser) async throws {
    try browser.chooseSpacesItem("New Space…")
    let field = browser.element("clair.newSpaceName")
    try require(field.waitForExistence(timeout: 10), "The New Space form didn't open")
    field.click()
    field.typeText(name)
    browser.element("clair.createSpace").click()
    let shown = await browser.waitForSpace(name)
    try require(shown, "The window doesn't show \(name)")
    browser.ui.typeKey(.escape, modifierFlags: [])
  }

  /// Starts with Home on Counter home alone: the new tab page a fresh launch
  /// opens beside it closes, so the only new tab pages are the test's.
  func startInHome(arguments: [String] = []) async throws -> (Browser, DevToolsSession) {
    let (browser, home) = try await startWithPage("counter.html?home", arguments: arguments)
    _ = await browser.waitForTabs(5) { $0.contains("New Tab") }
    if browser.tabRow("New Tab") != nil {
      try await closeNewTabRow(in: browser)
    }
    let alone = await browser.waitForTabs { $0 == ["Counter home"] }
    try require(alone, "Home doesn't list Counter home alone: \(browser.tabTitles)")
    let none = await Harness.wait(for: 10) { try await browser.newTabPageCount() == 0 }
    try require(none, "A new tab page is still open at the start")
    return (browser, home)
  }

  /// Closes the shown Space's new tab page, which a new Space opens with, once
  /// it lists another tab to show instead.
  func closeNewTabRow(in browser: Browser) async throws {
    let row = try XCTUnwrap(browser.tabRow("New Tab"), "The Space lists no new tab page")
    row.click()
    _ = await browser.waitForActiveRow("New Tab")
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await browser.waitForTabs { !$0.contains("New Tab") }
    try require(closed, "Cmd+W didn't close the new tab page: \(browser.tabTitles)")
  }

  /// Cmd+W on the emptied Space's clean new tab page: with an open favorite,
  /// the favorite shows and the window stays; with none, while another Space
  /// has tabs, the window closes (spaces spec, "Tab chosen after a close").
  func testClosingTheEmptiedSpacesNewTabPage() async throws {
    let (browser, home) = try await startInHome()
    defer { home.close() }
    let fav = try await browser.open(counter("fav"))
    defer { fav.close() }
    _ = await browser.waitForActiveRow("Counter fav")
    try browser.choose("Pin to Favorites", inMenuOf: try XCTUnwrap(browser.tabRow("Counter fav")))
    let favorite = await browser.waitForFavorites { $0 == ["Counter fav"] }
    try require(favorite, "Pin to Favorites didn't add a tile: \(browser.favoriteTitles)")

    try await createSpace("Work", in: browser)
    let only = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(only, "Work doesn't list its new tab page alone: \(browser.tabTitles)")
    browser.ui.typeKey("w", modifierFlags: .command)
    let favShown = await Harness.wait(for: 15) { try await browser.visibility(of: fav) == "visible" }
    XCTAssertTrue(favShown, "Closing the new tab page didn't show the open favorite")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Closing the new tab page closed the window")
    XCTAssertEqual(browser.spaceName, "Work", "Closing the new tab page left Work")
    let none = try await browser.newTabPageCount()
    XCTAssertEqual(none, 0, "A new tab page is open beside the favorite")

    // The favorite closes onto a new tab page, which then closes the window.
    browser.ui.typeKey("w", modifierFlags: .command)
    let newTab = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(newTab, "Closing the last open favorite didn't leave a new tab page: \(browser.tabTitles)")
    // The command bar it opens with closes first.
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 15) { browser.visibleNativeWindowCount == 0 }
    try require(closed, "Closing the emptied Space's clean new tab page didn't close the window")

    // keep-today-tabs-on-last-window-close: reopened, the window shows Work
    // on one new tab page, and Home lists the tab it kept.
    try browser.clickDockIcon()
    let reopened = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    try require(reopened, "The Dock icon didn't reopen the window")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window reopened on \(browser.spaceName), not Work")
    let reopenedOnNewTab = await browser.waitForTabs(30) { $0 == ["New Tab"] }
    XCTAssertTrue(reopenedOnNewTab, "Work doesn't show one new tab page: \(browser.tabTitles)")
    let newTabPages = try await browser.newTabPageCount()
    XCTAssertEqual(newTabPages, 1, "The reopened window has more than one new tab page")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeKept = await browser.waitForTabs(30) { $0 == ["Counter home"] }
    XCTAssertTrue(homeKept, "Home doesn't list the tab it kept: \(browser.tabTitles)")
  }

  /// A new tab page that isn't clean closes as any tab does, and leaves one
  /// fresh new tab page in an open window: a tab that went back to its new
  /// tab page, one loading a page entered in the command bar, and a pinned
  /// tab on the new tab page (refine-tab-close-and-launch D2).
  func testClosingANewTabPageThatIsntClean() async throws {
    executionTimeAllowance = 240
    let (browser, home) = try await startInHome()
    defer { home.close() }
    try await createSpace("Work", in: browser)
    let only = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(only, "Work doesn't list its new tab page alone: \(browser.tabTitles)")

    /// Cmd+W, then checks for one fresh new tab page in Work, other than
    /// `old`.
    func closeExpectingAFreshPage(_ old: String, _ what: String) async throws -> String {
      browser.ui.typeKey("w", modifierFlags: .command)
      var fresh: [Browser.Target] = []
      let replaced = await Harness.wait(for: 15) {
        fresh = try await browser.newTabPages().filter { $0.id != old }
        return fresh.count == 1 && browser.tabTitles == ["New Tab"]
      }
      XCTAssertTrue(replaced, "Closing \(what) didn't leave one fresh new tab page: \(browser.tabTitles)")
      XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Closing \(what) closed the window")
      XCTAssertEqual(browser.spaceName, "Work", "Closing \(what) left Work")
      let stale = try await browser.newTabPages().contains { $0.id == old }
      XCTAssertFalse(stale, "\(what) didn't close")
      browser.ui.typeKey(.escape, modifierFlags: [])
      return try XCTUnwrap(fresh.first?.id)
    }

    // A tab that went back to its new tab page.
    let firstPages = try await browser.newTabPages()
    var page = try XCTUnwrap(firstPages.first)
    let tab = try await browser.session(onTarget: page.id)
    defer { tab.close() }
    try await tab.navigate(to: counter("visited"))
    _ = try await tab.evaluate("history.back(); 1")
    let back = await Harness.wait(for: 15) {
      try await browser.pageTargets().first { $0.id == page.id }?.url.hasPrefix("chrome://newtab") == true
    }
    try require(back, "The tab didn't go back to its new tab page")
    try await Task.sleep(for: .seconds(1))
    var id = try await closeExpectingAFreshPage(page.id, "a tab that went back to its new tab page")

    // A new tab page loading a page entered in the command bar.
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
    id = try await closeExpectingAFreshPage(id, "a new tab page loading a page")
    let slowGone = try await browser.target(endingWith: "/slow-page")
    XCTAssertNil(slowGone, "The tab loading the slow page stayed open")

    // A pinned tab on the new tab page keeps its pin.
    browser.ui.typeKey("d", modifierFlags: .command)
    let pinned = await browser.waitForPins { $0 == ["New Tab"] }
    try require(pinned, "Cmd+D didn't pin the new tab page: \(browser.pinTitles)")
    let unlisted = await browser.waitForTabs { $0.isEmpty }
    try require(unlisted, "The pinned new tab page is still a Today tab: \(browser.tabTitles)")
    let pinnedPages = try await browser.newTabPages()
    page = try XCTUnwrap(pinnedPages.first)
    _ = try await closeExpectingAFreshPage(page.id, "a pinned tab on the new tab page")
    XCTAssertEqual(browser.pinTitles, ["New Tab"], "Closing the pinned tab removed its pin")
  }

  /// The Space's last tab asks before leaving: Cmd+W, then staying, keeps it
  /// active and the only tab (spaces spec, "Staying on a page that asks").
  func testStayingOnTheSpacesLastTab() async throws {
    let (browser, home) = try await startInHome()
    defer { home.close() }
    try await createSpace("Work", in: browser)
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    let page = "Clair leave page"
    _ = await browser.waitForActiveRow(page)
    try await closeNewTabRow(in: browser)
    let alone = await browser.waitForTabs { $0 == [page] }
    try require(alone, "Work doesn't list the page that asks alone: \(browser.tabTitles)")
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")

    let pagesBefore = try await browser.newTabPageCount()
    browser.ui.typeKey("w", modifierFlags: .command)
    let cancel = browser.ui.buttons["Cancel"]
    try require(cancel.waitForExistence(timeout: 15), "Closing the tab didn't ask about the page")
    cancel.click()
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.activeRow, page, "Staying on the page showed another tab")
    XCTAssertEqual(browser.tabTitles, [page], "Staying on the page changed Work's list")
    let pagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(pagesAfter, pagesBefore, "Staying on the page opened a new tab page")
    XCTAssertEqual(browser.spaceName, "Work", "Staying on the page left Work")
    _ = try await asking.evaluate("window.guard = false; 1")
  }

  /// A page that closes its own tab (window.close()): the window shows the
  /// tab a close by the user would, in the same Space, and never another
  /// Space's tab (spaces spec, "A tab closed by its page or an extension").
  func testATabClosedByItsPage() async throws {
    executionTimeAllowance = 300
    let (browser, home) = try await startInHome()
    defer { home.close() }

    // The Space's last tab: one new tab page in Work, Home untouched.
    try await createSpace("Work", in: browser)
    let last = try await browser.openAlone(url("close-self.html?last"))
    defer { last.close() }
    _ = await browser.waitForActiveRow("Close last")
    try await closeNewTabRow(in: browser)
    let pagesBefore = try await browser.newTabPageCount()
    try await last.click("close")
    let newTab = await browser.waitForTabs { $0 == ["New Tab"] }
    XCTAssertTrue(newTab, "The page closing Work's last tab didn't leave one new tab page: \(browser.tabTitles)")
    let pagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(pagesAfter, pagesBefore + 1, "The page's close opened \(pagesAfter - pagesBefore) new tab pages")
    XCTAssertEqual(browser.spaceName, "Work", "The page's close left Work")
    let homeHidden = try await browser.visibility(of: home)
    XCTAssertEqual(homeHidden, "hidden", "The page's close showed Home's tab")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The page's close closed the window")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // T above U, T not selected from another tab: U shows, in Work.
    let u = try await browser.open(counter("U"))
    defer { u.close() }
    _ = await browser.waitForActiveRow("Counter U")
    try await closeNewTabRow(in: browser)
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
    _ = await browser.waitForActiveRow("Close alone")
    try await closeNewTabRow(in: browser)
    let onAlone = await browser.waitForActiveRow("Close alone")
    try require(onAlone, "Travel doesn't show the page that closes itself: \(browser.activeRow ?? "none")")
    let favoritePagesBefore = try await browser.newTabPageCount()
    try await alone.click("close")
    let favShown = await Harness.wait(for: 15) { try await browser.visibility(of: fav) == "visible" }
    XCTAssertTrue(favShown, "The page's close didn't show the open favorite")
    let favoritePagesAfter = try await browser.newTabPageCount()
    XCTAssertEqual(favoritePagesAfter, favoritePagesBefore, "The page's close opened a new tab page")
    XCTAssertEqual(browser.spaceName, "Travel", "The page's close left Travel")
  }

  /// An extension that removes the active tab (chrome.tabs.remove): the
  /// emptied Space's new tab page leaves the window open on one new tab page;
  /// a page that asks stays active when the user stays, and its next row
  /// shows, with no new tab page, when the user leaves (D7).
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

    // The emptied Space's clean new tab page, while Home has tabs.
    try await createSpace("Work", in: browser)
    let only = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(only, "Work doesn't list its new tab page alone: \(browser.tabTitles)")
    let workPages = try await browser.newTabPages()
    let old = try XCTUnwrap(workPages.first?.id)
    browser.ui.activate()
    let removed = try await removeActiveTab()
    try require(removed.hasPrefix("chrome://newtab"), "The extension removed \(removed), not the new tab page")
    var fresh: [Browser.Target] = []
    let replaced = await Harness.wait(for: 15) {
      fresh = try await browser.newTabPages()
      return fresh.count == 1 && fresh[0].id != old
    }
    XCTAssertTrue(replaced, "Removing the new tab page didn't leave one fresh one: \(fresh.map(\.id)) vs \(old)")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Removing the new tab page closed the window")
    XCTAssertEqual(browser.spaceName, "Work", "Removing the new tab page left Work")
    XCTAssertEqual(browser.tabTitles, ["New Tab"], "Work doesn't list one new tab page")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // A page that asks, above Counter next.
    let next = try await browser.open(counter("next"))
    defer { next.close() }
    _ = await browser.waitForActiveRow("Counter next")
    try await closeNewTabRow(in: browser)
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

  /// Switching back to an emptied Space shows its new tab page, not a second
  /// one (refine-tab-close-and-launch D4).
  func testSwitchingBackToAnEmptiedSpace() async throws {
    let (browser, home) = try await startInHome()
    defer { home.close() }
    try await createSpace("Work", in: browser)
    let w = try await browser.open(counter("w"))
    defer { w.close() }
    _ = await browser.waitForActiveRow("Counter w")
    try await closeNewTabRow(in: browser)
    browser.ui.typeKey("w", modifierFlags: .command)
    let emptied = await browser.waitForTabs { $0 == ["New Tab"] }
    try require(emptied, "Closing Work's last tab didn't leave a new tab page: \(browser.tabTitles)")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let pages = try await browser.newTabPages().map(\.id)
    try require(pages.count == 1, "\(pages.count) new tab pages are open in Work")

    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("2", modifierFlags: .control)
    let back = await browser.waitForSpace("Work")
    try require(back, "Ctrl+2 didn't show Work: \(browser.spaceName)")
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.tabTitles, ["New Tab"], "Work lists more than its new tab page")
    let after = try await browser.newTabPages().map(\.id)
    XCTAssertEqual(after, pages, "Switching back to Work opened another new tab page")
  }
}
