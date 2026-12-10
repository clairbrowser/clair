// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The runtime suite (change 1 design D12). tests/runtime/run.sh prepares the
/// packages, test appcasts and web server, and retries a failed test once.
@MainActor
class RuntimeTestCase: XCTestCase {
  var fixture: Fixture!
  var browser: Browser?

  override func setUp() async throws {
    // A failed assertion must not stop an async test: XCTest would raise an
    // exception through the continuation and hang until its time allowance runs
    // out. Steps that later ones depend on use require(), which throws instead.
    fixture = try Fixture.load()
    try Harness.reset()
  }

  override func tearDown() async throws {
    browser?.cleanUp()
    browser = nil
    try Harness.reset()
  }

  func startBrowser(
    defaultDataDirectory: Bool = false, feed: String? = nil, idleSeconds: Int = 3600,
    arguments: [String] = [], searchSuggestions: Bool = false, environment: [String: String] = [:],
    waitsForPage: Bool = true
  ) async throws -> Browser {
    let browser = try Browser(defaultDataDirectory: defaultDataDirectory)
    self.browser = browser
    try await browser.start(
      feed: feed, idleSeconds: idleSeconds, arguments: arguments, searchSuggestions: searchSuggestions,
      environment: environment, waitsForPage: waitsForPage)
    return browser
  }

  var page: String { "\(fixture.baseURL)/pages/index.html" }
  var upToDateFeed: String { "\(fixture.baseURL)/up-to-date/appcast.xml" }
  var updateFeed: String { "\(fixture.baseURL)/update/appcast.xml" }

  /// Keeps Sparkle from checking on its own, so the check under test is the
  /// one the menu item starts.
  func skipAutomaticCheck() throws {
    try Harness.run(
      "/usr/bin/defaults",
      ["write", Harness.bundleID, "SULastCheckTime", "-date", "\(Date.now.description)"])
  }
}

@MainActor
final class AppTests: RuntimeTestCase {
  /// Launches, renders a local page, and has no ungoogled-chromium first run
  /// page: a first run doesn't open it, and its URL doesn't load
  /// (no-first-run-page.patch).
  func testLaunchWithoutTheFirstRunPage() async throws {
    // Overrides the harness's --no-first-run. A first run shows onboarding,
    // and the first window opens on Get Started (add-onboarding).
    let browser = try await startBrowser(arguments: ["--force-first-run"], waitsForPage: false)
    try await browser.finishOnboarding()
    XCTAssertTrue(
      browser.ui.menuBars.menuBarItems["View"].waitForExistence(timeout: 30), "Clair shows no menu bar")
    // Chromium opens its first run tabs with the first window.
    try await Task.sleep(for: .seconds(2))
    let firstRunTabs = try await browser.pageTargets().filter { $0.url.contains("ungoogled-first-run") }
    XCTAssertTrue(firstRunTabs.isEmpty, "A first run opened \(firstRunTabs.map(\.url))")

    let tab = try await browser.open(page)
    defer { tab.close() }
    let height = try await tab.evaluate(
      "document.getElementById('rendered').getBoundingClientRect().height")
    XCTAssertGreaterThan(height as? Double ?? 0, 0, "The test page has no rendered text")
    let shot = try await tab.send("Page.captureScreenshot")
    XCTAssertFalse(shot["data"] as? String ?? "" == "", "The page has no pixels")
    XCTAssertTrue(browser.ui.windows.firstMatch.waitForExistence(timeout: 30), "Clair shows no window")

    let result = try await tab.send("Page.navigate", ["url": "chrome://ungoogled-first-run"])
    XCTAssertNotNil(result["errorText"], "chrome://ungoogled-first-run loaded: \(result)")
  }

