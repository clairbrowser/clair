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

  /// Typing finds and counts the matches, Return and Shift+Return step
  /// through them, and Esc closes the field and gives the page the keyboard.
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

    browser.ui.typeText("x")
    let none = await waitForResult(browser, "0 of 0")
    XCTAssertTrue(none, "A text the page doesn't hold didn't count none: \(result(browser))")

    browser.ui.typeKey(.escape, modifierFlags: [])
    let closed = await Harness.wait(for: 10) { !self.field(browser).exists }
    XCTAssertTrue(closed, "Esc didn't close the find field")
    let pageHasKeyboard = await Harness.wait(for: 10) { try await tab.evaluate("document.hasFocus()") as? Bool == true }
    XCTAssertTrue(pageHasKeyboard, "Closing find didn't give the page the keyboard")
  }

  /// Cmd+F with the field open and the keyboard in the page puts the keyboard
  /// back in the field with its text selected, so typing replaces it
  /// (browser-window spec, "Cmd+F with the field open").
  func testCmdFWithFindOpenTakesTheKeyboardFromThePage() async throws {
    let (browser, tab) = try await startWithPage("find.html")
    defer { tab.close() }
    try find("clair", in: browser)
    let counted = await waitForResult(browser, "1 of 3")
    try require(counted, "Typing clair didn't count three matches: \(result(browser))")

    browser.cardPoint(0.5, 0.8).click()
    let pageHasKeyboard = await Harness.wait(for: 10) { try await tab.evaluate("document.hasFocus()") as? Bool == true }
    try require(pageHasKeyboard, "A click in the page didn't give it the keyboard")
    XCTAssertTrue(field(browser).exists, "A click in the page closed the find field")

    browser.ui.typeKey("f", modifierFlags: .command)
    browser.ui.typeText("two")
    let replaced = await Harness.wait(for: 10) { self.text(browser) == "two" }
    XCTAssertTrue(replaced, "Typing after Cmd+F didn't replace the field's text: \(text(browser))")
    let found = await waitForResult(browser, "1 of 1")
    XCTAssertTrue(found, "The replaced text wasn't found: \(result(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
  }
}
