// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import XCTest

/// Capture Full Page (page-capture spec). A runtime test because the engine
/// scrolls through a real page and makes the picture, in a process of its own
/// that an update of Chromium could take away. The unit tests cover the menu
/// item, the buttons, the file's name, the cover over the page and the save
/// dialog.
@MainActor
final class PageCaptureTests: NativeWindowTestCase {
  private static let previewID = "com.apple.Preview"

  /// The pictures in Clair's temporary folder: the user's, or the folder in it
  /// that XCUITest gives the apps it launches.
  private func pictures() -> Set<URL> {
    let files = FileManager.default
    func contents(_ folder: URL) -> [URL] {
      (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
    return Set(
      ["", "com.apple.testmanagerd/"].flatMap { place in
        contents(files.temporaryDirectory.appending(path: place + "Clair Captures")).flatMap(contents)
      })
  }

  /// One capture from the middle of a tall page: the whole page, with its
  /// fixed header at the top alone, a heading that sticks at its own place, an
  /// image that loads on scroll, a canvas and a frame of another site, open in
  /// Preview; and the page back where it was, with nothing typed or pasted into
  /// it meanwhile. Then a PDF, which can't be captured.
  func testCapturingATallPageFromItsMiddle() async throws {
    let ranBefore = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.previewID).isEmpty
    let before = pictures()
    defer {
      for picture in pictures().subtracting(before) {
        try? FileManager.default.removeItem(at: picture.deletingLastPathComponent())
      }
      if !ranBefore {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.previewID).forEach { $0.forceTerminate() }
      }
    }
    // As on a Mac with a trackpad: the page's scroll bar lies over it, and
    // mustn't be in the picture. The suite deletes Clair's preferences.
    try Harness.run("/usr/bin/defaults", ["write", Harness.bundleID, "AppleShowScrollBars", "WhenScrolling"])
    let browser = try await startBrowser()
    let tab = try await browser.open(url("capture.html"))
    defer { tab.close() }
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    let listed = await browser.waitForTabs { $0.contains("Clair capture page") }
    try require(listed, "The page's tab isn't listed")
    _ = try await tab.evaluate("window.resizes = 0; addEventListener('resize', () => resizes++); scrollTo(0, 3000); true")
    let loaded = try await tab.evaluate("document.getElementById('lazy').naturalWidth > 0") as? Bool
    XCTAssertEqual(loaded, false, "The image loaded before the capture, so it proves nothing")
    let hasWebGL = try await tab.evaluate("gl !== null") as? Bool == true
    let sizes = try await tab.evaluate("[document.documentElement.clientWidth, devicePixelRatio]") as? [Int]
    let (width, scale) = (try XCTUnwrap(sizes)[0], try XCTUnwrap(sizes)[1])

    let focused = await Harness.wait(for: 15) {
      try await tab.evaluate("document.hasFocus() && document.activeElement.id === 'field'") as? Bool == true
    }
    try require(focused, "The page's field doesn't have the keyboard, so typing during the capture proves nothing")

    let item = browser.clairMenuItem(titled: "Capture Full Page")
    browser.ui.menuBars.menuBarItems["File"].click()
    try require(item.waitForExistence(timeout: 5), "The File menu has no Capture Full Page")
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString("pasted", forType: .string)
    item.click()
    // While it runs: the field had the keyboard.
    browser.ui.typeKey("v", modifierFlags: .command)
    browser.ui.typeKey("x", modifierFlags: [])

    // Finished once ClairUI has marked it as a draft, so that Preview takes it
    // for a document that isn't saved.
    var made: URL?
    let finished = await Harness.wait(for: 30) {
      made = self.pictures().subtracting(before).first
      return made.map { getxattr($0.path, "com.apple.document.draft#PS", nil, 0, 0, 0) > 0 } ?? false
    }
    try require(finished, "No finished picture: \(made?.path ?? "none was started")")
    let file = try XCTUnwrap(made)
    XCTAssertTrue(file.lastPathComponent.hasPrefix("Clair capture page "), "It's called \(file.lastPathComponent)")
    let picture = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file)))
    XCTAssertEqual(picture.pixelsWide, width * scale, "The picture isn't as wide as the page")
    XCTAssertEqual(picture.pixelsHigh, 12000 * scale, "The picture isn't as tall as the page")
    XCTAssertEqual(picture.size.height, 12000, accuracy: 2, "The picture opens at another size than the page's")

    /// The colour at a point of the page, as red, green and blue, each on or
    /// off: the display's own colours may shade them.
    func color(_ x: Int, _ y: Int) throws -> [Bool] {
      let color = try XCTUnwrap(picture.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.sRGB))
      return [color.redComponent, color.greenComponent, color.blueComponent].map { $0 > 0.5 }
    }
    XCTAssertEqual(try color(300, 25), [true, false, false], "The fixed header isn't at the top")
    XCTAssertEqual(try color(300, 3025), [true, true, true], "The fixed header shows where the page was scrolled to")
    XCTAssertEqual(try color(100, 2100), [false, true, false], "The other site's frame is missing")
    if hasWebGL {
      XCTAssertEqual(try color(100, 2500), [false, true, true], "The WebGL canvas is missing")
    }
    XCTAssertEqual(try color(450, 2825), [false, false, false], "The sticky heading isn't at its section's start")
    XCTAssertEqual(try color(450, 3125), [true, true, true], "The sticky heading shows where the page was scrolled to")
    // Along the edge, over the header and below it, where a scroll bar would be.
    for y in stride(from: 6, to: 700, by: 8) where y < 46 || y > 54 {
      XCTAssertEqual(
        try color(width - 6, y), y < 50 ? [true, false, false] : [true, true, true],
        "Something, such as a scroll bar, shows at y \(y)")
    }
    XCTAssertEqual(try color(100, 10100), [true, false, true], "The image that loads on scroll is missing")
    XCTAssertEqual(try color(300, 11950), [false, false, true], "The page's bottom is missing")

    let returned = await Harness.wait(for: 10) { try await tab.evaluate("scrollY") as? Int == 3000 }
    XCTAssertTrue(returned, "The page isn't back where it was scrolled")
    let resizes = try await tab.evaluate("resizes") as? Int
    XCTAssertEqual(resizes, 0, "The page was resized for the capture")
    let typed = try await tab.evaluate("document.getElementById('field').value") as? String
    XCTAssertEqual(typed, "", "What was typed and pasted during the capture reached the page")
    // Its window, by the file's name. A virtual Mac's takes about 16 s.
    let window = XCUIApplication(bundleIdentifier: Self.previewID).windows[file.lastPathComponent]
    XCTAssertTrue(window.waitForExistence(timeout: 45), "Preview didn't open the picture")

    browser.ui.activate()
    browser.ui.typeKey("y", modifierFlags: [])
    let types = await Harness.wait(for: 10) {
      try await tab.evaluate("document.getElementById('field').value") as? String == "y"
    }
    XCTAssertTrue(types, "The field doesn't have the keyboard back after the capture")

    // A PDF, by its type: its viewer scrolls inside the page.
    try await tab.navigate(to: url("capture.pdf"))
    let shown = await browser.waitForTabs { $0.contains("capture.pdf") }
    try require(shown, "The PDF's tab isn't listed: \(browser.tabTitles)")
    browser.ui.menuBars.menuBarItems["File"].click()
    try require(item.waitForExistence(timeout: 5), "The File menu has no Capture Full Page")
    XCTAssertFalse(item.isEnabled, "A PDF can be captured")
    browser.ui.typeKey(.escape, modifierFlags: [])
  }
}
