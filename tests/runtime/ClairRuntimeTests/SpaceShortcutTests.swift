// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Harness {
  static let spaceShortcutKey = "ClairSpaceShortcutModifier"

  /// Settings › General's "Shortcut for Spaces", as stored, or nil when
  /// nothing is.
  static func spaceShortcut() throws -> String? {
    let result = try run("/usr/bin/defaults", ["read", bundleID, spaceShortcutKey])
    return result.status == 0 ? result.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
  }

  /// Stores a value before Clair starts.
  static func setSpaceShortcut(_ value: String) throws {
    let result = try run("/usr/bin/defaults", ["write", bundleID, spaceShortcutKey, "-string", value])
    try require(result.status == 0, "Couldn't set \(spaceShortcutKey): \(result.output)")
  }
}

/// The Spaces' and the tabs' number shortcuts, and Copy URL's Shift+Cmd+C, on a
/// page that takes those keys for itself and keeps what it gets.
@MainActor
final class SpaceShortcutTests: NativeWindowTestCase {
  static let controlChoice = "Control (⌃1–9)"
  static let commandChoice = "Command (⌘1–9)"

  func keysPage(_ name: String) -> String { url("keys.html?\(name)") }

  /// The keys the page got, in order.
  func keys(_ tab: DevToolsSession) async throws -> [String] {
    let joined = try await tab.evaluate("window.keys.join(',')") as? String ?? ""
    return joined.isEmpty ? [] : joined.components(separatedBy: ",")
  }

  func waitForKey(_ key: String, in tab: DevToolsSession) async -> Bool {
    await Harness.wait(for: 10) { try await self.keys(tab).contains(key) }
  }

  /// Opens Settings on General and returns its window and the Shortcut for
  /// Spaces menu.
  func openShortcutSetting(_ browser: Browser) throws -> (XCUIElement, XCUIElement) {
    browser.ui.typeKey(",", modifierFlags: .command)
    let general = browser.ui.windows["General"]
    try require(general.appears(within: 15), "Settings didn't open on General")
    let picker = general.popUpButtons.matching(identifier: "clair.spaceShortcutPicker").firstMatch
    try require(picker.appears(within: 10), "General has no Shortcut for Spaces menu")
    return (general, picker)
  }

  /// Makes the row named `title` the active one, with the keyboard in its
  /// page.
  func show(_ title: String, in browser: Browser) async throws {
    browser.tabRow(title)?.click()
    let active = await browser.waitForActiveRow(title)
    try require(active, "\(title) isn't active: \(browser.activeRow ?? "none")")
    browser.cardPoint(0.5, 0.5).click()
  }

