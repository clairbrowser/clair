// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The native window's fundamentals: the build-pipeline spec's native window
/// coverage. XCUITest finds ClairUI's views by accessibility identifier, and
/// DevTools reads the pages' state.
@MainActor
class NativeWindowTestCase: RuntimeTestCase {
  func url(_ page: String) -> String { "\(fixture.baseURL)/pages/\(page)" }

  /// Whether the leading `width` points of `image` have a patch of magenta.
  static func showsMagenta(_ image: NSImage, within width: CGFloat) -> Bool {
    guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let bitmap = NSBitmapImageRep(cgImage: cgImage).converting(to: .sRGB, renderingIntent: .default)
    else {
      return false
    }
    let scale = CGFloat(bitmap.pixelsWide) / image.size.width
    var count = 0
    for x in 0..<min(bitmap.pixelsWide, Int(width * scale)) {
      for y in 0..<bitmap.pixelsHigh {
        guard let color = bitmap.colorAt(x: x, y: y) else { continue }
        if color.redComponent > 0.8, color.blueComponent > 0.8, color.greenComponent < 0.25 {
          count += 1
        }
      }
    }
    // At least a 6 pt square's worth, so stray antialiasing doesn't count.
    return CGFloat(count) >= 36 * scale * scale
  }

  /// Starts Clair with one tab showing `page`, and returns that tab. With
  /// `workProfile`, it starts with a second Space, "Work", on a second profile
  /// of that name (`seedWorkProfile()`), and still shows Home.
  func startWithPage(
    _ page: String = "index.html", arguments: [String] = [], searchSuggestions: Bool = false,
    developerMode: Bool = false, workProfile: Bool = false
  ) async throws -> (Browser, DevToolsSession) {
    let browser = try Browser()
    self.browser = browser
    if workProfile { try browser.seedWorkProfile() }
    try await browser.start(
      arguments: arguments, searchSuggestions: searchSuggestions, developerMode: developerMode)
    let tab = try await browser.open(url(page))
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
    return (browser, tab)
  }

  /// A session on the background script of the extension named `name`.
  /// Chromium's own component extensions run background scripts too, so the
  /// worker is told apart by its extension's manifest. `--load-extension`
  /// loads an extension into every profile: `pageEndingWith` picks the
  /// worker of the profile of the page whose URL ends with it.
  func extensionWorker(
    _ browser: Browser, named name: String, pageEndingWith page: String? = nil
  ) async throws -> DevToolsSession {
    let session = try await browser.browserSession()
    defer { session.close() }
    var worker: DevToolsSession?
    let started = await Harness.wait(for: 30) {
      let targets = try await session.send("Target.getTargets")
      let infos = targets["targetInfos"] as? [[String: Any]] ?? []
      let context = page.flatMap { suffix in
        infos.first { $0["type"] as? String == "page" && ($0["url"] as? String)?.hasSuffix(suffix) == true }?[
          "browserContextId"] as? String
      }
      if page != nil && context == nil { return false }
      for info in infos where info["type"] as? String == "service_worker" {
        guard let id = info["targetId"] as? String,
          (info["url"] as? String)?.hasPrefix("chrome-extension://") == true,
          context == nil || info["browserContextId"] as? String == context
        else { continue }
        let candidate = try await browser.session(onTarget: id)
        if (try? await candidate.evaluate("chrome.runtime.getManifest().name")) as? String == name {
          worker = candidate
          return true
        }
        candidate.close()
      }
      return false
    }
    try require(started, "\(name)'s background script didn't start")
    return try XCTUnwrap(worker)
  }
}

extension XCUIApplication {
  /// Clair's native windows: those with a page's card, or a split's panes.
  /// The sidebar can't tell them, since it leaves the tree while it's
  /// hidden.
  var nativeWindowQuery: XCUIElementQuery {
    windows.containing(NSPredicate(format: "identifier IN %@", ["clair.card", "clair.pane.0"]))
  }
}

extension Browser {
  /// The first native window.
  var nativeWindow: XCUIElement {
    ui.nativeWindowQuery.firstMatch
  }

  func element(_ identifier: String, in root: XCUIElement? = nil) -> XCUIElement {
    (root ?? nativeWindow).descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// The plus menu's row `name` (`newSpace`, `newFolder`, `newSplit` or
  /// `newTab`), in the popover's own panel.
  func plusMenuRow(_ name: String) -> XCUIElement {
    ui.descendants(matching: .any).matching(identifier: "clair.plusMenu.\(name)").firstMatch
  }

  /// Clicks the plus button of the window `root`, the first native window's
  /// when nil, and then its popover's row `name`, by its place: XCUITest
  /// clicks an element with a menu item's role only in a menu of the
  /// system's, and waits for one to open.
  func choosePlusMenuRow(_ name: String, in root: XCUIElement? = nil) throws {
    element("clair.footerNew", in: root).click()
    let row = plusMenuRow(name)
    try require(row.appears(within: 5), "The plus menu has no \(name) row")
    row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
  }

  var sidebar: XCUIElement { element("clair.sidebar") }

  /// Pins the window's one extension from the Site Control Center, and
  /// returns its pinned button.
  @discardableResult
  func pinExtensionFromSiteControls() throws -> XCUIElement {
    // The site-controls button shows under the pointer, and a tile's pin badge
    // only while the pointer is on the tile: hidden views have no element.
    let urlField = element("clair.urlField")
    try require(urlField.appears(within: 30), "The sidebar has no URL field")
    urlField.hover()
    let siteControls = element("clair.siteControls")
    try require(siteControls.appears(within: 10), "Hovering the URL field shows no site controls")
    siteControls.click()
    let tile = ui.descendants(matching: .any).matching(identifier: "clair.siteControlsExtension").firstMatch
    try require(tile.appears(within: 30), "The Site Control Center doesn't list the extension")
    // A pointer that lands on the tile in one jump can miss its hover in a
    // popover that has just opened, so move across it as a pointer would.
    let pin = ui.buttons["Pin"].firstMatch
    var hovered = false
    for offset in [0.2, 0.5, 0.8] where !hovered {
      tile.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).hover()
      hovered = pin.appears(within: 3)
    }
    try require(hovered, "Hovering a tile shows no pin badge")
    pin.click()
    ui.typeKey(.escape, modifierFlags: [])
    let pinned = element("clair.extensionAction")
    try require(pinned.appears(within: 10), "The pinned action has no button")
    return pinned
  }

  /// Whether the sidebar is in the window, shown or revealed, rather than
  /// hidden, by its frame rather than XCUITest's isHittable. One snapshot
  /// each: a hidden sidebar leaves the tree, as it may between asking
  /// whether it exists and reading its frame.
  var isSidebarInWindow: Bool {
    // A snapshot of an element that isn't there is retried for a second or more.
    guard self.sidebar.exists, let sidebar = try? sidebar.snapshot(), let window = try? nativeWindow.snapshot()
    else { return false }
    return sidebar.frame.width > 0 && sidebar.frame.minX >= window.frame.minX - 1
  }
  var card: XCUIElement { element("clair.card") }

  var tabRows: [XCUIElement] {
    nativeWindow.descendants(matching: .any).matching(identifier: "clair.tabRow").allElementsBoundByIndex
  }

  /// The rows' titles, read from one snapshot of the window: reading each
  /// row's label in turn fails the test when a row closes meanwhile.
  var tabTitles: [String] {
    guard let window = try? nativeWindow.snapshot() else { return [] }
    var titles: [String] = []
    func collect(_ element: any XCUIElementSnapshot) {
      if element.identifier == "clair.tabRow" {
        titles.append(element.label)
      }
      element.children.forEach(collect)
    }
    collect(window)
    return titles
  }

  /// Waits for the sidebar's tab titles to satisfy `condition`.
  func waitForTabs(_ seconds: TimeInterval = 15, _ condition: @escaping ([String]) -> Bool) async -> Bool {
    await Harness.wait(for: seconds) { condition(self.tabTitles) }
  }

  /// Whether the window, or the window `root`, shows no tab (spaces spec, "A
  /// window with no tab"): the logo and the shortcuts in its page area, and no
  /// row selected.
  func showsNoTab(in root: XCUIElement? = nil) -> Bool {
    let rows = (root ?? nativeWindow).descendants(matching: .any).matching(identifier: "clair.tabRow")
    return element("new-tab-page", in: root).exists && !rows.allElementsBoundByIndex.contains(where: \.isSelected)
  }

