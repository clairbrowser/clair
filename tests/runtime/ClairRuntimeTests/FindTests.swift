// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import XCTest

/// Find in page, from the keyboard (browser-window spec, "Find in page";
/// migrate-window-to-appkit task 6.4). find.html holds "clair" three times.
@MainActor
final class FindTests: NativeWindowTestCase {
  private func field(_ browser: Browser) -> XCUIElement { browser.element("clair.findField") }

  /// What the field holds, and its result, such as "1 of 3".
  private func text(_ browser: Browser) -> String { field(browser).value as? String ?? "" }
  private func result(_ browser: Browser) -> String { browser.element("clair.findResult").value as? String ?? "" }

  /// Waits for the result to read `expected`.
  private func waitForResult(_ browser: Browser, _ expected: String) async -> Bool {
    await Harness.wait(for: 15) { self.result(browser) == expected }
  }

  /// Opens find with Cmd+F, and types `text` where the keyboard is.
  private func find(_ text: String, in browser: Browser) throws {
    browser.ui.typeKey("f", modifierFlags: .command)
    try require(field(browser).waitForExistence(timeout: 10), "Cmd+F didn't open the find field")
    browser.ui.typeText(text)
  }

  /// Typing finds and counts the matches, and Return and Shift+Return step
  /// through them. Cmd+F with the field open and the keyboard in the page
  /// puts the keyboard back in the field with its text selected, so typing
  /// replaces it (browser-window spec, "Cmd+F with the field open"). And Esc
  /// closes the field and gives the page the keyboard.
  ///
  /// A runtime test for the keyboard crossing between ClairUI's field and
  /// the page, and for Chromium's find.
  func testFindingStepsThroughMatchesAndCloses() async throws {
    let (browser, tab) = try await startWithPage("find.html")
    defer { tab.close() }
    try find("clair", in: browser)
    let counted = await waitForResult(browser, "1 of 3")
    try require(counted, "Typing clair didn't count three matches: \(result(browser))")
    XCTAssertEqual(text(browser), "clair", "The field doesn't hold what was typed")

    browser.ui.typeKey(.return, modifierFlags: [])
    let next = await waitForResult(browser, "2 of 3")
    XCTAssertTrue(next, "Return didn't go to the next match: \(result(browser))")
    browser.ui.typeKey(.return, modifierFlags: .shift)
    let previous = await waitForResult(browser, "1 of 3")
    XCTAssertTrue(previous, "Shift+Return didn't go back to the previous match: \(result(browser))")

    // Cmd+F with the field open and the keyboard in the page.
    browser.cardPoint(0.5, 0.8).click()
    let clicked = await Harness.wait(for: 10) { try await tab.evaluate("document.hasFocus()") as? Bool == true }
    try require(clicked, "A click in the page didn't give it the keyboard")
    XCTAssertTrue(field(browser).exists, "A click in the page closed the find field")
    browser.ui.typeKey("f", modifierFlags: .command)
    browser.ui.typeText("two")
    let replaced = await Harness.wait(for: 10) { self.text(browser) == "two" }
    XCTAssertTrue(replaced, "Typing after Cmd+F didn't replace the field's text: \(text(browser))")
    let found = await waitForResult(browser, "1 of 1")
    XCTAssertTrue(found, "The replaced text wasn't found: \(result(browser))")

    browser.ui.typeText("x")
    let none = await waitForResult(browser, "0 of 0")
    XCTAssertTrue(none, "A text the page doesn't hold didn't count none: \(result(browser))")

    browser.ui.typeKey(.escape, modifierFlags: [])
    let closed = await Harness.wait(for: 10) { !self.field(browser).exists }
    XCTAssertTrue(closed, "Esc didn't close the find field")
    let pageHasKeyboard = await Harness.wait(for: 10) { try await tab.evaluate("document.hasFocus()") as? Bool == true }
    XCTAssertTrue(pageHasKeyboard, "Closing find didn't give the page the keyboard")
  }

