// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// Clair's wording that the engine shows or stores comes from ClairUI's
/// string catalog (close-localization-gaps D1, D2, D5).
final class EngineTextTests: NativeWindowTestCase {
  /// No translation ships, so English can't tell the catalog's text from the
  /// engine's own. With doubled strings every catalog lookup reads twice, and
  /// the engine's English would still read once.
  func testTheEnginesTextComesFromTheCatalog() async throws {
    try Harness.setDoubledStrings()
    let (browser, _) = try await startWithPage()

    // The first Space of a new installation, named when its store is made.
    let named = await browser.waitForSpace("Home Home", seconds: 30)
    XCTAssertTrue(named, "The first Space is named \"\(browser.spaceName)\", which isn't the catalog's doubled \"Home\"")

    // Chromium's Bookmarks menu, whose first item the engine titles.
    browser.ui.activate()
    let menu = browser.ui.menuBars.menuBarItems.matching(NSPredicate(format: "title BEGINSWITH 'Bookmarks'")).firstMatch
    try require(menu.waitForExistence(timeout: 30), "The menu bar has no Bookmarks menu")
    menu.click()
    defer { browser.ui.typeKey(.escape, modifierFlags: []) }
    let opened = menu.menus.firstMatch
    try require(opened.waitForExistence(timeout: 5), "The Bookmarks menu didn't open")
    let first = try opened.snapshot().children.first { $0.elementType == .menuItem }?.title ?? ""
    XCTAssertEqual(first, "Bookmark This Page… Bookmark This Page…", "The Bookmarks menu's first item isn't the catalog's doubled title")
  }
}