  /// Waits for the window to show no tab, its Space listing `titles`.
  func waitForNoTab(_ titles: [String] = [], seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.tabTitles == titles && self.showsNoTab() }
  }

  /// Waits for the open command bar in the window `root` to offer no tab to
  /// switch to.
  func waitForNoSwitchToTab(in root: XCUIElement) async -> Bool {
    let rows = root.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == 'clair.suggestion' AND label CONTAINS 'Switch to Tab'"))
    return await Harness.wait(for: 5) { rows.count == 0 }
  }

  /// The page's `document.visibilityState`.
  func visibility(of tab: DevToolsSession) async throws -> String {
    try await tab.evaluate("document.visibilityState") as? String ?? ""
  }

  /// The window that shows `tab`, as DevTools sees it.
  func windowBounds(of tab: DevToolsSession, targetID: String? = nil) async throws -> [String: Any] {
    let session = try await browserSession()
    defer { session.close() }
    var parameters: [String: Any] = [:]
    if let targetID { parameters["targetId"] = targetID }
    let window = try await session.send("Browser.getWindowForTarget", parameters)
    return window["bounds"] as? [String: Any] ?? [:]
  }

  /// Saves downloads to the test's own folder rather than the user's
  /// Downloads, without asking. The setting lasts as long as the returned
  /// session, which the caller closes.
  func allowDownloads(to folder: URL) async throws -> DevToolsSession {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let session = try await browserSession()
    try await session.send("Browser.setDownloadBehavior", ["behavior": "allow", "downloadPath": folder.path])
    return session
  }

  /// Has the default profile and a second one, named `profile`, which it
  /// makes, save their downloads to `folder` without asking, however many a
  /// page starts. Called before the first launch: it writes the data folder's
  /// files, and a profile added later starts with preferences of its own. DevTools' override,
  /// allowDownloads(to:), reaches one profile, and a file it saves never opens
  /// in Clair.
  func addProfile(_ profile: String, savingDownloadsTo folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let preferences: [String: Any] = [
      "search": ["suggest_enabled": false],
      "download": [
        "default_directory": folder.path, "prompt_for_download": false, "directory_upgrade": true,
      ],
      "profile": ["default_content_setting_values": ["automatic_downloads": 1]],
    ]
    let data = try JSONSerialization.data(withJSONObject: preferences)
    for profile in ["Default", "Profile 1"] {
      let file = dataDirectory.appending(path: "\(profile)/Preferences")
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: file)
    }
    let localState = ["profile": ["info_cache": ["Profile 1": ["name": profile]]]]
    try JSONSerialization.data(withJSONObject: localState).write(to: dataDirectory.appending(path: "Local State"))
  }

  /// Has a new data folder start with two Spaces, "Home" on the default
  /// profile and "Work" on a second profile named "Work", as Settings ›
  /// Profiles and the New Space form would leave it, in Local State. Called
  /// before the first launch. The default profile is listed too: a Space falls
  /// back to the first listed profile when its own isn't.
  func seedWorkProfile() throws {
    let home = "11111111-1111-4111-8111-111111111111"
    let work = "22222222-2222-4222-8222-222222222222"
    let localState: [String: Any] = [
      "profile": ["info_cache": ["Default": ["name": "Your Clair"], "Profile 1": ["name": "Work"]]],
      "clair": [
        "profiles": [home: "Default", work: "Profile 1"],
        "spaces": [
          "version": 1,
          "spaces": [
            "33333333-3333-4333-8333-333333333333": ["name": "Home", "profile": home, "order": "a0"],
            "44444444-4444-4444-8444-444444444444": ["name": "Work", "profile": work, "order": "a1"],
          ],
        ],
      ],
    ]
    try FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: localState).write(to: dataDirectory.appending(path: "Local State"))
  }

  /// Shows Work, empty so far, with Ctrl+2, and closes the command bar.
  func showSeededWork() async throws {
    ui.typeKey("2", modifierFlags: .control)
    let shown = await waitForSpace("Work", seconds: 30)
    try require(shown, "Ctrl+2 doesn't show the seeded Work: \(spaceName)")
    ui.typeKey(.escape, modifierFlags: [])
  }

  /// The rows of the downloads list that's open, the newest last.
  var downloadRows: [XCUIElement] {
    ui.descendants(matching: .any).matching(identifier: "clair.downloadRow").allElementsBoundByIndex
  }

  /// Opens the window's downloads list, by resting the pointer on its button, and
  /// waits for it to have `count` rows.
  func openDownloads(count: Int, _ step: String) async throws {
    // From elsewhere: a pointer that's on the button already opens nothing.
    cardPoint(0.5, 0.5).hover()
    element("clair.downloads").hover()
    let listed = await Harness.wait(for: 15) { self.downloadRows.count == count }
    try require(listed, "\(step): the list has \(downloadRows.map(\.label)), not \(count) rows")
  }

  /// Clicks the button at a download row's trailing end: Cancel, Retry or
  /// Show in Finder. The row is one accessibility element, so by its place.
  func clickButton(ofDownload row: XCUIElement) {
    row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -17, dy: 0)).click()
  }

  /// Closes the native window that shows `tab` with its close button, as the
  /// user does: a page or DevTools closing the window's last tab leaves the
  /// window open on another tab. The window first moves, over DevTools, to
  /// where no other window starts, so its frame tells it apart.
  func closeWindow(showing tab: DevToolsSession) async throws {
    let lefts = ui.nativeWindowQuery.allElementsBoundByIndex.map(\.frame.minX)
    let left = [300, 20, 500, 150].first { candidate in
      !lefts.contains { abs($0 - CGFloat(candidate)) < 50 }
    } ?? 300
    let session = try await browserSession()
    defer { session.close() }
    let id = try await tab.targetID(in: self) ?? ""
    let window = try await session.send("Browser.getWindowForTarget", ["targetId": id])
    try await session.send(
      "Browser.setWindowBounds",
      [
        "windowId": window["windowId"] as? Int ?? 0,
        "bounds": ["left": left, "top": 40, "width": 600, "height": 560],
      ])
    var target: XCUIElement?
    let moved = await Harness.wait(for: 15) {
      target = self.ui.nativeWindowQuery.allElementsBoundByIndex.first {
        abs($0.frame.minX - CGFloat(left)) <= 2
      }
      return target != nil
    }
    try require(moved, "The window showing the tab didn't move to \(left)")
    let count = ui.nativeWindowQuery.count
    let close = try XCTUnwrap(target).buttons[XCUIIdentifierCloseWindow]
    try require(close.appears(within: 5), "The window has no close button")
    close.click()
    let closed = await Harness.wait(for: 15) { self.ui.nativeWindowQuery.count == count - 1 }
    try require(closed, "The window's close button didn't close it")
  }

  /// A point in the card, as a fraction of its size.
  func cardPoint(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
    card.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
  }
}

extension DevToolsSession {
  /// The target this session is attached to, through its URL.
  func targetID(in browser: Browser) async throws -> String? {
    let href = try await evaluate("location.href") as? String
    return try await browser.pageTargets().first { $0.url == href }?.id
  }

  var innerWidth: Double {
    get async throws { try await evaluate("innerWidth") as? Double ?? 0 }
  }
}

/// Which windows are native, and how the window is laid out.
@MainActor
final class NativeWindowStructureTests: NativeWindowTestCase {
  /// Which windows the engine gives Clair's native frame: a regular and an
  /// incognito window, and not a pop-up, which keeps Chromium's. And the menu
  /// bar, which is the app's whatever window is open (tabs-menu, "Its place
  /// in the menu bar": Tabs right after Spaces; help-menu: Clair's three
  /// links, in order, without Chromium's Clair Help, and Send Feedback opens
  /// the issue chooser in a new tab). The links' hosts resolve nowhere, so
  /// the tab keeps its URL without the network.
  ///
  /// A runtime test for the engine: which of Chromium's windows get the
  /// native frame, and Chromium's own menus.
  func testWhichWindowsAreNativeAndTheMenuBar() async throws {
    let (browser, tab) = try await startWithPage(arguments: [
      "--host-resolver-rules=MAP clairbrowser.com ~NOTFOUND, MAP crowdin.com ~NOTFOUND, MAP github.com ~NOTFOUND"
    ])
    defer { tab.close() }
    XCTAssertTrue(browser.sidebar.exists, "The window has no sidebar")
    XCTAssertTrue(browser.card.exists, "The window has no card")
    XCTAssertFalse(browser.ui.windows.toolbars.firstMatch.exists, "The window shows a toolbar")

    // The menu bar, before any other window opens.
    let menus = browser.ui.menuBars.menuBarItems.allElementsBoundByIndex.map(\.title)
    let spaces = try XCTUnwrap(menus.firstIndex(of: "Spaces"), "The menu bar has no Spaces menu: \(menus)")
    XCTAssertEqual(
      Array(menus[spaces...].prefix(3)), ["Spaces", "Tabs", "History"], "Tabs isn't right after Spaces: \(menus)")

    let help = browser.ui.menuBars.menuBarItems["Help"]
    help.click()
    let items = help.menus.firstMatch.children(matching: .menuItem).allElementsBoundByIndex.map(\.title)
    XCTAssertEqual(
      items.filter { !$0.isEmpty }, ["Visit Website", "Improve Translation", "Send Feedback"],
      "The Help menu doesn't offer Clair's links alone")
    try browser.choose(help.menus.firstMatch.menuItems["Send Feedback"])
    let opened = await browser.waitForTarget("github.com/clairbrowser/clair/issues/new/choose")
    XCTAssertTrue(opened, "Help › Send Feedback didn't open the issue chooser")

    // An incognito window is native, says so, and lists only its own tab.
    let regular = browser.nativeWindows.first
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let incognito = await Harness.wait(for: 30) {
      browser.ui.nativeWindowQuery.count >= 2
    }
    XCTAssertTrue(incognito, "The incognito window isn't native")
    XCTAssertTrue(
      browser.ui.staticTexts["Incognito"].appears(within: 10), "The incognito window doesn't say so")
    browser.ui.typeKey(.escape, modifierFlags: [])
    if let window = browser.nativeWindows.first(where: { $0.frame != regular?.frame }) {
      let empty = await Harness.wait(for: 15) { window.tabTitles.isEmpty && browser.showsNoTab(in: window.element) }
      XCTAssertTrue(empty, "The incognito window shows or lists a tab: \(window.tabTitles)")
    } else {
      XCTFail("Can't find the incognito window")
    }
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let alone = await Harness.wait(for: 15) { browser.ui.nativeWindowQuery.count == 1 }
    try require(alone, "Shift+Cmd+W didn't close the incognito window")

    // A pop-up keeps Chromium's window. The first tab opens it, shown again:
    // Send Feedback's tab is in front of it.
    try XCTUnwrap(browser.tabRow("Clair runtime test page"), "The first tab has no row: \(browser.tabTitles)").click()
    let shown = await Harness.wait(for: 15) { try await browser.visibility(of: tab) == "visible" }
    try require(shown, "Clicking the first tab's row didn't show it")
    let windowsBefore = browser.ui.windows.count
    _ = try await tab.evaluate("window.open('index.html?popup', 'popup', 'popup,width=420,height=320'); 1")
    let popup = await Harness.wait(for: 30) { browser.ui.windows.count > windowsBefore }
    try require(popup, "The pop-up didn't open")
    let native = browser.ui.nativeWindowQuery.count
    XCTAssertEqual(native, 1, "The pop-up opened in a native window")
  }
  /// The window's anatomy: the window controls at Arc's place, and the
  /// toolbar across the card's top with its controls at Arc's places,
  /// before and after a title change; selecting a row shows its page in the
  /// card; the row's favicon, speaker and title sit where they were checked
  /// against Arc; and the page follows the card's size.
  ///
  /// Accessibility reports what's drawn, not the layout's frames: on the audio
  /// page, which has no favicon, the favicon is the 14 pt blank square centred
  /// in its 18 pt frame 9 pt into the pill, so it reads 11 pt in, with the
  /// title after it. While the tab plays sound, the speaker sits between them.
  func testBrowserWindowLayout() async throws {
    let (browser, audio) = try await startWithPage("audio.html")
    let second = try await browser.open(url("index.html?second"))
    defer {
      audio.close()
      second.close()
    }

    // The window controls and the toolbar.
    let listed = await browser.waitForTabs { $0.count >= 2 }
    try require(listed, "The sidebar doesn't list both tabs: \(browser.tabTitles)")
    browser.checkToolbar("at first")
    _ = try await second.evaluate("document.title = 'A different title'; 1")
    let retitled = await browser.waitForTabs { $0.contains("A different title") }
    try require(retitled, "The page's new title didn't reach the sidebar")
    // Give AppKit's title bar a moment to lay out for the new window title.
    try await Task.sleep(for: .seconds(1))
    browser.checkToolbar("after a title change")

    // The newest tab is at the top; selecting the row below shows its page.
    XCTAssertEqual(browser.tabTitles.first, "A different title", "The newest tab isn't at the top")
    guard let row = browser.tabRows.first(where: { $0.label == "Clair runtime audio page" }) else {
      throw HarnessError("No row for the audio page: \(browser.tabTitles)")
    }
    row.click()
    let switched = await Harness.wait(for: 15) { try await browser.visibility(of: audio) == "visible" }
    XCTAssertTrue(switched, "Selecting the tab didn't show its page")
    let hidden = try await browser.visibility(of: second)
    XCTAssertEqual(hidden, "hidden", "The previous page isn't hidden")

    // The row's favicon and title, without sound.
    let favicon = browser.element("clair.tabFavicon", in: row)
    let title = browser.element("clair.tabTitle", in: row)
    try require(favicon.appears(within: 10) && title.exists, "The row shows no favicon or title")
    XCTAssertEqual(favicon.frame.minX - row.frame.minX, 11, accuracy: 1, "The favicon's inset in the pill")
    XCTAssertEqual(favicon.frame.width, 14, accuracy: 1, "The favicon's width")
    // The title after the favicon (sidebar, "Today tabs"); its frame starts
    // a little before its text, which the row places.
    XCTAssertGreaterThan(title.frame.minX, favicon.frame.maxX, "The title isn't after the favicon")

    // With sound: the speaker sits between them.
    let state = try await audio.evaluate("startTone()") as? String
    try require(state == "running", "The test tone didn't start")
    let speaker = browser.element("clair.tabSpeaker", in: row)
    let shown = await Harness.wait(for: 15) { speaker.exists && speaker.frame.width > 10 }
    try require(shown, "The playing tab shows no speaker")
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertGreaterThan(speaker.frame.minX, favicon.frame.maxX, "The speaker isn't after the favicon")
    XCTAssertLessThanOrEqual(speaker.frame.maxX, title.frame.minX, "The speaker isn't before the title")
    XCTAssertEqual(favicon.frame.minX - row.frame.minX, 11, accuracy: 1, "The favicon moved when the speaker showed")
    _ = try await audio.evaluate("stopTone()")

    // The page follows the card's size.
    let session = try await browser.browserSession()
    defer { session.close() }
    let targetID = try await audio.targetID(in: browser) ?? ""
    let window = try await session.send("Browser.getWindowForTarget", ["targetId": targetID])
    let windowID = window["windowId"] as? Int ?? 0
    try await session.send(
      "Browser.setWindowBounds", ["windowId": windowID, "bounds": ["width": 900, "height": 600]])
    let resized = await Harness.wait(for: 15) {
      let width = try await audio.innerWidth
      return abs(width - Double(browser.card.frame.width)) <= 2
    }
    XCTAssertTrue(resized, "The page's viewport doesn't match the card after a resize")
    // The page starts below the toolbar.
    let height = try await audio.evaluate("innerHeight") as? Double ?? 0
    let toolbar = Double(browser.element("clair.toolbar").frame.height)
    XCTAssertGreaterThan(toolbar, 0, "The window shows no toolbar")
    XCTAssertEqual(
      height, Double(browser.card.frame.height) - toolbar, accuracy: 2,
      "The page's viewport doesn't start below the toolbar")
  }