  /// A first launch opens its own tab and no other, in English: the language
  /// and region are preferences, not arguments Chromium would open as tabs
  /// (add-localization-support D13).
  func testFirstLaunchOpensOnlyItsOwnTabInEnglish() async throws {
    let browser = try await startBrowser()
    XCTAssertTrue(
      browser.ui.menuBars.menuBarItems["View"].waitForExistence(timeout: 30), "Chromium's menus aren't in English")
    // Chromium opens its command line's URLs with the first tab.
    try await Task.sleep(for: .seconds(2))
    let pages = try await browser.pageTargets()
    XCTAssertEqual(pages.count, 1, "Clair opened more than its own tab: \(pages.map(\.url))")
  }

  func testApplicationMenu() async throws {
    let browser = try await startBrowser(feed: upToDateFeed)
    browser.ui.activate()
    let clair = browser.ui.menuBars.menuBarItems["Clair"]
    try require(clair.waitForExistence(timeout: 30), "There's no Clair menu")
    clair.click()
    for title in ["About Clair", "Hide Clair", "Quit Clair", "Check for Updates…"] {
      XCTAssertTrue(
        browser.clairMenuItem(titled: title).waitForExistence(timeout: 10),
        "The Clair menu has no \(title) item")
    }

    // Settings… opens Clair's own window, not a chrome://settings tab.
    let settings = browser.clairMenuItem(titled: "Settings…")
    try require(settings.waitForExistence(timeout: 10), "The Clair menu has no Settings… item")
    let items = browser.ui.menuBars.menuItems
    XCTAssertEqual(items.matching(NSPredicate(format: "title == %@", "Settings…")).count, 1)
    XCTAssertEqual(items.matching(NSPredicate(format: "title BEGINSWITH %@", "Preferences")).count, 0)
    settings.click()
    let window = browser.ui.windows["General"]
    try require(window.waitForExistence(timeout: 10), "Settings… opened no window titled General")
    for page in ["General", "Advanced"] {
      XCTAssertTrue(
        window.toolbars.descendants(matching: .any)[page].exists, "The Settings window has no \(page) page")
    }
    let settingsTabs = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://settings") }
    XCTAssertTrue(settingsTabs.isEmpty, "Settings… opened \(settingsTabs.map(\.url))")
  }

