// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The new tab page: an empty web page with no most-visited tiles, under
/// ClairUI's logo and shortcuts, which show while the tab is on it, and in a
/// window with no tab.
@MainActor
final class NewTabPageTests: NativeWindowTestCase {
  /// The windows with a sidebar.
  func nativeWindows(_ browser: Browser) -> XCUIElementQuery {
    browser.ui.nativeWindowQuery
  }

  /// Opens a window with Cmd+N, or an incognito one with Shift+Cmd+N, and
  /// returns where to look in it: the incognito window, found by its badge,
  /// or for a regular window the whole app. XCUITest doesn't list windows
  /// front to back, and the tests start from a window on a visited page, so
  /// only the new one shows the logo and the command bar.
  func openWindow(_ browser: Browser, incognito: Bool = false) async throws -> XCUIElement {
    let count = nativeWindows(browser).count
    browser.ui.typeKey("n", modifierFlags: incognito ? [.command, .shift] : .command)
    let opened = await Harness.wait(for: 30) { self.nativeWindows(browser).count > count }
    try require(opened, "No \(incognito ? "incognito " : "")window opened")
    if incognito {
      let window = browser.ui.windows.containing(.staticText, identifier: "Incognito").firstMatch
      try require(window.appears(within: 10), "The new window has no incognito badge")
      return window
    }
    return browser.ui
  }

  /// Opens the command bar on the active tab with Cmd+L and returns its field.
  func openCommandBar(_ browser: Browser, in root: XCUIElement) throws -> XCUIElement {
    browser.ui.typeKey("l", modifierFlags: .command)
    let field = browser.element("clair.commandBarField", in: root)
    try require(field.takesKeyboard(within: 10), "Cmd+L didn't open the command bar")
    return field
  }

  func newTabPage(in root: XCUIElement) -> XCUIElement {
    root.descendants(matching: .any).matching(identifier: "new-tab-page").firstMatch
  }