  /// With the toolbar off, the sidebar's top row holds the browser controls,
  /// lined up with the window controls, and the page fills the card.
  func testBrowserWindowLayoutWithoutTheToolbar() async throws {
    try Harness.setShowsToolbar(false)
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let listed = await browser.waitForTabs { !$0.isEmpty }
    try require(listed, "The sidebar lists no tab")
    browser.checkTopRow("without the toolbar")
    XCTAssertFalse(browser.element("clair.toolbar").exists, "The window shows the toolbar")
    XCTAssertTrue(
      browser.element("clair.urlField", in: browser.sidebar).exists, "The sidebar has no URL field without the toolbar")
    let height = try await tab.evaluate("innerHeight") as? Double ?? 0
    XCTAssertEqual(height, Double(browser.card.frame.height), accuracy: 2, "The page doesn't fill the card")
  }
}

extension Browser {
  var windowControls: (close: XCUIElement, zoom: XCUIElement) {
    let close = nativeWindow.buttons[XCUIIdentifierCloseWindow]
    // A window that can go full screen has a full-screen button for zoom.
    let fullScreen = nativeWindow.buttons[XCUIIdentifierFullScreenWindow]
    return (close, fullScreen.exists ? fullScreen : nativeWindow.buttons[XCUIIdentifierZoomWindow])
  }

  /// The window controls at Arc's place from the sidebar's top-leading
  /// corner.
  func checkWindowControls(_ when: String) {
    let sidebar = sidebar.frame
    let (close, zoom) = windowControls
    guard close.exists, zoom.exists else {
      XCTFail("The window controls are missing \(when)")
      return
    }
    XCTAssertEqual(close.frame.minX - sidebar.minX, 12, accuracy: 1.5, "The close button's x \(when)")
    XCTAssertEqual(close.frame.minY - sidebar.minY, 16, accuracy: 1.5, "The close button's y \(when)")
  }

  /// The sidebar's top row with the toolbar off: centred on the window
  /// controls, after the zoom button.
  func checkTopRow(_ when: String) {
    checkWindowControls(when)
    let (close, zoom) = windowControls
    let hideSidebar = element("clair.hideSidebar", in: sidebar)
    guard close.exists, hideSidebar.exists else {
      XCTFail("The sidebar has no hide-sidebar button \(when)")
      return
    }
    XCTAssertEqual(hideSidebar.frame.midY, close.frame.midY, accuracy: 1, "The top row isn't centred on the window controls \(when)")
    XCTAssertGreaterThanOrEqual(hideSidebar.frame.minX, zoom.frame.maxX, "The hide-sidebar button overlaps the zoom button \(when)")
  }

  /// The toolbar across the card's top, as tall as its controls need, with
  /// the sidebar toggle, back, forward and reload in that order from its
  /// leading end and the site controls and the split button at its trailing
  /// end, each group evenly spaced alike, with the same margin from the
  /// card's edges, every control centred on the toolbar's centre line, and
  /// the host centred on the card; the sidebar keeps only the window
  /// controls (`page-toolbar` delta, "Toolbar placement", "Toolbar
  /// controls").
  func checkToolbar(_ when: String) {
    checkWindowControls(when)
    let toolbar = element("clair.toolbar")
    guard toolbar.exists else {
      XCTFail("The window shows no toolbar \(when)")
      return
    }
    let card = card.frame
    let bar = toolbar.frame
    XCTAssertEqual(bar.minX, card.minX, accuracy: 1, "The toolbar's leading edge \(when)")
    XCTAssertEqual(bar.minY, card.minY, accuracy: 1, "The toolbar's top \(when)")
    XCTAssertEqual(bar.width, card.width, accuracy: 1, "The toolbar's width \(when)")
    var frames: [String: CGRect] = [:]
    for identifier in ["clair.hideSidebar", "clair.back", "clair.forward", "clair.reload", "clair.siteControls", "clair.splitButton"] {
      let control = element(identifier, in: toolbar)
      guard control.exists else {
        XCTFail("The toolbar has no \(identifier) \(when)")
        continue
      }
      frames[identifier] = control.frame
      XCTAssertGreaterThanOrEqual(bar.height, control.frame.height, "\(identifier) is taller than the toolbar \(when)")
      XCTAssertEqual(control.frame.midY, bar.midY, accuracy: 1, "\(identifier) isn't centred in the toolbar \(when)")
    }
    guard frames.count == 6 else { return }
    let leading = ["clair.hideSidebar", "clair.back", "clair.forward", "clair.reload"].map { frames[$0]! }
    let gaps = zip(leading, leading.dropFirst()).map { $1.minX - $0.maxX }
    for gap in gaps {
      XCTAssertGreaterThan(gap, -1, "The toolbar's leading controls aren't in order \(when)")
      XCTAssertEqual(gap, gaps[0], accuracy: 1, "The toolbar's leading controls aren't evenly spaced \(when)")
    }
    // The split button takes the trailing end, and site controls go before
    // it, spaced as the leading controls.
    let site = frames["clair.siteControls"]!
    let split = frames["clair.splitButton"]!
    XCTAssertEqual(split.minX - site.maxX, gaps[0], accuracy: 1, "The trailing controls' spacing \(when)")
    XCTAssertEqual(
      card.maxX - split.maxX, leading[0].minX - card.minX, accuracy: 1,
      "The split button's margin isn't the toggle's \(when)")
    let host = element("clair.urlField", in: toolbar)
    XCTAssertTrue(host.exists, "The toolbar has no host \(when)")
    if host.exists {
      XCTAssertEqual(host.frame.midX, card.midX, accuracy: 1, "The host isn't centred on the card \(when)")
      XCTAssertEqual(host.frame.midY, bar.midY, accuracy: 1, "The host isn't centred in the toolbar \(when)")
    }
    XCTAssertFalse(element("clair.urlField", in: sidebar).exists, "The sidebar still has a URL field \(when)")
    XCTAssertFalse(element("clair.hideSidebar", in: sidebar).exists, "The sidebar still has a toggle \(when)")
  }
}

/// DevTools docked in the card, from the developer bar and from the keyboard.
@MainActor
final class DockedDevToolsTests: NativeWindowTestCase {
  /// Whether the first native window shows the developer bar, or the toolbar in
  /// its place.
  private func waitForDeveloperBar(_ shown: Bool, in browser: Browser) async -> Bool {
    await Harness.wait(for: 10) {
      browser.element("clair.developerBar").exists == shown && browser.element("clair.toolbar").exists == !shown
    }
  }

  /// A page from this Mac shows under the developer bar by default. Its
  /// Network button opens DevTools on that panel and closes it, a URL typed in
  /// the bar loads, and Ctrl+D, with the keyboard in the page, turns developer
  /// mode off (`developer-mode`).
  /// Then DevTools docks from the keyboard, and undocks.
  ///
  /// A runtime test for the engine: which addresses Chromium counts as local,
  /// the DevTools it opens, its suggestions, and a menu's key the page gets first.
  func testDevToolsDocksInTheCardAndUndocks() async throws {
    let (browser, tab) = try await startWithPage(developerMode: true)
    defer { tab.close() }
    let full = try await tab.innerWidth
    let barShows = await waitForDeveloperBar(true, in: browser)
    try require(barShows, "A local page doesn't show the developer bar")
    let network = browser.element("clair.devToolsNetwork")
    network.click()
    let opened = await Harness.wait(for: 30) {
      try await tab.innerWidth < full - 200 && browser.nativeWindow.tabs["Network"].isSelected
    }
    XCTAssertTrue(opened, "Network didn't open DevTools in the card on its Network panel")
    network.click()
    let closed = await Harness.wait(for: 30) { abs(try await tab.innerWidth - full) <= 2 }
    XCTAssertTrue(closed, "Network again didn't close DevTools")

    // The URL is edited in the bar, with Chromium's suggestions under it.
    browser.element("clair.urlField").click()
    let field = browser.element("clair.developerURLField")
    try require(field.takesKeyboard(within: 10), "A click on the URL didn't edit it in the bar")
    field.typeText(url("index.html?typed"))
    let suggested = await Harness.wait(for: 10) { browser.element("clair.suggestion").exists }
    XCTAssertTrue(suggested, "Typing a URL in the bar listed no suggestions")
    XCTAssertFalse(browser.element("clair.commandBar").exists, "The URL's click opened the command bar")
    field.typeText("\r")
    let loaded = await Harness.wait(for: 15) { try await tab.evaluate("location.search") as? String == "?typed" }
    XCTAssertTrue(loaded, "Return in the bar didn't load the URL typed")

    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("l", modifierFlags: .command)
    XCTAssertTrue(field.appears(within: 10), "Cmd+L didn't edit the URL in the bar")
    XCTAssertFalse(browser.element("clair.commandBar").exists, "Cmd+L opened the command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    XCTAssertTrue(field.disappears(within: 10), "Esc didn't end the edit")
    browser.ui.typeKey("d", modifierFlags: .control)
    let toolbarShows = await waitForDeveloperBar(false, in: browser)
    XCTAssertTrue(toolbarShows, "Ctrl+D didn't bring the toolbar in the developer bar's place")
    browser.ui.typeKey("i", modifierFlags: [.command, .option])
    let docked = await Harness.wait(for: 30) {
      try await tab.innerWidth < full - 200
    }
    XCTAssertTrue(docked, "DevTools didn't narrow the page")
    let windows = browser.ui.windows.count
    XCTAssertEqual(
      browser.ui.nativeWindowQuery.count, windows,
      "DevTools opened in a window of its own")

    // Undocked, it moves to its own window and the page fills the card again.
    browser.ui.typeKey("d", modifierFlags: [.command, .shift])
    let undocked = await Harness.wait(for: 30) {
      abs(try await tab.innerWidth - full) <= 2
    }
    XCTAssertTrue(undocked, "Undocking didn't give the page its width back")
  }
}

/// Page full screen, the window's, and their notices (browser-window spec,
/// "Full screen", "Hidden cursor notice", "Window full-screen notice").
@MainActor
final class FullscreenTests: NativeWindowTestCase {
  static let pageNotice = "To exit full screen, press esc"
  static let againNotice = "esc again to exit fullscreen"
  static let hiddenCursorNotice = "Your cursor is hidden. Press esc to show cursor."