  /// By default Ctrl with a number shows a Space and Cmd with a number
  /// selects a row, both before the page can take the key, while a number
  /// with nothing to act on is the page's. Choosing Cmd for the Spaces in
  /// Settings swaps the two at once, and is kept across a relaunch.
  func testNumberShortcutsFollowTheSettingAndComeBeforeThePage() async throws {
    executionTimeAllowance = 300
    let (browser, home) = try await startWithPage("keys.html?home")
    defer { home.close() }
    try await createSpace("Work", in: browser, fromPlusMenu: true)
    let x = try await browser.open(keysPage("x"))
    let y = try await browser.open(keysPage("y"))
    let z = try await browser.open(keysPage("z"))
    defer {
      x.close()
      y.close()
      z.close()
    }
    let three = await browser.waitForTabs { $0 == ["Keys z", "Keys y", "Keys x"] }
    try require(three, "Work doesn't list its three tabs: \(browser.tabTitles)")

    // spaces, "A page that uses the Spaces' key" and "The default".
    try await show("Keys z", in: browser)
    browser.ui.typeKey("1", modifierFlags: .control)
    var shown = await browser.waitForSpace("Home")
    XCTAssertTrue(shown, "Ctrl+1 on a page that takes it didn't show the first Space")
    browser.ui.typeKey("2", modifierFlags: .control)
    shown = await browser.waitForSpace("Work")
    XCTAssertTrue(shown, "Ctrl+2 didn't show the second Space")
    var got = try await keys(z)
    XCTAssertEqual(got, [], "The page got a Space's key")

    // "A page that uses the tabs' key".
    try await show("Keys z", in: browser)
    browser.ui.typeKey("2", modifierFlags: .command)
    var active = await browser.waitForActiveRow("Keys y")
    XCTAssertTrue(active, "Cmd+2 on a page that takes it didn't select the second row")
    got = try await keys(z)
    XCTAssertEqual(got, [], "The page got a tab's key")

    // browser-window, "A page that uses the shortcut".
    try await show("Keys z", in: browser)
    NSPasteboard.general.clearContents()
    browser.ui.typeKey("c", modifierFlags: [.command, .shift])
    let copied = await Harness.wait(for: 5) { NSPasteboard.general.string(forType: .string) == self.keysPage("z") }
    XCTAssertTrue(copied, "Shift+Cmd+C on a page that takes it didn't copy the page's URL")
    got = try await keys(z)
    XCTAssertEqual(got, [], "The page got Copy URL's key")

    // "A number past the last Space" and "A number past the last row".
    try await show("Keys y", in: browser)
    browser.ui.typeKey("5", modifierFlags: .control)
    var arrived = await waitForKey("ctrl+5", in: y)
    XCTAssertTrue(arrived, "Ctrl+5 with two Spaces didn't reach the page")
    browser.ui.typeKey("5", modifierFlags: .command)
    arrived = await waitForKey("meta+5", in: y)
    XCTAssertTrue(arrived, "Cmd+5 with three rows didn't reach the page")
    XCTAssertEqual(browser.spaceName, "Work", "A number without a Space changed the Space")
    XCTAssertEqual(browser.activeRow, "Keys y", "A number without a row changed the active tab")

    // "The last tab".
    browser.ui.typeKey("9", modifierFlags: .command)
    active = await browser.waitForActiveRow("Keys x")
    XCTAssertTrue(active, "Cmd+9 didn't select the last row")
    got = try await keys(y)
    XCTAssertEqual(got, ["ctrl+5", "meta+5"], "The page got the last tab's key")

    // settings-window, "Shortcut for Spaces row", "… subtitle" and
    // "… preference".
    var (general, picker) = try openShortcutSetting(browser)
    XCTAssertEqual(picker.value as? String, Self.controlChoice, "The menu doesn't show Ctrl by default")
    XCTAssertTrue(
      picker.label.contains("Shortcut for Spaces") || general.staticTexts["Shortcut for Spaces"].exists,
      "The row isn't labelled Shortcut for Spaces")
    XCTAssertTrue(
      general.staticTexts["Tabs use \(Self.commandChoice)"].exists, "The subtitle doesn't name the tabs' Cmd keys")
    let location = general.descendants(matching: .any).matching(identifier: "clair.locationBar").firstMatch
    let autoClose = general.popUpButtons.matching(identifier: "clair.autoCloseTabsPicker").firstMatch
    XCTAssertGreaterThan(picker.frame.minY, location.frame.maxY, "The menu isn't below the first card")
    XCTAssertLessThan(picker.frame.maxY, autoClose.frame.minY, "The menu isn't above Automatically close unpinned tabs")
    picker.click()
    try browser.choose(picker.menuItems[Self.commandChoice])
    let stored = await Harness.wait(for: 5) { try Harness.spaceShortcut() == "command" }
    XCTAssertTrue(stored, "Choosing the Cmd keys didn't store command")
    let subtitled = await Harness.wait(for: 5) { general.staticTexts["Tabs use \(Self.controlChoice)"].exists }
    XCTAssertTrue(subtitled, "The subtitle doesn't follow the choice")
    general.typeKey("w", modifierFlags: .command)

    // spaces, "Changing it while a window is open", "Cmd for Spaces" and
    // "Ctrl for tabs", each before the page.
    try await show("Keys x", in: browser)
    browser.ui.typeKey("1", modifierFlags: .command)
    shown = await browser.waitForSpace("Home")
    XCTAssertTrue(shown, "Cmd+1 didn't show the first Space once Cmd was chosen for Spaces")
    browser.ui.typeKey("2", modifierFlags: .command)
    shown = await browser.waitForSpace("Work")
    XCTAssertTrue(shown, "Cmd+2 didn't show the second Space once Cmd was chosen for Spaces")
    XCTAssertEqual(browser.activeRow, "Keys x", "Cmd+2 selected a row with Cmd chosen for Spaces")
    try await show("Keys x", in: browser)
    browser.ui.typeKey("1", modifierFlags: .control)
    active = await browser.waitForActiveRow("Keys z")
    XCTAssertTrue(active, "Ctrl+1 didn't select the first row once Cmd was chosen for Spaces")
    XCTAssertEqual(browser.spaceName, "Work", "Ctrl+1 changed the Space with Cmd chosen for Spaces")
    got = try await keys(x)
    XCTAssertEqual(got, [], "The page got a key after the change")

    // "Kept across launches".
    try await browser.quit()
    try await browser.start()
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
    (general, picker) = try openShortcutSetting(browser)
    XCTAssertEqual(picker.value as? String, Self.commandChoice, "The choice wasn't kept across a relaunch")
    general.typeKey("w", modifierFlags: .command)
  }