  /// Selects the first "clair" in the page with a double-click, as a person
  /// does: Chromium reads the page's selection from its view, which a script's
  /// selection doesn't always reach.
  private func selectFirstWord(in browser: Browser, _ tab: DevToolsSession) async throws {
    _ = try await tab.evaluate("scrollTo(0, 0)")
    let box =
      try await tab.evaluate(
        """
        (() => { const text = document.querySelector("p").firstChild; const range = document.createRange();
        range.setStart(text, 0); range.setEnd(text, 5); const r = range.getBoundingClientRect();
        return [r.left + r.width / 2, r.top + r.height / 2]; })()
        """) as? [Double] ?? []
    try require(box.count == 2, "The page has no first word")
    let page = browser.nativeWindow.webViews.firstMatch
    try require(page.exists, "The window shows no page")
    page.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: box[0], dy: box[1])).doubleClick()
    let selected = await Harness.wait(for: 10) {
      try await tab.evaluate("getSelection().toString()") as? String == "clair"
    }
    try require(selected, "A double-click didn't select the page's first word")
  }

  /// Cmd+F with a word selected in the page shows it in the field, all
  /// selected, with its count, without scrolling the page: with find closed,
  /// and with it open after the user emptied it (browser-window spec, "Find
  /// takes text from the page and the system"; migrate-window-to-appkit 7.5).
  ///
  /// Then, with find open in two tabs, a tab left with the keyboard in its
  /// page gets it back there, and one left with the keyboard in find gets it
  /// back in find (browser-window spec, "Find keeps the keyboard's place
  /// across tabs"; migrate-window-to-appkit 7.5).
  ///
  /// A runtime test for the keyboard crossing between ClairUI's field and
  /// the page, and for the selection Chromium reads from the page's view.
  func testCmdFTakesThePagesSelectionAndTabsKeepTheKeyboardsPlace() async throws {
    let (browser, first) = try await startWithPage("find.html")
    defer { first.close() }
    // A previous search, which find would otherwise open with.
    try find("three", in: browser)
    let counted = await waitForResult(browser, "1 of 1")
    try require(counted, "Typing three didn't count one match: \(result(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
    try require(await Harness.wait(for: 10) { !self.field(browser).exists }, "Esc didn't close the find field")

    try await selectFirstWord(in: browser, first)
    browser.ui.typeKey("f", modifierFlags: .command)
    try require(field(browser).waitForExistence(timeout: 10), "Cmd+F didn't open the find field")
    let shown = await Harness.wait(for: 10) { self.text(browser) == "clair" }
    XCTAssertTrue(shown, "Cmd+F didn't show the page's selection: \(text(browser))")
    let selectionCounted = await waitForResult(browser, "1 of 3")
    XCTAssertTrue(selectionCounted, "The selection's matches weren't counted: \(result(browser))")
    let scrolled = try await first.evaluate("scrollY") as? Double
    XCTAssertEqual(scrolled, 0, "Cmd+F scrolled the page")
    // All selected: typing replaces it.
    browser.ui.typeText("t")
    let replaced = await Harness.wait(for: 10) { self.text(browser) == "t" }
    XCTAssertTrue(replaced, "The selection wasn't all selected in the field: \(text(browser))")

    // Emptied, then Cmd+F with the word selected again.
    browser.ui.typeKey(.delete, modifierFlags: [])
    try require(await Harness.wait(for: 10) { self.text(browser).isEmpty }, "Delete didn't empty the field")
    try await selectFirstWord(in: browser, first)
    browser.ui.typeKey("f", modifierFlags: .command)
    let shownAgain = await Harness.wait(for: 10) { self.text(browser) == "clair" }
    XCTAssertTrue(shownAgain, "Cmd+F on an emptied field didn't show the selection: \(text(browser))")
    let countedAgain = await waitForResult(browser, "1 of 3")
    XCTAssertTrue(countedAgain, "The selection's matches weren't counted again: \(result(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
    try require(
      await Harness.wait(for: 10) { !self.field(browser).exists }, "Esc didn't close the find field before the tabs")

    // Find open in two tabs. The first opens on whatever it held, selected
    // or not: Cmd+A, so that typing replaces it.
    _ = try await first.evaluate("document.title = 'Find first'")
    browser.ui.typeKey("f", modifierFlags: .command)
    try require(field(browser).waitForExistence(timeout: 10), "Cmd+F didn't open the find field in the first tab")
    browser.ui.typeKey("a", modifierFlags: .command)
    browser.ui.typeText("clair")
    try require(
      await waitForResult(browser, "1 of 3"), "Typing clair in the first tab didn't count three: \(result(browser))")
    browser.cardPoint(0.5, 0.8).click()
    let firstHasKeyboard = await Harness.wait(for: 10) {
      try await first.evaluate("document.hasFocus()") as? Bool == true
    }
    try require(firstHasKeyboard, "A click in the page didn't give it the keyboard")

    let second = try await browser.open(url("find.html"))
    defer { second.close() }
    _ = try await second.evaluate("document.title = 'Find second'")
    let listed = await browser.waitForTabs { $0.contains("Find first") && $0.contains("Find second") }
    try require(listed, "The sidebar doesn't list both tabs: \(browser.tabTitles)")
    try require(await browser.waitForActiveRow("Find second"), "The second tab isn't active")
    try find("clair", in: browser)
    try require(await waitForResult(browser, "1 of 3"), "Find didn't open in the second tab: \(result(browser))")

    /// Clicks `title`'s row, and waits for its page to show.
    func show(_ title: String, _ tab: DevToolsSession) async throws {
      try XCTUnwrap(browser.tabRow(title), "The sidebar has no row \(title)").click()
      let shown = await Harness.wait(for: 15) {
        try await tab.evaluate("document.visibilityState") as? String == "visible"
      }
      try require(shown, "A click on \(title)'s row didn't show it")
    }

    // Back to the first tab, left with the keyboard in its page.
    try await show("Find first", first)
    try require(field(browser).waitForExistence(timeout: 10), "The first tab's find field doesn't show")
    let pageKept = await Harness.wait(for: 10) {
      try await first.evaluate("document.hasFocus()") as? Bool == true
    }
    XCTAssertTrue(pageKept, "Switching back didn't leave the keyboard in the page")
    let before = text(browser)
    browser.ui.typeText("z")
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertEqual(text(browser), before, "Typing after switching back changed the find field")

    // Now left with the keyboard in find: it's there again after a switch.
    browser.ui.typeKey("f", modifierFlags: .command)
    let fieldHasKeyboard = await Harness.wait(for: 10) {
      try await first.evaluate("document.hasFocus()") as? Bool == false
    }
    try require(fieldHasKeyboard, "Cmd+F didn't give the field the keyboard")
    try await show("Find second", second)
    try await show("Find first", first)
    browser.ui.typeText("three")
    let typed = await Harness.wait(for: 10) { self.text(browser) == "three" }
    XCTAssertTrue(typed, "Switching back didn't leave the keyboard in find: \(text(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
  }
}