  func testPageFullscreenFillsTheScreenAndEndsWithEscape() async throws {
    let (browser, tab) = try await startWithPage("fullscreen.html")
    defer { tab.close() }
    let entered = try await tab.evaluate("enter()") as? String
    try require(entered == "entered", "The page couldn't enter full screen")
    let screen = NSScreen.main?.frame.size ?? .zero
    let filled = await Harness.wait(for: 30) {
      let width = try await tab.evaluate("innerWidth") as? Double ?? 0
      return abs(width - Double(screen.width)) <= 2
    }
    XCTAssertTrue(filled, "The page doesn't fill the screen")
    XCTAssertFalse(browser.isSidebarInWindow, "The sidebar shows in page full screen")
    // The notice appears once the window has finished moving into full screen.
    let shown = await waitForNotice(browser, Self.pageNotice)
    XCTAssertTrue(shown, "No notice says how to leave full screen: \(noticeText(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let ended = await Harness.wait(for: 30) {
      try await tab.evaluate("document.fullscreenElement === null") as? Bool == true
    }
    XCTAssertTrue(ended, "Esc didn't end page full screen")
    let back = await Harness.wait(for: 30) { browser.isSidebarInWindow }
    XCTAssertTrue(back, "The sidebar didn't come back")
  }

  /// A page that hides the cursor says how to show it, and Esc does.
  func testHiddenCursorNoticeEndsWithEscape() async throws {
    let (browser, tab) = try await startWithPage("pointer-lock.html")
    defer { tab.close() }
    // The lock needs the page to have the focus.
    browser.cardPoint(0.5, 0.5).click()
    let locked = try await tab.evaluate("lock()") as? String
    try require(locked == "locked", "The page couldn't lock the pointer")
    let shown = await waitForNotice(browser, Self.hiddenCursorNotice)
    XCTAssertTrue(shown, "No notice says the cursor is hidden: \(noticeText(browser))")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let unlocked = await Harness.wait(for: 15) {
      try await tab.evaluate("document.pointerLockElement === null") as? Bool == true
    }
    XCTAssertTrue(unlocked, "Esc didn't end the pointer lock")
    // Well within the popup's own 5 s, so the end of the lock hid it.
    let gone = await Harness.wait(for: 1.5) { !self.notice(browser).exists }
    XCTAssertTrue(gone, "The hidden-cursor notice stayed after the lock ended")
  }

  /// In page full screen, a pointer lock shows the full-screen notice.
  func testPointerLockInPageFullscreenShowsTheFullscreenNotice() async throws {
    let (browser, tab) = try await startWithPage("pointer-lock.html")
    defer { tab.close() }
    browser.cardPoint(0.5, 0.5).click()
    let entered = try await tab.evaluate("enter()") as? String
    try require(entered == "entered", "The page couldn't enter full screen")
    let shown = await waitForNotice(browser, Self.pageNotice)
    XCTAssertTrue(shown, "No notice says how to leave full screen: \(noticeText(browser))")
    let locked = try await tab.evaluate("lock()") as? String
    try require(locked == "locked", "The page couldn't lock the pointer in full screen")
    let hidden = await Harness.wait(for: 3) { self.noticeText(browser) == Self.hiddenCursorNotice }
    XCTAssertFalse(hidden, "Page full screen showed the hidden-cursor notice")
    XCTAssertEqual(noticeText(browser), Self.pageNotice)
    browser.ui.typeKey(.escape, modifierFlags: [])
    let ended = await Harness.wait(for: 30) {
      try await tab.evaluate("document.fullscreenElement === null") as? Bool == true
    }
    XCTAssertTrue(ended, "Esc didn't end page full screen")
  }

  /// The window's own full screen leaves on a second Esc while the first
  /// one's notice shows. An Esc the command bar or the page takes doesn't
  /// count: only the engine hears that the page used one.
  func testWindowFullscreenNoticeAndSecondEscape() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    browser.ui.menuBars.menuBarItems["View"].click()
    // The View menu holds Chromium's item and AppKit's, one of them hidden.
    let items = browser.ui.menuBars.menuItems.matching(NSPredicate(format: "title == %@", "Enter Full Screen"))
    try require(items.firstMatch.appears(within: 5), "View doesn't offer Enter Full Screen")
    let enter = try XCTUnwrap(items.allElementsBoundByIndex.first { $0.isHittable }, "Enter Full Screen isn't shown")
    enter.click()
    let entered = await Harness.wait(for: 30) { try await self.isWindowFullscreen(browser, tab) }
    try require(entered, "View > Enter Full Screen didn't enter full screen")
    let shown = await waitForNotice(browser, Self.pageNotice)
    XCTAssertTrue(shown, "No notice says how to leave full screen: \(noticeText(browser))")

    // One tap on the page says to press again, and full screen stays.
    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey(.escape, modifierFlags: [])
    let again = await waitForNotice(browser, Self.againNotice)
    XCTAssertTrue(again, "One Esc didn't say to press it again: \(noticeText(browser))")
    try await Task.sleep(for: .seconds(1))
    let stayed = try await isWindowFullscreen(browser, tab)
    XCTAssertTrue(stayed, "One Esc left full screen")
    let gone = await Harness.wait(for: 8) { self.noticeText(browser) != Self.againNotice }
    try require(gone, "The notice to press Esc again didn't go")

    // An Esc that closes the command bar only closes it.
    browser.ui.typeKey("t", modifierFlags: .command)
    let field = browser.element("clair.commandBarField")
    try require(field.appears(within: 10), "Cmd+T didn't open the command bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let closed = await Harness.wait(for: 5) { !field.exists }
    XCTAssertTrue(closed, "Esc didn't close the command bar")
    let counted = await Harness.wait(for: 1.5) { self.noticeText(browser) == Self.againNotice }
    XCTAssertFalse(counted, "The Esc that closed the command bar counted as a tap")
    let kept = try await isWindowFullscreen(browser, tab)
    XCTAssertTrue(kept, "The Esc that closed the command bar left full screen")

    // Nor do two that the page uses, once the click has given it the keyboard.
    browser.cardPoint(0.5, 0.5).click()
    let focused = await Harness.wait(for: 10) { try await tab.isFocused() }
    try require(focused, "A click on the page didn't give it the keyboard")
    _ = try await tab.evaluate(
      "window.escapes = 0; onkeydown = event => { if (event.key === 'Escape') { event.preventDefault(); escapes++ } }")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey(.escape, modifierFlags: [])
    let used = await Harness.wait(for: 5) { try await tab.evaluate("escapes") as? Int == 2 }
    XCTAssertTrue(used, "The page didn't get both Escs")
    let offered = await Harness.wait(for: 1.5) { self.noticeText(browser) == Self.againNotice }
    XCTAssertFalse(offered, "An Esc the page used counted")
    let remained = try await isWindowFullscreen(browser, tab)
    XCTAssertTrue(remained, "Two Escs the page used left full screen")

    // One it leaves alone shows the notice, and another leaves full screen
    // well after it, while the notice still shows.
    _ = try await tab.evaluate("onkeydown = null")
    browser.ui.typeKey(.escape, modifierFlags: [])
    let asked = await waitForNotice(browser, Self.againNotice)
    try require(asked, "An unused Esc didn't say to press it again: \(noticeText(browser))")
    try await Task.sleep(for: .seconds(2))
    browser.ui.typeKey(.escape, modifierFlags: [])
    let left = await Harness.wait(for: 30) { try await !self.isWindowFullscreen(browser, tab) }
    XCTAssertTrue(left, "A second Esc while the notice showed didn't leave full screen")
  }

  // MARK: - Helpers

  /// The popup's exclusive-access notice. In page full screen the window
  /// hides its sidebar, so look for it in the whole app.
  func notice(_ browser: Browser) -> XCUIElement {
    browser.ui.descendants(matching: .any).matching(identifier: "clair.fullscreenNotice").firstMatch
  }

  /// The notice's text, without its key's bars, or "none" when no notice
  /// shows. The popup's text is its value, as a toast's is. One snapshot,
  /// which throws rather than fails the test when the notice goes between
  /// finding it and reading it, as it does when it times out.
  func noticeText(_ browser: Browser) -> String {
    // As isSidebarInWindow does, before a snapshot that would be retried.
    guard notice(browser).exists, let snapshot = try? notice(browser).snapshot() else { return "none" }
    return snapshot.value as? String ?? ""
  }

  func waitForNotice(_ browser: Browser, _ label: String) async -> Bool {
    await Harness.wait(for: 15) { self.noticeText(browser) == label }
  }

  /// Whether DevTools sees the tab's window in full screen. A browser
  /// session needs the target to find its window.
  func isWindowFullscreen(_ browser: Browser, _ tab: DevToolsSession) async throws -> Bool {
    let target = try await tab.targetID(in: browser)
    return try await browser.windowBounds(of: tab, targetID: target)["windowState"] as? String == "fullscreen"
  }
}

/// The page's zoom level in the popup (browser-window spec, "Zoom notice").
@MainActor
final class ZoomTests: NativeWindowTestCase {
  func testZoomShowsTheLevelInThePopup() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("=", modifierFlags: .command)
    let notice = browser.element("clair.zoomNotice")
    XCTAssertTrue(notice.appears(within: 10), "Zooming in showed no zoom notice")
    XCTAssertEqual(notice.value as? String, "110%")
    XCTAssertFalse(browser.element("clair.toast").exists, "Zooming in showed a toast")
    browser.ui.typeKey("=", modifierFlags: .command)
    let updated = await Harness.wait(for: 10) { notice.exists && notice.value as? String == "125%" }
    XCTAssertTrue(updated, "Zooming again didn't update the popup")
    XCTAssertFalse(browser.element("clair.toast").exists, "Zooming again showed a toast")
    browser.ui.typeKey("0", modifierFlags: .command)
  }
}