  func testUsesClairsDataDirectoryAndKeychainItem() async throws {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let support = home.appending(path: "Library/Application Support")
    let browser = try await startBrowser(defaultDataDirectory: true, feed: upToDateFeed)
    // Saving a cookie makes Chromium fetch its storage key.
    let tab = try await browser.open(page)
    defer { tab.close() }
    _ = try await tab.evaluate("document.cookie = 'clair=1; max-age=3600'; document.cookie")

    let profile = support.appending(path: "Clair/Default")
    let hasProfile = await Harness.wait(for: 60) {
      FileManager.default.fileExists(atPath: profile.path)
    }
    XCTAssertTrue(hasProfile, "No profile at \(profile.path)")
    XCTAssertTrue(
      FileManager.default.fileExists(atPath: home.appending(path: "Library/Caches/Clair").path),
      "No ~/Library/Caches/Clair")
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: support.appending(path: "Chromium").path),
      "Clair created a Chromium data directory")

    let hasItem = await Harness.wait(for: 60) {
      try Harness.run("/usr/bin/security", ["find-generic-password", "-s", "Clair Safe Storage"]).status == 0
    }
    XCTAssertTrue(hasItem, "No \"Clair Safe Storage\" keychain item")
    let chromiumItem = try Harness.run(
      "/usr/bin/security", ["find-generic-password", "-s", "Chromium Safe Storage"])
    XCTAssertNotEqual(chromiumItem.status, 0, "A \"Chromium Safe Storage\" keychain item exists")

    // A service name that isn't in the binary can't be read either.
    let framework = browser.appPath.appending(
      path: "Contents/Frameworks/Clair Framework.framework/Clair Framework")
    let binary = try Data(contentsOf: framework, options: .mappedIfSafe)
    XCTAssertNil(
      binary.range(of: Data("Chromium Safe Storage".utf8)),
      "The engine still names the \"Chromium Safe Storage\" keychain item")
    XCTAssertNotNil(binary.range(of: Data("Clair Safe Storage".utf8)))
  }

  /// macOS 26 and later shrink an app icon they can't show whole onto a grey tile:
  /// one with only an .icns at 16 and 32 px, or one drawn outside its tile at every
  /// size. Clair's must reach its tile's edges (redesign-app-icon-as-cabbit D3).
  func testAppIconFillsItsTile() throws {
    // A fresh copy, so Icon Services reads this package's icon and not a cached one.
    let browser = try Browser()
    self.browser = browser
    let icon = NSWorkspace.shared.icon(forFile: browser.appPath.path)
    for size in [16, 32, 128] {
      let edges = Self.tileEdgeColourfulness(of: icon, size: size)
      XCTAssertEqual(edges.count, 6, "The app icon has no tile to measure at \(size) px")
      // The tile's left and right edges are pink, red, orange and violet. Measured on
      // macOS 27: 0.23 or more for the icon whole, 0.01 or less on the grey tile.
      XCTAssertTrue(
        edges.allSatisfy { $0 > 0.12 },
        "At \(size) px the app icon's tile is grey at its edges, not the icon's colours: \(edges)")
    }
  }

  /// The colours just inside the left and right edges of an app icon's tile, drawn at
  /// `size` pixels: for three rows around the middle, the pixel a sixteenth of the size
  /// in from the first opaque one on each side. Each is how far its strongest colour
  /// channel is from its weakest, so grey is 0. Empty when there is no tile to measure.
  private static func tileEdgeColourfulness(of icon: NSImage, size: Int) -> [Double] {
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return [] }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    icon.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()

    let step = max(1, size / 16)
    var found: [Double] = []
    for row in [size * 2 / 5, size / 2, size * 3 / 5] {
      let opaque = (0..<size).filter { (bitmap.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0.9 }
      guard let left = opaque.first, let right = opaque.last, right - left > 4 * step else { return [] }
      for column in [left + step, right - step] {
        guard let colour = bitmap.colorAt(x: column, y: row) else { return [] }
        let channels = [colour.redComponent, colour.greenComponent, colour.blueComponent]
        found.append(Double((channels.max() ?? 0) - (channels.min() ?? 0)))
      }
    }
    return found
  }
}

@MainActor
final class UpdateMenuTests: RuntimeTestCase {
  override func setUp() async throws {
    // The banner's test waits for a background update and launches three
    // times, past run.sh's default allowance.
    executionTimeAllowance = 420
    try await super.setUp()
  }

  func testCheckReportsUpToDate() async throws {
    try skipAutomaticCheck()
    let browser = try await startBrowser(feed: upToDateFeed)
    try browser.chooseUpdateItem(titled: "Check for Updates…")
    try browser.requireAlert(titled: "Clair is up to date")
    try browser.clickAlertButton("OK")
  }

  /// A manual check finds the update, Later leaves it waiting behind "Update
  /// Available…", and Restart and Update goes through ClairHost's relaunch: the
  /// same windows and tabs come back, in the new version. That holds with
  /// "restore windows from previous session" off, as it is by default, which
  /// otherwise gathers the tabs into one window (add-profiles D6).
  func testFoundUpdateInstallsAndRestoresWindows() async throws {
    try skipAutomaticCheck()
    let browser = try await startBrowser(feed: updateFeed)
    let first = try await browser.open("\(page)?first")
    let second = try await browser.open("\(page)?second")
    let third = try await browser.open("\(page)?third", newWindow: true)
    defer {
      first.close()
      second.close()
      third.close()
    }
    let windowsBefore = try await browser.windowCount()
    try require(windowsBefore >= 2, "The second window didn't open")
    let before = try await browser.pageTargets().map(\.url).filter { $0.contains("?") }

    try browser.chooseUpdateItem(titled: "Check for Updates…")
    let ready = "Clair \(fixture.updateVersion) is ready"
    try browser.requireAlert(titled: ready, within: 180)
    try browser.clickAlertButton("Later")
    try require(
      browser.updateItemExists(titled: "Update Available…", within: 30),
      "The update item doesn't read \"Update Available…\"")
    try browser.chooseUpdateItem(titled: "Update Available…")
    try browser.requireAlert(titled: ready)
    let oldProcess = try browser.runningProcessID()
    let beside = try browser.itemsBesideApp()
    try browser.clickAlertButton("Restart and Update")

    try await waitForRelaunch(of: browser, from: oldProcess)
    XCTAssertEqual(browser.installedVersion, fixture.updateVersion, "The update didn't install")
    assertUpdateLeftNothingBeside(browser, before: beside)
    var after: [String] = []
    let restored = await Harness.wait(for: 60) {
      after = try await browser.pageTargets().map(\.url).filter { $0.contains("?") }
      return Set(after) == Set(before)
    }
    XCTAssertTrue(restored, "Tabs before the relaunch: \(before). After: \(after)")
    let windowsAfter = try await browser.windowCount()
    XCTAssertEqual(windowsAfter, windowsBefore, "The windows didn't come back")
  }