  /// A stored value that is neither choice means Ctrl, in Settings and for
  /// the keys; and in an incognito window, which has no Spaces, the Spaces'
  /// key is the page's.
  func testAValueThatIsNoChoiceAndAWindowWithoutSpaces() async throws {
    try Harness.setSpaceShortcut("option")
    let (browser, tab) = try await startWithPage("keys.html?regular")
    defer { tab.close() }
    try await createSpace("Work", in: browser)
    let (general, picker) = try openShortcutSetting(browser)
    XCTAssertEqual(picker.value as? String, Self.controlChoice, "A value that isn't a choice doesn't show as Ctrl")
    general.typeKey("w", modifierFlags: .command)
    browser.nativeWindow.click()
    browser.ui.typeKey("1", modifierFlags: .control)
    let shown = await browser.waitForSpace("Home")
    XCTAssertTrue(shown, "Ctrl+1 didn't show the first Space with a value that isn't a choice")

    // spaces, "A window without Spaces".
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let incognito = await Harness.wait(for: 30) { browser.nativeWindows.count == 2 }
    try require(incognito, "No incognito window opened")
    browser.ui.paste(keysPage("private"))
    browser.ui.typeText("\n")
    let opened = await browser.waitForTarget("keys.html?private")
    try require(opened, "The incognito window didn't open its page")
    let target = try await browser.target(endingWith: "keys.html?private")
    let page = try await browser.session(onTarget: try XCTUnwrap(target).id)
    defer { page.close() }
    let loaded = await Harness.wait(for: 15) { try await page.evaluate("document.title") as? String == "Keys private" }
    try require(loaded, "The incognito window's page didn't load")
    // The command bar hands the keyboard to the page as it closes, which can
    // be after the page has loaded.
    let focused = await Harness.wait(for: 10) { try await page.isFocused() }
    try require(focused, "The incognito window's page didn't take the keyboard")
    browser.ui.typeKey("2", modifierFlags: .control)
    let arrived = await waitForKey("ctrl+2", in: page)
    XCTAssertTrue(arrived, "Ctrl+2 in a window without Spaces didn't reach the page")

    // A regression: the key the incognito page left went on to the Spaces
    // menu, which AppKit then validated for that window and left its items
    // disabled. Back in a regular window, a Space's key matched no enabled
    // item and went to the page first.
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await Harness.wait(for: 30) { browser.nativeWindows.count == 1 }
    try require(closed, "The incognito window didn't close")
    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    XCTAssertTrue(work, "Ctrl+2 didn't show the second Space after an incognito window had the key")
    let got = try await keys(tab)
    XCTAssertEqual(got, [], "The page got a Space's key after an incognito window had it")
  }
}