/// The top row's back and forward buttons, and their history menu, from a
/// right click and from a held press.
@MainActor
final class NavigationTests: NativeWindowTestCase {
  func testBackForwardAndTheBackMenu() async throws {
    let (browser, tab) = try await startWithPage("link.html")
    defer { tab.close() }
    try await tab.navigate(to: url("index.html?second"))
    try await tab.navigate(to: url("find.html"))
    let back = browser.element("clair.back")
    let forward = browser.element("clair.forward")
    let enabled = await Harness.wait(for: 15) { back.isEnabled }
    try require(enabled, "Back isn't available after a navigation")
    back.click()
    let wentBack = await Harness.wait(for: 15) {
      try await tab.evaluate("location.search") as? String == "?second"
    }
    XCTAssertTrue(wentBack, "Back didn't return to the previous page")
    let forwardEnabled = await Harness.wait(for: 15) { forward.isEnabled }
    XCTAssertTrue(forwardEnabled, "Forward isn't available after going back")
    forward.click()
    let wentForward = await Harness.wait(for: 15) {
      (try await tab.evaluate("location.pathname") as? String)?.hasSuffix("find.html") == true
    }
    try require(wentForward, "Forward didn't go to the next page")

    // The back menu lists the history session's pages, nearest first.
    back.rightClick()
    // The back menu, not the menu bar's History menu, which lists the same
    // pages: the toolbar's, in the card, by default.
    let menu = browser.nativeWindow.descendants(matching: .menu).firstMatch
    try require(menu.appears(within: 10), "Right-clicking back opened no menu")
    let first = menu.menuItems["Clair link page"]
    try require(first.appears(within: 10), "The back menu doesn't list the first page")
    let second = menu.menuItems["Clair runtime test page"]
    XCTAssertTrue(second.exists, "The back menu doesn't list the second page")
    if second.exists {
      XCTAssertLessThan(second.frame.minY, first.frame.minY, "The back menu isn't nearest first")
    }
    first.click()
    let wentToFirst = await Harness.wait(for: 15) {
      (try await tab.evaluate("location.pathname") as? String)?.hasSuffix("link.html") == true
    }
    XCTAssertTrue(wentToFirst, "Choosing the first page didn't go there")
    let forwardAgain = await Harness.wait(for: 15) { forward.isEnabled }
    XCTAssertTrue(forwardAgain, "Forward isn't available after going back through the menu")

    // A held press opens the menu under it, which takes the release: it stays
    // open, and the tab stays where it is.
    let middle = forward.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    middle.click(forDuration: 1.5, thenDragTo: middle)
    let next = menu.menuItems["Clair runtime test page"]
    XCTAssertTrue(next.appears(within: 10), "Holding forward left no menu open")
    let stayed = (try await tab.evaluate("location.pathname") as? String)?.hasSuffix("link.html")
    XCTAssertEqual(stayed, true, "Letting go of a held press went forward")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // Cmd+click opens the next page in a new tab behind, from Chromium's
    // history, and leaves the tab; with Shift it's in front.
    let pages = browser.tabTitles.count
    let active = browser.activeRow
    XCUIElement.perform(withKeyModifiers: .command) { forward.click() }
    let opened = await Harness.wait(for: 15) {
      browser.tabTitles.count == pages + 1 && browser.tabTitles.contains("Clair runtime test page")
    }
    try require(opened, "Cmd+click on forward opened no tab: \(browser.tabTitles)")
    XCTAssertEqual(browser.activeRow, active, "Cmd+click on forward opened its tab in front")
    XCUIElement.perform(withKeyModifiers: [.command, .shift]) { forward.click() }
    let inFront = await Harness.wait(for: 15) {
      browser.tabTitles.count == pages + 2 && browser.activeRow == "Clair runtime test page"
    }
    XCTAssertTrue(inFront, "Cmd+Shift+click on forward opened no tab in front: \(browser.tabTitles)")
    let unmoved = (try await tab.evaluate("location.pathname") as? String)?.hasSuffix("link.html")
    XCTAssertEqual(unmoved, true, "Cmd+click on forward moved the tab")
  }
}

/// Permission prompts attached to the sidebar or the card's corner.
@MainActor
final class PermissionPromptTests: NativeWindowTestCase {
  private func ask(_ browser: Browser, _ tab: DevToolsSession, choose button: String, expect result: String) async throws {
    _ = try await tab.evaluate("ask(); 1")
    let choice = browser.ui.buttons[button]
    try require(choice.appears(within: 20), "No permission prompt with \(button)")
    if let screen = NSScreen.main?.frame {
      XCTAssertTrue(
        screen.contains(choice.frame), "The prompt's \(button) button is off screen at \(choice.frame)")
    }
    choice.click()
    let answered = await Harness.wait(for: 15) {
      try await tab.evaluate("window.permissionResult") as? String == result
    }
    XCTAssertTrue(answered, "Choosing \(button) didn't give \(result)")
  }

  /// Two prompts on one launch, each on its own tab and for its own
  /// permission, so neither's answer reaches the other.
  ///
  /// A site's own permission button, as Google Meet has for the camera, opens
  /// its prompt over the page. It never showed in the native window, and Clair
  /// crashed as the page navigated with it open.
  ///
  /// Then the prompt a script asks for stays on screen with the sidebar shown
  /// and hidden (#93); the second comes from another origin, which hasn't
  /// been asked.
  ///
  /// A runtime test for the engine: Chromium's permission prompts, anchored
  /// in the native window.
  func testPromptsOverThePageAndWithTheSidebarShownAndHidden() async throws {
    let (browser, element) = try await startWithPage("permission-element.html")
    defer { element.close() }
    guard let middle = try await element.evaluate("middle()") as? [Double], middle.count == 2, middle[0] > 60 else {
      throw HarnessError("The page has no permission button")
    }
    // Chromium takes a press on the button only once it has been still a while.
    try await Task.sleep(for: .seconds(1))
    let card = browser.card.frame
    browser.card.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: middle[0], dy: card.height - middle[1])).click()
    // Where macOS has location turned off, as on a hosted runner, the prompt
    // offers its settings instead.
    let choice = browser.ui.buttons.matching(
      NSPredicate(format: "label IN %@", ["Allow this time", "MacOS settings"])
    ).firstMatch
    try require(choice.appears(within: 20), "Pressing the site's button shows no prompt")
    XCTAssertTrue(card.contains(choice.frame), "The site's button's prompt isn't over the page: \(choice.frame) in \(card)")

    try await element.navigate(to: url("counter.html?after"))
    let gone = await Harness.wait(for: 10) { !choice.exists }
    XCTAssertTrue(gone, "The site's button's prompt stays after its page went")
    XCTAssertNotNil(try browser.runningProcessID(), "Clair crashed as the page navigated")

    // A script's prompt, in a new tab, with the sidebar shown.
    let tab = try await browser.open(url("notify.html"))
    defer { tab.close() }
    try await ask(browser, tab, choose: "Allow", expect: "granted")

    // And hidden, from another origin.
    let port = URL(string: fixture.baseURL)?.port ?? 80
    let other = try await browser.open("http://127.0.0.1:\(port)/pages/notify.html")
    defer { other.close() }
    browser.ui.typeKey("s", modifierFlags: .command)
    let hidden = await Harness.wait(for: 10) { !browser.isSidebarInWindow }
    try require(hidden, "Cmd+S didn't hide the sidebar")
    try await ask(browser, other, choose: "Block", expect: "denied")
  }
}
/// Sharing a tab with a page, as in a video call. The picker is skipped: it's
/// Chromium's.
@MainActor
final class TabSharingTests: NativeWindowTestCase {
  /// Chromium stops sharing a tab whose sharing infobar goes, and Clair
  /// dismissed it, so sharing ended as it started. The page now gets the
  /// tab's picture, the tab in front and then behind, no bar shows, and the
  /// tab's row has a ring until the page stops.
  func testSharingATabUntilThePageStops() async throws {
    let (browser, shared) = try await startWithPage(
      "counter.html?shared", arguments: ["--auto-select-tab-capture-source-by-title=Counter shared"])
    let call = try await browser.open(url("share.html"))
    defer {
      shared.close()
      call.close()
    }
    let visible = await Harness.wait(for: 15) { try await browser.visibility(of: call) == "visible" }
    try require(visible, "The sharing page isn't the active tab")
    let ring = browser.element("clair.sharedTabRing")
    XCTAssertFalse(ring.exists, "A row shows the ring before sharing")
    _ = try await call.evaluate("share(); 1")

    // Chromium shows the shared tab.
    let shown = await Harness.wait(for: 20) {
      let state = try await call.evaluate("window.state") as? String
      let visibility = try await browser.visibility(of: shared)
      return state == "live" && visibility == "visible"
    }
    let state = try await call.evaluate("window.state") as? String
    try require(shown, "The tab isn't shared and shown: \(state ?? "no answer")")
    XCTAssertTrue(ring.appears(within: 10), "The shared tab's row shows no ring")
    XCTAssertEqual(ring.label, "This tab is being shared")
    XCTAssertFalse(browser.element("clair.infobar").exists, "A bar shows over the shared tab")

    // Behind the call's tab, the shared tab's changes still arrive.
    guard let row = browser.tabRows.first(where: { $0.label == "Clair sharing page" }) else {
      throw HarnessError("No row for the sharing page: \(browser.tabTitles)")
    }
    row.click()
    let behind = await Harness.wait(for: 15) { try await browser.visibility(of: call) == "visible" }
    try require(behind, "Clicking its row didn't show the sharing page")
    let before = try await call.evaluate("window.frameCount") as? Double ?? 0
    _ = try await shared.evaluate("setInterval(() => { document.body.append('.'); }, 100); 1")
    let plays = await Harness.wait(for: 15) { (try await call.evaluate("window.frameCount") as? Double ?? 0) > before + 5 }
    XCTAssertTrue(plays, "The page doesn't get the shared tab's picture while the tab is behind")

    _ = try await call.evaluate("stop(); 1")
    let gone = await Harness.wait(for: 10) { !ring.exists }
    XCTAssertTrue(gone, "The ring stays after the sharing stopped")
  }
}