  /// The sidebar's banners (add-update-banners): a background update shows
  /// the pill in every window, and its Restart and Update relaunches with no
  /// alert. The new version's first launch shows "Update Complete!", whose See
  /// What's New opens the release page and closes it, and the next launch
  /// doesn't show it again.
  func testBannerRestartsAndShowsUpdateComplete() async throws {
    let browser = try await startBrowser(feed: updateFeed)
    let first = try await browser.open("\(page)?first")
    let second = try await browser.open("\(page)?second", newWindow: true)
    defer {
      first.close()
      second.close()
    }
    try require(
      browser.updateItemExists(titled: "Update Available…", within: 180),
      "No update was waiting after three minutes")

    // 1. The pill, in each window.
    browser.ui.activate()
    let windows = browser.ui.windows.containing(.any, identifier: "clair.sidebar")
    let both = await Harness.wait(for: 30) { windows.count >= 2 }
    try require(both, "The second window didn't open")
    for window in windows.allElementsBoundByIndex {
      XCTAssertTrue(
        browser.element("clair.updateBanner", in: window).waitForExistence(timeout: 10),
        "A window has no update banner")
    }

    // 2. Hovering opens the card, and its button relaunches at once: an alert
    // would hold the relaunch, since nothing here answers one. The second
    // window closes first: it may cover the first one's pill, so the pointer
    // would land on the window in front.
    try await second.send("Page.close")
    let one = await Harness.wait(for: 30) { windows.count == 1 }
    try require(one, "The second window didn't close")
    makeKey(windows.firstMatch, of: browser.ui)
    let banner = browser.element("clair.updateBanner")
    try require(banner.waitForExistence(timeout: 10), "There's no update banner")
    banner.hover()
    let restart = browser.element("clair.updateBanner.restart")
    try require(restart.waitForExistence(timeout: 10), "Hovering the banner showed no Restart and Update")
    let oldProcess = try browser.runningProcessID()
    restart.click()
    try await waitForRelaunch(of: browser, from: oldProcess, within: 120)
    XCTAssertEqual(browser.installedVersion, fixture.updateVersion, "The update didn't install")

    // 3. "Update Complete!", in the relaunched process, which `browser.ui`
    // doesn't follow.
    let relaunched = XCUIApplication(url: browser.appPath)
    let relaunchedWindow = relaunched.windows.containing(.any, identifier: "clair.sidebar").firstMatch
    try require(relaunchedWindow.waitForExistence(timeout: 60), "The new version shows no window")
    makeKey(relaunchedWindow, of: relaunched)
    let complete = relaunched.descendants(matching: .any).matching(identifier: "clair.updateComplete").firstMatch
    try require(complete.waitForExistence(timeout: 60), "The new version shows no \"Update Complete!\" card")

    // 4. See What's New opens the release page in a tab.
    let whatsNew = relaunched.descendants(matching: .any).matching(identifier: "clair.updateComplete.whatsNew")
      .firstMatch
    try require(whatsNew.waitForExistence(timeout: 10), "The card has no See What's New")
    whatsNew.click()
    let release = "/releases/tag/v\(fixture.updateVersion)"
    var urls: [String] = []
    let opened = await Harness.wait(for: 30) {
      urls = try await browser.pageTargets().map(\.url)
      return urls.contains { $0.hasSuffix(release) }
    }
    XCTAssertTrue(opened, "No tab opened \(release): \(urls)")

    // 5. The card is gone.
    XCTAssertTrue(complete.waitForNonExistence(timeout: 10), "See What's New didn't close the card")

    // 6. It doesn't come back on the next launch.
    try await browser.quit()
    try await browser.start(feed: upToDateFeed)
    browser.ui.activate()
    try require(browser.sidebar.waitForExistence(timeout: 30), "Clair shows no sidebar after relaunching")
    XCTAssertFalse(
      browser.element("clair.updateComplete").waitForExistence(timeout: 5),
      "\"Update Complete!\" came back on the next launch")
  }
}