  func waitForNewTabPage(_ shown: Bool, in root: XCUIElement, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.newTabPage(in: root).exists == shown }
  }

  /// A session on the only new tab page, or a window's hidden one.
  func newTabPageSession(_ browser: Browser) async throws -> DevToolsSession {
    var target: Browser.Target?
    let found = await Harness.wait(for: 30) {
      target = try await browser.pageTargets().first {
        $0.url.hasPrefix("chrome://newtab") || $0.url.hasPrefix("chrome://new-tab-page-third-party")
      }
      return target != nil
    }
    try require(found, "No new tab page is open")
    return try await browser.session(onTarget: try XCTUnwrap(target).id)
  }

  /// A new window, which has no tab, shows the view, behind the command bar and
  /// with it closed; choosing a page removes it; a tab opened on the new tab
  /// page shows it, until a page loads, and again when the tab goes back; and
  /// an incognito window, opened beside it, shows no tab and the view, its
  /// last tab closing leaves it open so, and its own tab on the new tab page
  /// shows it too (spaces spec, "A window with no tab"). Chromium's page under
  /// the view names none of the pages visited.
  /// The rows' labels and keys are
  /// `NewTabPageViewTests.theFourRowsInOrder`'s to check.
  ///
  /// A runtime test for the engine: it says which tab is on a new tab page,
  /// through a navigation and back, and which window is incognito, and the page
  /// itself is Chromium's.
  func testANewWindowAndAnIncognitoWindowShowIt() async throws {
    let (browser, tab) = try await startWithPage("index.html?visited")
    defer { tab.close() }
    for index in 0..<6 {
      try await tab.navigate(to: url(index.isMultiple(of: 2) ? "index.html?visited" : "counter.html?visited"))
    }
    let window = try await openWindow(browser)
    let shown = await waitForNewTabPage(true, in: window)
    try require(shown, "The new window shows no new tab page view")
    XCTAssertEqual(newTabPage(in: window).images.count, 0, "The logo is an accessibility element")
    try require(
      browser.element("clair.commandBarField", in: window).appears(within: 10),
      "The new window didn't open the command bar")
    XCTAssertTrue(newTabPage(in: window).exists, "The new tab page view went behind the command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let closed = await Harness.wait(for: 10) { !browser.element("clair.commandBarField", in: window).exists }
    try require(closed, "Esc didn't close the command bar")
    XCTAssertTrue(newTabPage(in: window).exists, "The new tab page view went with the command bar")

    // Choosing a page removes the view. In a tab on its new tab page, going
    // back brings it back.
    try await browser.open("chrome://newtab/").close()
    _ = await browser.waitForActiveRow("New Tab")
    try await checkNoMostVisitedSites(browser)
    let field = try openCommandBar(browser, in: window)
    field.typeKey("a", modifierFlags: .command)
    field.paste(url("index.html?chosen"))
    field.typeText("\n")
    let gone = await waitForNewTabPage(false, in: window)
    XCTAssertTrue(gone, "The new tab page view stayed over the chosen page")
    let loaded = await Harness.wait(for: 15) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?chosen") }
    }
    try require(loaded, "The chosen page didn't open")
    browser.ui.typeKey("[", modifierFlags: .command)
    let back = await waitForNewTabPage(true, in: window)
    XCTAssertTrue(back, "Going back didn't bring the new tab page view back")

    // An incognito window. It's looked at alone: the regular one beside it
    // shows the view again.
    let incognito = try await openWindow(browser, incognito: true)
    let commandBar = browser.element("clair.commandBarField", in: incognito)
    XCTAssertTrue(commandBar.takesKeyboard(within: 10), "The incognito window didn't open the command bar")
    XCTAssertTrue(browser.showsNoTab(in: incognito), "The incognito window shows a tab, or no logo")
    let rows = incognito.descendants(matching: .any).matching(identifier: "clair.tabRow")
    XCTAssertEqual(rows.count, 0, "The incognito window lists a tab")

    // Its only tab, on the new tab page: the view covers Chromium's page.
    commandBar.typeText("chrome://newtab\n")
    let listed = await Harness.wait(for: 15) { rows.count == 1 }
    try require(listed, "The incognito window doesn't list the tab opened in it")
    let overPage = await waitForNewTabPage(true, in: incognito)
    XCTAssertTrue(overPage, "The incognito window's new tab page shows no view")

    // Closing it leaves the window open, with no tab and the command bar.
    let count = nativeWindows(browser).count
    browser.ui.typeKey("w", modifierFlags: .command)
    let empty = await Harness.wait(for: 15) { rows.count == 0 && browser.showsNoTab(in: incognito) }
    XCTAssertTrue(empty, "The incognito window's last tab closing didn't leave it with no tab")
    XCTAssertTrue(commandBar.appears(within: 10), "The last tab's close didn't open the command bar")
    // A regression: the command bar, which opens before the tab has gone,
    // offered to switch to it.
    let forgotten = await browser.waitForNoSwitchToTab(in: incognito)
    XCTAssertTrue(forgotten, "The incognito window's command bar lists the tab that closed")
    XCTAssertEqual(nativeWindows(browser).count, count, "The incognito window closed with its last tab")
    browser.ui.typeKey("w", modifierFlags: .command)
    let windowClosed = await Harness.wait(for: 15) { self.nativeWindows(browser).count == count - 1 }
    XCTAssertTrue(windowClosed, "Cmd+W with no tab didn't close the incognito window")
  }

  /// A page visited many times gets no tile or link on the new tab page, the
  /// only one open, which keeps its title.
  private func checkNoMostVisitedSites(_ browser: Browser) async throws {
    let page = try await newTabPageSession(browser)
    defer { page.close() }
    let loaded = await Harness.wait(for: 30) {
      try await page.evaluate("document.readyState") as? String == "complete"
    }
    try require(loaded, "The new tab page didn't finish loading")
    let host = try XCTUnwrap(URL(string: fixture.baseURL)?.host())
    let found =
      try await page.evaluate(
        """
        (() => {
          const html = document.documentElement.outerHTML;
          return [
            document.querySelectorAll('cr-most-visited').length,
            document.querySelectorAll('a').length,
            html.includes('\(host)') || html.includes('index.html') || html.includes('counter.html'),
          ];
        })()
        """) as? [Any] ?? []
    XCTAssertEqual(found.first as? Int, 0, "The new tab page has a most-visited element")
    XCTAssertEqual(found.dropFirst().first as? Int, 0, "The new tab page has a link")
    XCTAssertEqual(found.last as? Bool, false, "The new tab page names the visited page")
    let title = try await page.evaluate("document.title") as? String
    XCTAssertEqual(title, "New Tab", "The new tab page's title")
    // The card's own colour, in Light or Dark Mode, whatever the theme.
    let background =
      try await page.evaluate("getComputedStyle(document.documentElement).backgroundColor") as? String
    XCTAssertTrue(
      ["rgb(255, 255, 255)", "rgb(30, 30, 30)"].contains(background ?? ""),
      "The new tab page's background is \(background ?? "none"), not the card's")
  }
}