/// An extension action's popup.
@MainActor
final class ExtensionActionTests: NativeWindowTestCase {
  /// The popup opens from the action's pinned button, from the Extensions menu,
  /// and from the background script, and its page can open a tab.
  func testOpeningAPopup() async throws {
    let extensionPath = Fixture.directory.appending(path: "extensions/popup-badge").path
    let (browser, tab) = try await startWithPage(arguments: ["--load-extension=\(extensionPath)"])
    defer { tab.close() }
    // The session keeps the background script, which opens the popup last,
    // from going idle: Chromium stops it after 30 seconds, and the test can
    // take longer.
    let worker = try await extensionWorker(browser, named: "Clair Test Action")
    defer { worker.close() }
    let pinned = try browser.pinExtensionFromSiteControls()
    let badge = await Harness.wait(for: 15) { (pinned.value as? String) == "3" }
    XCTAssertTrue(badge, "The pinned action doesn't show its badge")
    // The button keeps its action's title, not the extension's name.
    XCTAssertEqual(pinned.label, "3 badges for this page", "The pinned action's VoiceOver label isn't its title")
    pinned.click()
    let popup = browser.ui.dialogs["clair.extensionPopup"]
    XCTAssertTrue(popup.appears(within: 15), "The action's popup didn't open")
    let session = try await browser.browserSession()
    defer { session.close() }
    let targets = try await session.send("Target.getTargets")
    let infos = targets["targetInfos"] as? [[String: Any]] ?? []
    XCTAssertTrue(
      infos.contains { ($0["url"] as? String)?.hasSuffix("/popup.html") == true },
      "No popup page is loaded")
    let close = popup.buttons[XCUIIdentifierCloseWindow]
    try require(close.appears(within: 10), "The popup window has no close button")
    XCTAssertTrue(close.isEnabled, "The popup window's close button is disabled")
    close.click()
    let closed = await Harness.wait(for: 15) { !popup.exists }
    try require(closed, "The close button didn't close the popup")

    // The Extensions menu.
    let menu = browser.ui.menuBars.menuBarItems["Extensions"]
    try require(menu.appears(within: 30), "The menu bar has no Extensions menu")
    // The menu lists what the window has when it opens, and the extension may
    // still be loading: open it again until it's there. It lists the extension
    // by its name, not its action's title.
    let item = browser.ui.menuItems["Clair Test Action"]
    var listed = false
    for _ in 0..<5 where !listed {
      menu.click()
      listed = item.appears(within: 3)
      if !listed {
        browser.ui.typeKey(.escape, modifierFlags: [])
      }
    }
    try require(listed, "The Extensions menu doesn't list the extension")
    XCTAssertTrue(browser.ui.menuItems["Manage Extensions…"].exists, "The Extensions menu has no Manage Extensions…")
    try browser.choose(item)
    XCTAssertTrue(popup.appears(within: 15), "Choosing the extension didn't open its popup")
    if close.appears(within: 5) {
      close.click()
    }
    let closedAgain = await Harness.wait(for: 15) { !popup.exists }
    try require(closedAgain, "The popup from the Extensions menu didn't close")

    // The background script.
    _ = try await worker.evaluate("chrome.action.openPopup()")
    XCTAssertTrue(popup.appears(within: 15), "chrome.action.openPopup() didn't open the popup")

    // 1Password's Add an account: the tab the page opens closes the popup,
    // which once took the page away before the tab had its URL.
    let open = try await session.send("Target.getTargets")["targetInfos"] as? [[String: Any]] ?? []
    let page = try XCTUnwrap(
      open.first { ($0["url"] as? String)?.hasSuffix("/popup.html") == true }?["targetId"] as? String,
      "The reopened popup has no page")
    let popupPage = try await browser.session(onTarget: page)
    defer { popupPage.close() }
    // From a timer, since the popup goes before it could answer.
    _ = try await popupPage.evaluate("setTimeout(() => window.open('\(url("link.html"))'), 0); 1")
    // The page's title, since the URL already shows while the page loads.
    let loaded = await browser.waitForTabs { $0.contains("Clair link page") }
    XCTAssertTrue(loaded, "The tab the popup opened with window.open() didn't load its page")
    let gone = await Harness.wait(for: 15) { !popup.exists }
    XCTAssertTrue(gone, "The popup stayed open over the tab it opened")
  }

  /// A popup that closes its own window while it loads goes with the window,
  /// and the browser keeps running.
  func testPopupThatClosesItsWindowWhileLoading() async throws {
    let extensionPath = Fixture.directory.appending(path: "extensions/popup-closes-window").path
    let (browser, tab) = try await startWithPage(arguments: ["--load-extension=\(extensionPath)"])
    defer { tab.close() }
    let worker = try await extensionWorker(browser, named: "Clair Test Closing Popup")
    defer { worker.close() }
    let windowCount = "chrome.windows.getAll().then(all => all.length)"
    let before = try await worker.evaluate(windowCount) as? Int
    // The page's close request and the end of its first load reach the browser
    // back to back; a few rounds make sure that order comes up.
    for round in 1...5 {
      let result = try await worker.evaluate(
        """
        (async () => {
          const opened = await chrome.windows.create({url: 'about:blank', focused: true});
          await chrome.action.setPopup({popup: 'popup.html?window=' + opened.id});
          // A new window takes a moment to become the active one.
          for (let attempt = 0; attempt < 50; attempt++) {
            try {
              await chrome.action.openPopup({windowId: opened.id});
              return 'shown';
            } catch (error) {
              if (!error.message.includes('inactive window')) {
                return error.message;
              }
            }
            await new Promise(resolve => setTimeout(resolve, 100));
          }
          return 'never active';
        })()
        """) as? String
      XCTAssertEqual(result, "Failed to open popup.", "Round \(round): the popup outlived its window")
      let closed = await Harness.wait(for: 15) {
        try await worker.evaluate(windowCount) as? Int == before
      }
      try require(closed, "Round \(round): the popup didn't close its window")
      XCTAssertNotNil(try browser.runningProcessID(), "Round \(round): Clair quit")
    }
    let answer = try await tab.evaluate("1 + 1") as? Int
    XCTAssertEqual(answer, 2, "The first window's tab stopped answering")
  }
}

/// The downloads button and list. Runtime tests for the engine, which reports the
/// downloads and keeps track of their files, and for what a relaunch reads back.
@MainActor
final class DownloadsTests: NativeWindowTestCase {
  func testDownloadsButtonShowsProgressAndUnseenDownloads() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let folder = browser.workDirectory.appending(path: "downloads")
    let downloads = try await browser.allowDownloads(to: folder)
    defer { downloads.close() }

    // The progress is the whole app's, as on the Dock: an incognito window,
    // another profile, shows the regular window's download too.
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let opened = await Harness.wait(for: 30) {
      browser.ui.nativeWindowQuery.count >= 2
    }
    try require(opened, "No incognito window opened")
    // The one with the "Incognito" badge, found as
    // testWhichWindowsAreNativeAndTheMenuBar finds it.
    let incognito = browser.ui.windows.containing(.staticText, identifier: "Incognito").firstMatch
    try require(incognito.appears(within: 10), "The new window has no incognito badge")
    _ = try await tab.evaluate("location.href = '/slow-download'; 1")
    let incognitoButton = browser.element("clair.downloads", in: incognito)
    let shared = await Harness.wait(for: 30) { (incognitoButton.value as? String)?.hasSuffix("%") == true }
    XCTAssertTrue(shared, "The incognito window doesn't show the other profile's download")
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await Harness.wait(for: 15) {
      browser.ui.nativeWindowQuery.count == 1
    }
    try require(closed, "The incognito window didn't close")

    let button = browser.element("clair.downloads")
    try require(button.appears(within: 30), "No downloads button appeared")
    let progress = await Harness.wait(for: 30) { (button.value as? String)?.hasSuffix("%") == true }
    XCTAssertTrue(progress, "The downloads button shows no progress")
    _ = try await URLSession.shared.data(from: URL(string: "\(fixture.baseURL)/slow-download/finish")!)

    let slow = folder.appending(path: "slow.bin")
    let done = await Harness.wait(for: 30) { FileManager.default.fileExists(atPath: slow.path) }
    try require(done, "The slow download didn't finish")
    // It moves to another folder under another name, and the file that comes
    // after it goes.
    let moved = folder.appending(path: "Moved files/renamed.bin")
    try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.moveItem(at: slow, to: moved)
    let deleted = folder.appending(path: "clair.txt")
    _ = try await tab.evaluate("location.href = '/download/clair.txt'; 1")
    let saved = await Harness.wait(for: 30) { FileManager.default.fileExists(atPath: deleted.path) }
    try require(saved, "The second download didn't finish")
    // The button's mark for an unseen download is part of the button, which
    // says "New" as its value.
    let unseen = await Harness.wait(for: 30) { (button.value as? String) == "New" }
    XCTAssertTrue(unseen, "The finished download isn't marked")
    // Saved as many apps do, with a new file in the old one's place.
    try Data("Edited".utf8).write(to: deleted, options: .atomic)
    try await browser.openDownloads(count: 2, "One file moved and one was edited")
    let seen = await Harness.wait(for: 15) { (button.value as? String) != "New" }
    XCTAssertTrue(seen, "Opening the list didn't clear the mark")
    try FileManager.default.removeItem(at: deleted)
    try await browser.openDownloads(count: 1, "One file is there and one is gone")
    XCTAssertTrue(
      browser.downloadRows[0].label.hasPrefix("renamed.bin"),
      "The list doesn't show the moved file alone, by its present name: \(browser.downloadRows[0].label)")

    // The newest file that's still there is in Finder at a click, wherever it
    // is, after a relaunch too, when the list has none of it.
    try await browser.relaunch()
    let again = browser.element("clair.downloads")
    try require(again.appears(within: 30), "No downloads button appeared after the relaunch")
    again.click()
    let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
    let revealed = await Harness.wait(for: 20) { finder.windows["Moved files"].exists }
    XCTAssertTrue(revealed, "Finder doesn't show the moved file's folder")
    if revealed { finder.windows["Moved files"].buttons[XCUIIdentifierCloseWindow].click() }
  }
}

/// The sidebar's footer: its plus menu, Clair's own popover (sidebar spec,
/// "Keys in the plus menu" and "Closing the plus menu").
@MainActor
final class SidebarFooterTests: NativeWindowTestCase {
  func testThePlusMenusKeysAndClicks() async throws {
    let (browser, first) = try await startWithPage("index.html?first")
    defer { first.close() }
    let listedFirst = await Harness.wait(for: 15) { !browser.tabRows.isEmpty }
    try require(listedFirst, "The sidebar lists no tab")
    let count = browser.tabRows.count
    let second = try await browser.open(url("index.html?second"))
    defer { second.close() }
    let listed = await Harness.wait(for: 15) { browser.tabRows.count == count + 1 }
    try require(listed, "The sidebar doesn't list the second tab")
    let shown = await Harness.wait(for: 15) { try await browser.visibility(of: second) == "visible" }
    try require(shown, "The second tab isn't shown")
    let plus = browser.element("clair.footerNew")
    let newTab = browser.plusMenuRow("newTab")
    func openPopover() async throws {
      plus.click()
      try require(newTab.appears(within: 5), "The plus button opened no popover")
    }
    func popoverClosed() async -> Bool { await Harness.wait(for: 10) { !newTab.exists } }

    // Esc gives the keyboard back to the page's field it was in.
    browser.cardPoint(0.5, 0.8).click()
    let pageHasKeyboard = await Harness.wait(for: 10) {
      try await second.evaluate("document.hasFocus()") as? Bool == true
    }
    try require(pageHasKeyboard, "A click in the page didn't give it the keyboard")
    _ = try await second.evaluate(
      "document.body.insertAdjacentHTML('beforeend', '<input id=note>'); document.getElementById('note').focus()")
    browser.ui.typeText("a")
    let before = await Harness.wait(for: 10) {
      try await second.evaluate("document.getElementById('note').value") as? String == "a"
    }
    try require(before, "Before the popover, typing didn't reach the page's field")
    try await openPopover()
    browser.ui.typeKey(.escape, modifierFlags: [])
    let escaped = await popoverClosed()
    XCTAssertTrue(escaped, "Esc didn't close the popover")
    browser.ui.typeText("hi")
    let typed = await Harness.wait(for: 10) {
      try await second.evaluate("document.getElementById('note').value") as? String == "ahi"
    }
    let value = try await second.evaluate("document.getElementById('note').value") as? String
    XCTAssertTrue(typed, "After Esc, typing didn't reach the page's field, which holds \(value ?? "nothing")")

    // A click on another tab's row only closes the popover.
    let active = browser.activeRow
    try await openPopover()
    let other = try XCTUnwrap(browser.tabRows.first { !$0.isSelected }, "No row of a tab that isn't shown")
    other.click()
    let closedByTheRow = await popoverClosed()
    XCTAssertTrue(closedByTheRow, "A click on a tab's row didn't close the popover")
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.activeRow, active, "The click that closed the popover also showed the tab")