extension RuntimeTestCase {
  /// Brings the app forward and clicks low on the window's page, where even
  /// the new tab page has nothing to click: a sidebar button's click in a
  /// window that isn't key only makes the window key.
  func makeKey(_ window: XCUIElement, of app: XCUIApplication) {
    app.activate()
    window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.9)).click()
  }

  /// Waits for a new Clair process that answers over DevTools.
  func waitForRelaunch(of browser: Browser, from oldProcess: Int32?, within seconds: TimeInterval = 180) async throws {
    let relaunched = await Harness.wait(for: seconds) {
      guard let process = try browser.runningProcessID(), process != oldProcess else {
        return false
      }
      return try await !browser.pageTargets().isEmpty
    }
    try require(relaunched, "Clair didn't relaunch within \(Int(seconds)) seconds")
  }

  /// Checks that the update replaced only Clair.app: nothing from its DMG, such
  /// as the window's layout files or the Applications link, landed beside it.
  func assertUpdateLeftNothingBeside(_ browser: Browser, before: Set<String>) {
    do {
      let added = try browser.itemsBesideApp().subtracting(before)
      XCTAssertEqual(added.sorted(), [], "The update left these beside Clair.app")
    } catch {
      XCTFail("Couldn't list what's beside Clair.app: \(error)")
    }
  }
}

/// The waiting update installs after an idle period, unless something would be
/// interrupted (D4). Nothing here touches the mouse or keyboard except to open
/// and close the incognito window, since input restarts the idle clock. Clicks
/// in pages go through the DevTools protocol, which the Mac doesn't count as
/// input.
@MainActor
final class IdleInstallTests: RuntimeTestCase {
  // Three of these per blocker is most of the test's time. Clair checks every
  // half period once an update is waiting, and tries to install at most once
  // a period (IdleInstaller), so each blocker alone sees two or three tries.
  // The download starts within seconds of launch and the update waits 15 to
  // 25 seconds after it, so the first check, half a period later, finds the
  // download. Every step that hands one blocker to the next starts the
  // next first and waits until Clair sees it, so the period doesn't race
  // them; what's left is the audible tab's two-second tail after its tone
  // stops, which still leaves the page that asks alone for two tries.
  private let idleSeconds = 5

  override func setUp() async throws {
    // This waits for the update, which may take up to three minutes, four
    // blockers' idle periods and a relaunch: past run.sh's default allowance.
    executionTimeAllowance = 720
    try await super.setUp()
  }

  /// Waits until a background check has an update waiting.
  private func waitForWaitingUpdate(_ browser: Browser) throws {
    try require(
      browser.updateItemExists(titled: "Update Available…", within: 180),
      "No update was waiting after three minutes")
  }

