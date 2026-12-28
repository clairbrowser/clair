// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import XCTest

/// The protected media message (protected-media spec). A runtime test because
/// a real page's address, a click and the keyboard cross between the page and
/// `ClairUI`'s popover: the click that closes the balloon has to reach the
/// page, and the keyboard go back to it. And because only the engine says that
/// a page asked for Widevine, just after a click, and whether it plays. The
/// unit tests cover every service, each place the balloon hangs from, what
/// becomes of a page's attempt, and Open in Safari, which this doesn't press:
/// it would open Safari on the test machine.
@MainActor
final class ProtectedMediaTests: NativeWindowTestCase {
  private static let service = "Clair runtime test page"
  private static let other = "Clair link page"
  private static let unlisted = "Clair protected media page"

  /// The suite's server under a name that isn't a known service's.
  private func otherURL(_ page: String) -> String {
    url(page).replacingOccurrences(of: "//localhost", with: "//127.0.0.1")
  }

  /// One launch walks the message through a tab's life: arriving, moving on
  /// and coming back, a tab in the background, the switch, a page of no known
  /// service that asks for Widevine, and a window with no button to hang it
  /// from.
  func testTheMessageOnAKnownService() async throws {
    let browser = try await startBrowser(environment: ["CLAIR_TEST_PROTECTED_MEDIA_SITES": "localhost"])
    let tab = try await browser.open(otherURL("link.html"))
    defer { tab.close() }
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    let balloon = browser.ui.descendants(matching: .any).matching(identifier: "clair.protectedMedia").firstMatch
    func arrive(_ step: String) async throws {
      try await tab.navigate(to: otherURL("link.html"))
      let left = await browser.waitForTabs { $0.contains(Self.other) }
      try require(left, "\(step): the tab didn't leave the service")
      try await tab.navigate(to: url("index.html"))
      let arrived = await browser.waitForTabs { $0.contains(Self.service) }
      try require(arrived, "\(step): the tab didn't arrive")
    }

    /// Chromium drops the clicks and keys a page gets before its first paint.
    func waitForPaint(_ step: String, asUser: Bool = true) async {
      let painted = await Harness.wait(for: 15) {
        try await tab.evaluate("performance.getEntriesByType('paint').length > 0", asUser: asUser) as? Bool == true
      }
      XCTAssertTrue(painted, "\(step): the page didn't paint")
    }
    let page = browser.card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))

    try await arrive("Arriving")
    XCTAssertTrue(balloon.waitForExistence(timeout: 10), "Arriving at the service shows no balloon")

    browser.ui.typeKey(.escape, modifierFlags: [])
    var closed = await Harness.wait(for: 10) { !balloon.exists }
    XCTAssertTrue(closed, "Esc left the balloon")

    // Not again within the service, whose next page's title shows first.
    try await tab.navigate(to: url("link.html"))
    let moved = await browser.waitForTabs { $0.contains(Self.other) }
    try require(moved, "The tab didn't move within the service")
    XCTAssertFalse(balloon.exists, "Moving within the service shows the balloon again")

    // Again after leaving.
    try await arrive("Coming back")
    try require(balloon.waitForExistence(timeout: 10), "Coming back to the service shows no balloon")
    browser.ui.descendants(matching: .any).matching(identifier: "clair.copyProtectedMediaLink").firstMatch.click()
    XCTAssertTrue(browser.element("clair.copiedURL").waitForExistence(timeout: 5), "Copy Link shows no notice")
    XCTAssertEqual(NSPasteboard.general.string(forType: .string), url("index.html"), "Copy Link copied something else")
    closed = await Harness.wait(for: 5) { !balloon.exists }
    XCTAssertTrue(closed, "Copy Link left the balloon")

    // A tab that arrives in the background, once it's selected.
    let session = try await browser.browserSession()
    defer { session.close() }
    try await session.send("Target.createTarget", ["url": url("link.html"), "background": true])
    let listed = await browser.waitForTabs { $0.contains(Self.other) && $0.contains(Self.service) }
    try require(listed, "The background tab isn't listed: \(browser.tabTitles)")
    XCTAssertFalse(balloon.exists, "A tab in the background shows the balloon")
    try XCTUnwrap(browser.tabRows.first { $0.label == Self.other }).click()
    XCTAssertTrue(balloon.waitForExistence(timeout: 10), "Selecting the background tab shows no balloon")

    // Its button's click opens the Site Control Center in its place, whose
    // switch turns the message off for the site.
    try XCTUnwrap(browser.tabRows.first { $0.label == Self.service }).click()
    closed = await Harness.wait(for: 10) { !balloon.exists }
    XCTAssertTrue(closed, "Selecting another tab left the balloon")
    try await arrive("The Site Control Center")
    try require(balloon.waitForExistence(timeout: 10), "The balloon to click past didn't show")
    let toggle = browser.ui.descendants(matching: .any).matching(identifier: "clair.suggestSafari").firstMatch
    browser.element("clair.siteControls", in: browser.element("clair.toolbar")).click()
    try require(toggle.waitForExistence(timeout: 10), "The Site Control Center has no switch for the site")
    // Plain HTTP from this Mac, which only the engine tells from a page that
    // failed to load: both have Chromium's neutral level.
    XCTAssertEqual(browser.ui.buttons["clair.siteInfo"].label, "Secure", "The pill doesn't call this Mac's page secure")
    closed = await Harness.wait(for: 5) { !balloon.exists }
    XCTAssertTrue(closed, "The balloon shows with the Site Control Center")
    toggle.click()
    XCTAssertEqual(PeekTests.isOn(toggle), false, "The switch didn't turn off")
    browser.ui.typeKey(.escape, modifierFlags: [])
    try await arrive("Turned off")
    XCTAssertFalse(balloon.exists, "The message shows where it's turned off")

    browser.element("clair.siteControls", in: browser.element("clair.toolbar")).click()
    try require(toggle.waitForExistence(timeout: 10), "The Site Control Center lost its switch")
    toggle.click()
    browser.ui.typeKey(.escape, modifierFlags: [])

    // A click on the page closes it, and is the page's too. This and the next
    // need the page painted. They come late, as the development Mac sometimes
    // doesn't paint a launch's first pages, with any build.
    try await arrive("Clicking away")
    XCTAssertTrue(balloon.waitForExistence(timeout: 10), "The balloon to click away didn't show")
    await waitForPaint("Clicking away")
    _ = try await tab.evaluate("window.presses = 0; addEventListener('mousedown', () => presses++); true")
    page.click()
    closed = await Harness.wait(for: 10) { !balloon.exists }
    XCTAssertTrue(closed, "A click on the page left the balloon")
    let pressed = await Harness.wait(for: 5) { try await tab.evaluate("presses") as? Int == 1 }
    XCTAssertTrue(pressed, "The click that closed the balloon didn't reach the page")

    // Esc closes it, and the page, whose view is new since the balloon opened,
    // has the keyboard.
    try await arrive("Typing")
    XCTAssertTrue(balloon.waitForExistence(timeout: 10), "The balloon to close with Esc didn't show")
    await waitForPaint("Typing")
    _ = try await tab.evaluate("window.keys = ''; addEventListener('keydown', (e) => keys += e.key); true")
    browser.ui.typeKey(.escape, modifierFlags: [])
    closed = await Harness.wait(for: 10) { !balloon.exists }
    XCTAssertTrue(closed, "Esc left the balloon the second time")
    browser.ui.typeKey("k", modifierFlags: [])
    let typed = await Harness.wait(for: 5) { try await tab.evaluate("keys") as? String == "k" }
    XCTAssertTrue(typed, "After Esc, the page doesn't have the keyboard")

    // A page that is no known service's, on a click: a real one alone, as each
    // evaluation as the user would count as another. Nothing for one that plays
    // something else once refused, a video without sound.
    func openUnlisted(_ query: String, _ step: String) async throws {
      try await tab.navigate(to: otherURL("protected-media.html" + query), asUser: false)
      let opened = await browser.waitForTabs { $0.contains(Self.unlisted) }
      try require(opened, "\(step): the page didn't open")
      await waitForPaint(step, asUser: false)
    }
    /// Until the page's own clock is past the 5 seconds a request has.
    func waitOut(_ expression: String, _ step: String) async throws {
      let passed = await Harness.wait(for: 20) {
        try await tab.evaluate(expression + " > 5500", asUser: false) as? Bool == true
      }
      try require(passed, "\(step): \(expression) stands still")
    }
    try await openUnlisted("?plays", "Playing anyway")
    page.click()
    try await waitOut("video.currentTime * 1000", "Playing anyway")
    XCTAssertFalse(balloon.exists, "The message shows on a page that plays")

    // Nor for one that asks as it loads. A click there asks again, and nothing
    // plays: the balloon.
    try await openUnlisted("?load", "Asking as it loads")
    try await waitOut("performance.now()", "Asking as it loads")
    XCTAssertFalse(balloon.exists, "The message shows on a page that asked as it loaded")
    page.click()
    XCTAssertTrue(balloon.waitForExistence(timeout: 15), "No balloon on a page that couldn't play")
    browser.ui.typeKey(.escape, modifierFlags: [])
    closed = await Harness.wait(for: 10) { !balloon.exists }
    XCTAssertTrue(closed, "Esc left the balloon on a page that couldn't play")

    // Asking again shows nothing, neither the balloon nor, with the toolbar and
    // the sidebar hidden meanwhile, the corner's notice.
    page.click()
    let notice = browser.element("clair.protectedMediaNotice")
    let view = browser.ui.menuBars.menuBarItems["View"]
    view.click()
    view.menuItems["Hide Toolbar"].click()
    browser.ui.typeKey("s", modifierFlags: .command)
    let hidden = await Harness.wait(for: 10) { !browser.isSidebarInWindow }
    try require(hidden, "Cmd+S left the sidebar")
    try await waitOut("performance.now() - asked", "Asking again")
    XCTAssertFalse(balloon.exists || notice.exists, "Asking again shows the message again")
    let answers = try await tab.evaluate("answers.join()", asUser: false) as? String
    XCTAssertEqual(
      answers, "NotSupportedError,NotSupportedError,NotSupportedError", "The page got another answer than Chromium's")

    // With them hidden, a known service has the notice.
    try await tab.navigate(to: otherURL("link.html"))
    try await tab.navigate(to: url("index.html"))
    XCTAssertTrue(notice.waitForExistence(timeout: 5), "With no button to hang from, no notice shows")
    XCTAssertFalse(balloon.exists, "The balloon shows with no button to hang from")
  }
}