    // New Tab is highlighted as it opens: Return opens the command bar.
    try await openPopover()
    browser.ui.typeKey(.return, modifierFlags: [])
    let field = browser.element("clair.commandBarField")
    XCTAssertTrue(field.appears(within: 10), "Return in the plus menu didn't open the command bar")
    let closedByReturn = await popoverClosed()
    XCTAssertTrue(closedByReturn, "Return didn't close the popover")
  }
}

/// The tab list and where new tabs go.
@MainActor
final class TabListTests: NativeWindowTestCase {
  func testSelectingClosingNewTabsAndReordering() async throws {
    let browser = try await startBrowser()
    var tabs: [DevToolsSession] = []
    for index in 1...5 {
      tabs.append(try await browser.open(url("index.html?\(index)")))
    }
    defer { tabs.forEach { $0.close() } }
    browser.ui.activate()
    let five = await browser.waitForTabs { $0.filter { $0 == "Clair runtime test page" }.count >= 5 }
    try require(five, "The sidebar doesn't list five tabs: \(browser.tabTitles)")
    let count = browser.tabRows.count

    // Selecting: the newest tab is at the top, so the third row is tab 3.
    browser.tabRows[2].click()
    let selected = await Harness.wait(for: 15) { try await browser.visibility(of: tabs[2]) == "visible" }
    XCTAssertTrue(selected, "Clicking a row didn't select its tab")

    // Closing with the row's button.
    let row = browser.tabRows[1]
    row.hover()
    let close = browser.element("clair.tabClose", in: row)
    try require(close.appears(within: 10), "Hovering a row shows no close button")
    close.click()
    let closed = await browser.waitForTabs { $0.count == count - 1 }
    XCTAssertTrue(closed, "The close button didn't close the tab")

    // Dragging the third row, tab 2 now, above the first makes it tab 1:
    // Cmd+1 shows its page, where it would show tab 5's had nothing moved.
    let rows = browser.tabRows
    browser.heldDrag(
      from: rows[2].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
      to: rows[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
    try await Task.sleep(for: .seconds(1))
    browser.ui.typeKey("1", modifierFlags: .command)
    let first = browser.tabRows.first
    let isFirstSelected = await Harness.wait(for: 15) { first?.isSelected == true }
    XCTAssertTrue(isFirstSelected, "Cmd+1 didn't select the first row")
    let movedShows = await Harness.wait(for: 15) { try await browser.visibility(of: tabs[1]) == "visible" }
    XCTAssertTrue(movedShows, "Cmd+1 didn't show the tab dragged to the top")
  }

  /// Where a link's new tab goes, in the background and in the foreground,
  /// on one launch: the second half starts from a page of links of its own,
  /// `links.html?F`, opened at the top, so the first half's tabs are only
  /// rows below it. `links.html?<name>` is titled by its name and links to
  /// its children: root to A, B and C, any other to <name>1, 2 and 3.
  ///
  /// sidebar, "Links opened in the background": a link Cmd-clicked in a tab
  /// opens below it, after the tabs opened from it before and those opened
  /// from them, in the order they were clicked, and the tab stays active.
  ///
  /// sidebar, "Links opened in a new foreground tab": a link that opens a
  /// new active tab, as a `target="_blank"` one does, opens directly below
  /// the tab it was clicked in, before the tabs opened from that one in the
  /// background, and counts as one of them for its next links.
  ///
  /// A runtime test for the engine: only it opens a link's tab, in the
  /// background or the foreground.
  func testLinksOpenedInTheBackgroundAndTheForegroundFollowTheirTab() async throws {
    let browser = try await startBrowser()
    var tabs: [DevToolsSession] = []
    for index in 1...2 {
      tabs.append(try await browser.open(url("index.html?\(index)")))
    }
    let root = try await browser.open(url("links.html"))
    defer {
      tabs.forEach { $0.close() }
      root.close()
    }
    browser.ui.activate()
    let listed = await browser.waitForTabs { $0.first == "root" && $0.count >= 3 }
    try require(listed, "The page of links isn't first: \(browser.tabTitles)")
    try await select("root", root, in: browser)
    let others = Array(browser.tabTitles.dropFirst())

    // In the background. Real clicks, with CDP's modifier bits (4 is Meta,
    // the Command key): Chromium opens a scripted click's background tab in
    // the foreground.
    try await root.click("link-A", modifiers: 4)
    try await root.click("link-B", modifiers: 4)
    try await expectTabs(["root", "A", "B"] + others, in: browser, "Two links from root")
    let stillActive = try await browser.visibility(of: root)
    XCTAssertEqual(stillActive, "visible", "The links' tab didn't stay active")

    // A tab opened in the background opens its own below it, before B.
    let a = try await browser.session(endingWith: "?A")
    defer { a.close() }
    try await select("A", a, in: browser)
    try await a.click("link-1", modifiers: 4)
    try await expectTabs(["root", "A", "A1", "B"] + others, in: browser, "A link from A")

    // Root's next one follows all of them.
    try await select("root", root, in: browser)
    try await root.click("link-C", modifiers: 4)
    try await expectTabs(["root", "A", "A1", "B", "C"] + others, in: browser, "Another link from root")

    // In the foreground, from F, a new page of links at the top.
    let f = try await browser.open(url("links.html?F"))
    defer { f.close() }
    let atTop = await browser.waitForTabs { $0.first == "F" }
    try require(atTop, "The second page of links isn't first: \(browser.tabTitles)")
    try await select("F", f, in: browser)
    let below = Array(browser.tabTitles.dropFirst())

    try await f.click("link-1", modifiers: 4)
    try await expectTabs(["F", "F1"] + below, in: browser, "A link from F in the background")

    // A plain click on a target="_blank" link: the new tab is active, right
    // below F rather than at the top.
    try await f.click("blank-2")
    try await expectTabs(["F", "F2", "F1"] + below, in: browser, "A link from F in a new tab")
    let f2 = try await browser.session(endingWith: "?F2")
    defer { f2.close() }
    let active = await Harness.wait(for: 15) { try await browser.visibility(of: f2) == "visible" }
    XCTAssertTrue(active, "The link's new tab isn't active")

    // From that tab, its own goes right below it.
    try await f2.click("blank-1")
    try await expectTabs(["F", "F2", "F21", "F1"] + below, in: browser, "A link from F2 in a new tab")

    // F's next link in the background follows all of them.
    try await select("F", f, in: browser)
    try await f.click("link-3", modifiers: 4)
    try await expectTabs(["F", "F2", "F21", "F1", "F3"] + below, in: browser, "Another link from F")
  }
  /// Clicks the row titled `title` and waits for its page to show.
  private func select(_ title: String, _ page: DevToolsSession, in browser: Browser) async throws {
    let listed = await browser.waitForTabs { $0.contains(title) }
    try require(listed, "No row is titled \(title): \(browser.tabTitles)")
    try XCTUnwrap(browser.tabRow(title)).click()
    let shown = await Harness.wait(for: 15) { try await browser.visibility(of: page) == "visible" }
    try require(shown, "Clicking the row \(title) didn't select its tab")
  }

  private func expectTabs(
    _ titles: [String], in browser: Browser, _ step: String
  ) async throws {
    let matched = await browser.waitForTabs { $0 == titles }
    try require(matched, "\(step): the rows are \(browser.tabTitles), not \(titles)")
  }
}

/// Hiding, revealing and Save Page As.
@MainActor
final class SidebarHidingTests: NativeWindowTestCase {
  /// Cmd+S hides the sidebar without saving the page, resting at the leading
  /// edge reveals it over the page without resizing the page (#93), Cmd+S
  /// brings it back, and Shift+Cmd+S saves.
  func testHidingAndRevealingTheSidebar() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }
    let window = browser.nativeWindow.frame
    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("s", modifierFlags: .command)
    let hidden = await Harness.wait(for: 10) {
      abs(browser.card.frame.minX - window.minX - 10) <= 2 && !browser.isSidebarInWindow
    }
    try require(hidden, "Cmd+S didn't hide the sidebar and widen the card")
    try await Task.sleep(for: .seconds(1))
    XCTAssertFalse(browser.ui.sheets.firstMatch.exists, "Cmd+S opened a save panel")

    let width = try await tab.innerWidth
    browser.nativeWindow.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
      .withOffset(CGVector(dx: 2, dy: 0)).hover()
    let revealed = await Harness.wait(for: 10) { browser.isSidebarInWindow }
    XCTAssertTrue(revealed, "Resting at the leading edge didn't reveal the sidebar")
    let after = try await tab.innerWidth
    XCTAssertEqual(after, width, accuracy: 1, "Revealing the sidebar resized the page")
    // Leave the edge, so the revealed sidebar slides away again.
    browser.cardPoint(0.5, 0.5).hover()
    _ = await Harness.wait(for: 5) { !browser.isSidebarInWindow }

    browser.ui.typeKey("s", modifierFlags: .command)
    // The sidebar comes back into the tree as it shows: read it only then.
    let shown = await Harness.wait(for: 10) {
      guard browser.isSidebarInWindow, let sidebar = try? browser.sidebar.snapshot(),
        let card = try? browser.card.snapshot()
      else { return false }
      return abs(card.frame.minX - sidebar.frame.maxX) <= 2
    }
    XCTAssertTrue(shown, "Cmd+S didn't bring the sidebar back")

    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("s", modifierFlags: [.command, .shift])
    let saving =
      browser.ui.sheets.firstMatch.appears(within: 10)
      || browser.ui.dialogs.firstMatch.appears(within: 5)
    XCTAssertTrue(saving, "Shift+Cmd+S opened no save panel")
    browser.ui.typeKey(.escape, modifierFlags: [])
  }
}

/// The command bar.
@MainActor
final class CommandBarTests: NativeWindowTestCase {
  private func openCommandBar(_ browser: Browser, _ key: String) throws -> XCUIElement {
    browser.ui.typeKey(key, modifierFlags: .command)
    let field = browser.element("clair.commandBarField")
    try require(field.takesKeyboard(within: 10), "Cmd+\(key.uppercased()) didn't open the command bar")
    return field
  }

