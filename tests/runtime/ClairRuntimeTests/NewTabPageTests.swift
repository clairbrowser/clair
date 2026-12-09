// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The new tab page (add-new-tab-page-shortcuts tasks 1.3 and 2.7): an empty
/// web page with no most-visited tiles, under ClairUI's logo and shortcuts,
/// which show only in regular windows and only while the tab is on it.
@MainActor
final class NewTabPageTests: NativeWindowTestCase {
  static let labels = [
    "Open Location Bar", "Copy Page URL", "Open Link in Split View", "Open Link in Peek",
  ]
  static let keys = ["⌘ L", "⇧ ⌘ C", "⌥ Click", "⇧ Click"]

  /// The windows with a sidebar.
  func nativeWindows(_ browser: Browser) -> XCUIElementQuery {
    browser.ui.windows.containing(.any, identifier: "clair.sidebar")
  }

  /// Opens a window with Cmd+N, or an incognito one with Shift+Cmd+N, and
  /// returns where to look in it: the incognito window, found by its badge,
  /// or for a regular window the whole app. XCUITest doesn't list windows
  /// front to back, and the tests start from a window on a visited page, so
  /// only the new one shows a new tab page and the command bar.
  func openWindow(_ browser: Browser, incognito: Bool = false) async throws -> XCUIElement {
    let count = nativeWindows(browser).count
    browser.ui.typeKey("n", modifierFlags: incognito ? [.command, .shift] : .command)
    let opened = await Harness.wait(for: 30) { self.nativeWindows(browser).count > count }
    try require(opened, "No \(incognito ? "incognito " : "")window opened")
    if incognito {
      let window = browser.ui.windows.containing(.staticText, identifier: "Incognito").firstMatch
      try require(window.waitForExistence(timeout: 10), "The new window has no incognito badge")
      return window
    }
    return browser.ui
  }

  /// Opens the command bar on the active tab with Cmd+L and returns its field.
  func openCommandBar(_ browser: Browser, in root: XCUIElement) throws -> XCUIElement {
    browser.ui.typeKey("l", modifierFlags: .command)
    let field = browser.element("clair.commandBarField", in: root)
    try require(field.waitForExistence(timeout: 10), "Cmd+L didn't open the command bar")
    return field
  }

  func newTabPage(in root: XCUIElement) -> XCUIElement {
    root.descendants(matching: .any).matching(identifier: "new-tab-page").firstMatch
  }

  /// The rows' labels and values, top to bottom.
  func rows(of page: XCUIElement) -> [(label: String, value: String)] {
    page.staticTexts.allElementsBoundByIndex.map { ($0.label, $0.value as? String ?? "") }
  }

  func waitForNewTabPage(_ shown: Bool, in root: XCUIElement, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.newTabPage(in: root).exists == shown }
  }

  /// A session on the window's new tab page.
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

  /// A page visited many times gets no tile or link on the new tab page,
  /// which keeps its title (task 1.3).
  func testNoMostVisitedSites() async throws {
    let (browser, tab) = try await startWithPage("index.html?visited")
    defer { tab.close() }
    for index in 0..<6 {
      try await tab.navigate(to: url(index.isMultiple(of: 2) ? "index.html?visited" : "counter.html?visited"))
    }
    _ = try await openWindow(browser)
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
    XCTAssertEqual(title, "New Tab")
    // The card's own colour, in Light or Dark Mode, whatever the theme.
    let background =
      try await page.evaluate("getComputedStyle(document.documentElement).backgroundColor") as? String
    XCTAssertTrue(
      ["rgb(255, 255, 255)", "rgb(30, 30, 30)"].contains(background ?? ""),
      "The new tab page's background is \(background ?? "none"), not the card's")
  }

  /// A new window shows the logo and the four rows, behind the command bar
  /// and with it closed (task 2.7).
  func testANewWindowShowsTheShortcuts() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let window = try await openWindow(browser)
    let shown = await waitForNewTabPage(true, in: window)
    try require(shown, "The new window shows no new tab page view")
    let page = newTabPage(in: window)
    XCTAssertEqual(rows(of: page).map(\.label), Self.labels)
    XCTAssertEqual(rows(of: page).map(\.value), Self.keys)
    XCTAssertEqual(page.images.count, 0, "The logo is an accessibility element")
    // A window opened beside another tab of its Space doesn't open the
    // command bar by itself (command-bar spec): Cmd+L opens it.
    _ = try openCommandBar(browser, in: window)
    XCTAssertTrue(newTabPage(in: window).exists, "The new tab page view went behind the command bar")
    XCTAssertEqual(rows(of: newTabPage(in: window)).map(\.label), Self.labels)
    browser.ui.typeKey(.escape, modifierFlags: [])
    let closed = await Harness.wait(for: 10) { !browser.element("clair.commandBarField", in: window).exists }
    try require(closed, "Esc didn't close the command bar")
    XCTAssertTrue(newTabPage(in: window).exists, "The new tab page view went with the command bar")
    XCTAssertEqual(rows(of: newTabPage(in: window)).map(\.label), Self.labels)
  }

  /// Choosing a page removes the view; going back brings it back (task 2.7).
  func testChoosingAPageAndGoingBack() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let window = try await openWindow(browser)
    let shown = await waitForNewTabPage(true, in: window)
    try require(shown, "The new window shows no new tab page view")
    let field = try openCommandBar(browser, in: window)
    field.typeKey("a", modifierFlags: .command)
    field.typeText(url("index.html?chosen") + "\n")
    let gone = await waitForNewTabPage(false, in: window)
    XCTAssertTrue(gone, "The new tab page view stayed over the chosen page")
    let loaded = await Harness.wait(for: 15) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?chosen") }
    }
    try require(loaded, "The chosen page didn't open")
    browser.ui.typeKey("[", modifierFlags: .command)
    let back = await waitForNewTabPage(true, in: window)
    XCTAssertTrue(back, "Going back didn't bring the new tab page view back")
  }

  /// View › Add Split View shows the view in the trailing pane only (task
  /// 2.7).
  func testAddSplitViewShowsItInTheTrailingPane() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    try browser.chooseViewItem("Add Split View")
    let split = await Harness.wait(for: 15) {
      browser.element("clair.pane.0").exists && browser.element("clair.pane.1").exists
    }
    try require(split, "Add Split View made no two panes")
    let trailing = await waitForNewTabPage(true, in: browser.element("clair.pane.1"))
    XCTAssertTrue(trailing, "The trailing pane shows no new tab page view")
    XCTAssertFalse(
      newTabPage(in: browser.element("clair.pane.0")).exists, "The leading pane, on a visited page, shows the view")
  }

  /// An incognito window keeps Chromium's own new tab page (task 2.7).
  func testAnIncognitoWindowDoesntShowIt() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let window = try await openWindow(browser, incognito: true)
    let loaded = await Harness.wait(for: 30) {
      try await browser.pageTargets().count >= 2
    }
    try require(loaded, "The incognito window has no page")
    let appeared = await waitForNewTabPage(true, in: window, seconds: 3)
    XCTAssertFalse(appeared, "The incognito window shows the new tab page view")
  }
}