  /// Checks that Clair stays as it is for three idle periods.
  private func assertStaysRunning(_ browser: Browser, reason: String) async throws {
    let process = try browser.runningProcessID()
    try await Task.sleep(for: .seconds(idleSeconds * 3))
    // A relaunch here makes the rest of the test pointless, so this stops it.
    try require(try browser.runningProcessID() == process, "Clair relaunched despite \(reason)")
    try require(browser.installedVersion == fixture.version, "The update installed despite \(reason)")
  }

  /// Checks that Clair installs the update once nothing stands in the way.
  private func assertInstalls(_ browser: Browser, from process: Int32?) async throws {
    let beside = try browser.itemsBesideApp()
    try await waitForRelaunch(of: browser, from: process)
    XCTAssertEqual(browser.installedVersion, fixture.updateVersion, "The update didn't install")
    assertUpdateLeftNothingBeside(browser, before: beside)
  }

  /// Each blocker in turn holds the install for three idle periods on its own:
  /// the next one is in place before the last one ends, so the update never
  /// sees a moment with none. Once the last one ends, the update installs and the tabs
  /// come back.
  func testIdleInstallWaitsForEveryBlocker() async throws {
    let browser = try await startBrowser(feed: updateFeed, idleSeconds: idleSeconds)
    let idleTab = try await browser.open("\(page)?idle")
    idleTab.close()

    // A download in progress, saved to the test's own folder rather than the
    // user's Downloads. This setting lasts as long as the session.
    let folder = browser.workDirectory.appending(path: "downloads")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let session = try await browser.browserSession()
    defer { session.close() }
    try await session.send(
      "Browser.setDownloadBehavior", ["behavior": "allow", "downloadPath": folder.path])
    let tab = try await browser.open(page)
    defer { tab.close() }
    _ = try await tab.evaluate("location.href = '/slow-download'; 1")
    let started = await Harness.wait(for: 30) { !folder.contents.isEmpty }
    try require(started, "The download didn't start")
    try waitForWaitingUpdate(browser)
    try await assertStaysRunning(browser, reason: "a download in progress")

    // An audible tab.
    let audio = try await browser.open("\(fixture.baseURL)/pages/audio.html")
    defer { audio.close() }
    let state = try await audio.evaluate("startTone()") as? String
    try require(state == "running", "The test tone didn't start")
    // The tab counts as audible once Clair has heard it, which its speaker
    // shows; only then may the download end. Reading the sidebar isn't input.
    let speaker = browser.element("clair.tabSpeaker")
    let audible = await Harness.wait(for: 15) { speaker.exists }
    try require(audible, "The tab playing the tone shows no speaker")
    let finish = URL(string: "\(fixture.baseURL)/slow-download/finish")!
    _ = try await URLSession.shared.data(from: finish)
    try await assertStaysRunning(browser, reason: "an audible tab")

    // A page that would ask "Leave site?" (follow-chromium-restart-check D3):
    // it holds the install rather than asking.
    let asking = try await browser.open("\(fixture.baseURL)/pages/beforeunload.html")
    defer { asking.close() }
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")
    _ = try await audio.evaluate("stopTone()")
    try await assertStaysRunning(browser, reason: "a page that would ask before leaving")
    XCTAssertFalse(browser.ui.buttons["Leave"].exists, "The idle install asked before leaving a page")

    // An incognito window.
    browser.ui.activate()
    try require(browser.ui.windows.firstMatch.waitForExistence(timeout: 30), "Clair shows no window")
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let opened = await Harness.wait(for: 30) { browser.ui.windows.count >= 2 }
    try require(opened, "No incognito window opened")
    // Its handler stays until the page is left, so the page goes elsewhere.
    _ = try await asking.evaluate("window.guard = false; location.href = '\(page)'; 1")
    try await assertStaysRunning(browser, reason: "an incognito window")

    let process = try browser.runningProcessID()
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    try await assertInstalls(browser, from: process)
    let restored = await Harness.wait(for: 60) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?idle") }
    }
    XCTAssertTrue(restored, "The tab didn't come back after the idle install")
  }
}

extension URL {
  fileprivate var contents: [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
  }
}