  /// Cmd+T opens a typed URL as the first, active row; Cmd+L navigates the
  /// current tab; a Switch to Tab suggestion activates the open tab;
  /// Command+Return and Option+Return open pages behind and beside it; and a
  /// visited page's row shows its favicon (command-bar spec, "Favicon"). The
  /// favicon page's is a magenta square, which no kind's icon or row
  /// background is.
  ///
  /// A runtime test for the engine: Chromium's autocomplete, history and
  /// favicon database feed the rows.
  func testOpeningURLsSwitchingTabsAndFavicons() async throws {
    let (browser, first) = try await startWithPage("index.html?open")
    defer { first.close() }
    let count = browser.tabRows.count
    let typed = try openCommandBar(browser, "t")
    typed.paste(url("index.html?typed"))
    typed.typeText("\n")
    let opened = await Harness.wait(for: 15) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?typed") }
    }
    try require(opened, "The typed URL didn't open")
    let listed = await browser.waitForTabs { $0.count == count + 1 }
    XCTAssertTrue(listed, "The new tab isn't in the sidebar")
    XCTAssertTrue(browser.tabRows.first?.isSelected == true, "The new tab isn't first and active")

    let tabs = try await browser.pageTargets().count
    let edited = try openCommandBar(browser, "l")
    edited.typeKey("a", modifierFlags: .command)
    edited.paste(url("index.html?edited"))
    edited.typeText("\n")
    let navigated = await Harness.wait(for: 15) {
      let urls = try await browser.pageTargets().map(\.url)
      return urls.contains { $0.hasSuffix("?edited") } && !urls.contains { $0.hasSuffix("?typed") }
    }
    XCTAssertTrue(navigated, "Cmd+L didn't navigate the current tab")
    let afterEdit = try await browser.pageTargets().count
    XCTAssertEqual(afterEdit, tabs, "Cmd+L created a tab")

    let field = try openCommandBar(browser, "t")
    field.paste(url("index.html?open"))
    let row = browser.ui.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == 'clair.suggestion' AND label CONTAINS 'Switch to Tab'")
    ).firstMatch
    try require(row.appears(within: 15), "No Switch to Tab suggestion")
    row.click()
    let switched = await Harness.wait(for: 15) { try await browser.visibility(of: first) == "visible" }
    XCTAssertTrue(switched, "Choosing Switch to Tab didn't activate the open tab")
    let afterSwitch = try await browser.pageTargets().count
    XCTAssertEqual(afterSwitch, tabs, "Switch to Tab created a tab")

    // Command+Return opens a page behind this one, and the bar stays for
    // another: Option+Return, on a list the arrow keys held, puts it beside.
    let several = try openCommandBar(browser, "t")
    several.paste(url("index.html?behind"))
    several.typeKey(.return, modifierFlags: .command)
    let behind = await browser.waitForTarget("?behind")
    try require(behind, "Command+Return opened no page")
    XCTAssertTrue(several.exists, "Command+Return closed the command bar")
    let stillShown = try await browser.visibility(of: first)
    XCTAssertEqual(stillShown, "visible", "Command+Return's tab took the page's place")
    several.typeKey("a", modifierFlags: .command)
    several.paste(url("index.html?beside"))
    let listed2 = await Harness.wait(for: 15) {
      browser.ui.descendants(matching: .any).matching(
        NSPredicate(format: "identifier == 'clair.suggestion' AND label CONTAINS '?beside'")
      ).count > 0
    }
    try require(listed2, "The typed URL isn't listed")
    several.typeKey(.downArrow, modifierFlags: [])
    several.typeKey(.upArrow, modifierFlags: [])
    XCTAssertEqual(several.value as? String, url("index.html?beside"), "The first row didn't put back the typed URL")
    several.typeKey(.return, modifierFlags: .option)
    let beside = await browser.waitForTarget("?beside")
    try require(beside, "Option+Return opened no page")
    let split = await Harness.wait(for: 10) { browser.element("clair.splitRow").exists }
    XCTAssertTrue(split, "Option+Return made no split")
    let bothShown = try await browser.visibility(of: first)
    XCTAssertEqual(bothShown, "visible", "The page left the split")

    // A visited page's row shows its favicon. The page is the active tab, so
    // its row is a history row, not a Switch to Tab one.
    let page = try await browser.open(url("favicon.html"))
    defer { page.close() }
    let pageShown = await Harness.wait(for: 15) { try await browser.visibility(of: page) == "visible" }
    try require(pageShown, "The favicon page isn't the active tab")
    // The favicon reaches the database some time after the page loads, so
    // reopen the bar until the row shows it.
    let shown = await Harness.wait(for: 30) {
      let field = try self.openCommandBar(browser, "t")
      defer { browser.ui.typeKey(.escape, modifierFlags: []) }
      field.typeText("favicon.html")
      // A history row reads as the page's title.
      let row = browser.ui.descendants(matching: .any).matching(
        NSPredicate(format: "identifier == 'clair.suggestion' AND label BEGINSWITH 'Clair favicon test page'")
      ).firstMatch
      guard row.appears(within: 10) else { return false }
      return await Harness.wait(for: 3) { Self.showsMagenta(row.screenshot().image, within: 40) }
    }
    XCTAssertTrue(shown, "The favicon page's row doesn't show its favicon")
  }
}

/// Turning the toolbar on and off.
@MainActor
final class ToolbarTests: NativeWindowTestCase {
  /// Every native window, by its frame (SharedTabsTests' `NativeWindow`).
  private func windows(_ browser: Browser) -> [XCUIElement] {
    browser.ui.nativeWindowQuery.allElementsBoundByIndex
  }

  private func toolbarShows(in window: XCUIElement) -> Bool {
    window.descendants(matching: .any).matching(identifier: "clair.toolbar").firstMatch.exists
  }

  private func sidebarHasURLField(in window: XCUIElement) -> Bool {
    let sidebar = window.descendants(matching: .any).matching(identifier: "clair.sidebar").firstMatch
    return sidebar.descendants(matching: .any).matching(identifier: "clair.urlField").firstMatch.exists
  }

  /// Waits until every native window shows the toolbar, or none does with
  /// the sidebar's URL field back.
  private func waitForToolbar(_ shown: Bool, in browser: Browser) async -> Bool {
    await Harness.wait(for: 10) {
      let all = self.windows(browser)
      return all.count >= 2
        && all.allSatisfy { self.toolbarShows(in: $0) == shown && self.sidebarHasURLField(in: $0) == !shown }
    }
  }

  /// Shift+Cmd+D hides the toolbar in both windows and opens no bookmark UI;
  /// View's item then reads Show Toolbar, and the keys bring it back. Then,
  /// with the toolbar back as the launch showed it, choosing Sidebar on
  /// Settings › General moves the controls into the sidebar of every window,
  /// and Toolbar brings them back. First, the toolbar takes the colour of its
  /// page as each loads, and of one that loaded in the background once it
  /// shows (`page-toolbar`, "The toolbar takes the page's colour").
  ///
  /// A runtime test for the engine: Chromium's Shift+Cmd+D, which Clair
  /// takes from its bookmark command, a preference reaching every window
  /// of the running app, and the engine's copy of what a page shows.
  func testTogglingTheToolbarWithTheKeysAndInSettings() async throws {
    let (browser, tab) = try await startWithPage()
    defer { tab.close() }

    let magenta = "data:text/html,<title>Magenta</title><body style='background:%23ff00ff'>"
    func toolbarIsMagenta() -> Bool {
      Self.showsMagenta(browser.element("clair.toolbar").screenshot().image, within: 60)
    }
    try await tab.navigate(to: magenta)
    let taken = await Harness.wait(for: 10) { toolbarIsMagenta() }
    XCTAssertTrue(taken, "The toolbar didn't take the page's colour")
    try await tab.navigate(to: url("index.html?white"))
    let white = await Harness.wait(for: 10) { !toolbarIsMagenta() }
    XCTAssertTrue(white, "The toolbar kept the last page's colour")
    let session = try await browser.browserSession()
    defer { session.close() }
    try await session.send("Target.createTarget", ["url": magenta, "background": true])
    let listed = await browser.waitForTabs { $0.contains("Magenta") }
    try require(listed, "The background tab isn't in the sidebar: \(browser.tabTitles)")
    XCTAssertFalse(toolbarIsMagenta(), "The toolbar took a background tab's colour")
    browser.tabRows.first { $0.label == "Magenta" }?.click()
    let shownLater = await Harness.wait(for: 10) { toolbarIsMagenta() }
    XCTAssertTrue(shownLater, "The toolbar didn't take the colour of a page that loaded in the background")

    let other = try await browser.open(url("index.html?second"), newWindow: true)
    defer { other.close() }
    let both = await waitForToolbar(true, in: browser)
    try require(both, "Two windows don't both show the toolbar")
    let windowCount = browser.ui.windows.count

    browser.cardPoint(0.5, 0.5).click()
    browser.ui.typeKey("d", modifierFlags: [.command, .shift])
    let hidden = await waitForToolbar(false, in: browser)
    XCTAssertTrue(hidden, "Shift+Cmd+D didn't move the controls into every window's sidebar")
    try await Task.sleep(for: .seconds(1))
    XCTAssertEqual(browser.ui.windows.count, windowCount, "Shift+Cmd+D opened a window")
    XCTAssertFalse(browser.ui.sheets.firstMatch.exists, "Shift+Cmd+D opened a sheet")
    XCTAssertFalse(browser.ui.dialogs.firstMatch.exists, "Shift+Cmd+D opened a bookmark dialog")

    browser.ui.menuBars.menuBarItems["View"].click()
    XCTAssertTrue(
      browser.ui.menuBars.menuItems["Show Toolbar"].appears(within: 5), "View doesn't offer Show Toolbar")
    browser.ui.typeKey(.escape, modifierFlags: [])

    browser.ui.typeKey("d", modifierFlags: [.command, .shift])
    let shown = await waitForToolbar(true, in: browser)
    // Settings starts from the toolbar shown.
    try require(shown, "Shift+Cmd+D again didn't bring the toolbar back")

    // The Location bar row of Settings › General.
    browser.ui.typeKey(",", modifierFlags: .command)
    let general = browser.ui.windows["General"]
    try require(general.appears(within: 15), "Settings didn't open on General")
    let row = general.descendants(matching: .any).matching(identifier: "clair.locationBar").firstMatch
    try require(row.appears(within: 10), "General has no Location bar row")
    XCTAssertEqual(row.label, "Location bar", "The row's group isn't labelled Location bar")
    let toolbar = general.descendants(matching: .any).matching(identifier: "clair.locationBar.toolbar").firstMatch
    let sidebar = general.descendants(matching: .any).matching(identifier: "clair.locationBar.sidebar").firstMatch
    XCTAssertTrue(toolbar.isSelected, "Toolbar isn't the chosen layout with the toolbar shown")
    XCTAssertFalse(sidebar.isSelected, "Sidebar is chosen with the toolbar shown")

    _ = await Harness.wait(for: 5) { sidebar.isHittable }
    sidebar.click()
    let moved = await waitForToolbar(false, in: browser)
    XCTAssertTrue(moved, "Choosing Sidebar didn't move the controls into every window's sidebar")
    let chosen = await Harness.wait(for: 5) { sidebar.isSelected && !toolbar.isSelected }
    XCTAssertTrue(chosen, "Sidebar isn't marked chosen")

    // The windows lay out again as the controls move; wait for the row to
    // take clicks.
    _ = await Harness.wait(for: 5) { toolbar.isHittable }
    toolbar.click()
    let back = await waitForToolbar(true, in: browser)
    XCTAssertTrue(back, "Choosing Toolbar didn't bring the toolbar back")
  }
}
