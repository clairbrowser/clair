// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// The runtime suite. tests/runtime/run.sh prepares the packages, test
/// appcasts and web server, and retries a failed test once.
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
    dismissLocalNetworkAlert()
  }

  /// Has XCTest answer macOS's "Allow “Python” to find devices on local
  /// networks?", about the suite's web server, when it covers what a test
  /// clicks. Left up, it takes the clicks meant for Clair, and a click that
  /// fails hangs an async test. The server needs only this Mac, so it's
  /// refused. Every other alert is the test's own.
  private func dismissLocalNetworkAlert() {
    addUIInterruptionMonitor(withDescription: "macOS's local network alert") { alert in
      let question = NSPredicate(format: "value CONTAINS 'devices on local networks'")
      let refuse = alert.buttons.matching(NSPredicate(format: "title BEGINSWITH 'Don'")).firstMatch
      guard alert.staticTexts.matching(question).firstMatch.exists, refuse.exists else { return false }
      refuse.click()
      return true
    }
  }

  override func tearDown() async throws {
    browser?.cleanUp()
    browser = nil
    try Harness.reset()
  }

  func startBrowser(
    defaultDataDirectory: Bool = false, feed: String? = nil, idleSeconds: Int = 3600,
    arguments: [String] = [], searchSuggestions: Bool = false, environment: [String: String] = [:],
    waitsForPage: Bool = true, developerMode: Bool = false
  ) async throws -> Browser {
    let browser = try Browser(defaultDataDirectory: defaultDataDirectory)
    self.browser = browser
    try await browser.start(
      feed: feed, idleSeconds: idleSeconds, arguments: arguments, searchSuggestions: searchSuggestions,
      environment: environment, waitsForPage: waitsForPage, developerMode: developerMode)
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
  /// The Clair menu's items: Check for Updates… says that Clair is up to date,
  /// against a local appcast with no newer version, and Settings… opens
  /// Clair's own window. And the Bookmarks menu of a new profile, without
  /// bookmarks: only its two items, no notice about the Bookmarks Bar, no
  /// View › Always Show Bookmarks Bar, and Option+Cmd+B opens the bookmark
  /// manager.
  func testApplicationMenu() async throws {
    try skipAutomaticCheck()
    let browser = try await startBrowser(feed: upToDateFeed)
    let tab = try await browser.open(page)
    defer { tab.close() }
    browser.ui.activate()

    XCTAssertEqual(
      try browser.openBookmarksMenu(), ["Bookmark This Page…", "Manage Bookmarks"],
      "The Bookmarks menu without bookmarks has other items")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.menuBars.menuBarItems["View"].click()
    XCTAssertTrue(browser.ui.menuBars.menuItems["Hide Sidebar"].appears(within: 5), "The View menu didn't open")
    XCTAssertFalse(
      browser.ui.menuBars.menuItems["Always Show Bookmarks Bar"].exists, "View offers Always Show Bookmarks Bar")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("b", modifierFlags: [.command, .option])
    // It opens on Other Bookmarks, ID 2 in a new profile, not the Bookmarks Bar.
    let managed = await Harness.wait(for: 15) {
      try await browser.pageTargets().contains { $0.url == "chrome://bookmarks/?id=2" }
    }
    let urls = (try? await browser.pageTargets().map(\.url)) ?? []
    XCTAssertTrue(managed, "Option+Cmd+B didn't open chrome://bookmarks on Other Bookmarks: \(urls)")
    XCTAssertFalse(browser.dialog.exists, "A profile with no Bookmarks Bar showed the notice")

    let clair = browser.ui.menuBars.menuBarItems["Clair"]
    try require(clair.appears(within: 30), "There's no Clair menu")
    clair.click()
    for title in ["About Clair", "Hide Clair", "Quit Clair", "Check for Updates…"] {
      XCTAssertTrue(
        browser.clairMenuItem(titled: title).appears(within: 10),
        "The Clair menu has no \(title) item")
    }
    browser.ui.typeKey(.escape, modifierFlags: [])
    try browser.chooseUpdateItem(titled: "Check for Updates…")
    try browser.requireAlert(titled: "Clair is up to date")
    try browser.clickAlertButton("OK")

    // Settings… opens Clair's own window, not a chrome://settings tab.
    clair.click()
    let settings = browser.clairMenuItem(titled: "Settings…")
    try require(settings.appears(within: 10), "The Clair menu has no Settings… item")
    let items = browser.ui.menuBars.menuItems
    XCTAssertEqual(items.matching(NSPredicate(format: "title == %@", "Settings…")).count, 1)
    XCTAssertEqual(items.matching(NSPredicate(format: "title BEGINSWITH %@", "Preferences")).count, 0)
    settings.click()
    let window = browser.ui.windows["General"]
    try require(window.appears(within: 10), "Settings… opened no window titled General")
    for page in ["General", "Advanced"] {
      XCTAssertTrue(
        window.toolbars.descendants(matching: .any)[page].exists, "The Settings window has no \(page) page")
    }
    let settingsTabs = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://settings") }
    XCTAssertTrue(settingsTabs.isEmpty, "Settings… opened \(settingsTabs.map(\.url))")
  }

  /// The files a PKI metadata component holds: the Certificate Transparency
  /// log list, the static key pins and the Chrome Root Store.
  private static let pkiMetadataFiles = ["ct_config.pb", "kp_pinslist.pb", "crs.pb"]

  /// The version folders in `PKIMetadata` that hold every file the component
  /// carries.
  private func installedPKIMetadata(in dataDirectory: URL) -> [String] {
    let root = dataDirectory.appending(path: "PKIMetadata")
    let versions = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
    return versions.filter { version in
      Self.pkiMetadataFiles.allSatisfy {
        FileManager.default.fileExists(atPath: root.appending(path: version).appending(path: $0).path)
      }
    }
  }

  /// Clair's own data folder, caches and keychain item, and none of
  /// Chromium's. Last, the certificate data check: the component updater lets
  /// the PKI metadata component through, fetches it over HTTPS, from the
  /// network, and installs it into the data folder.
  func testUsesClairsDataDirectoryAndKeychainItem() async throws {
    // The component may take up to three minutes, past run.sh's default
    // allowance.
    executionTimeAllowance = 300
    let home = FileManager.default.homeDirectoryForCurrentUser
    let support = home.appending(path: "Library/Application Support")
    // The updater makes its first check a minute after its first component
    // registers, and Chromium's own switch makes that ten seconds. Not less:
    // a component that registers after the check waits five hours for the
    // next, and the components register one after another once the first
    // has (the PKI metadata 0.2 s after it on a development Mac).
    let browser = try await startBrowser(
      defaultDataDirectory: true, feed: upToDateFeed, arguments: ["--component-updater=initial-delay=10"])
    XCTAssertTrue(
      installedPKIMetadata(in: browser.dataDirectory).isEmpty, "A fresh data folder already holds PKI metadata")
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

    let installed = await Harness.wait(for: 180) {
      !self.installedPKIMetadata(in: browser.dataDirectory).isEmpty
    }
    XCTAssertTrue(
      installed,
      "No PKIMetadata/<version>/ with \(Self.pkiMetadataFiles.joined(separator: ", ")) within three minutes")
  }

  /// macOS 26 and later shrink an app icon they can't show whole onto a grey tile:
  /// one with only an .icns at 16 and 32 px, or one drawn outside its tile at every
  /// size. Clair's must reach its tile's edges.
  func testAppIconFillsItsTile() throws {
    // A fresh copy, so Icon Services reads this package's icon and not a cached one.
    let browser = try Browser()
    self.browser = browser
    let icon = NSWorkspace.shared.icon(forFile: browser.appPath.path)
    for size in [16, 32, 128] {
      let edges = Self.tileEdgeColourfulness(of: icon, size: size)
      XCTAssertEqual(edges.count, 6, "The app icon has no tile to measure at \(size) px")
      // The tile's left and right edges are pink, orange, violet and blue, and palest
      // where they blend, halfway down the right edge. Measured on macOS 27: 0.10 or
      // more for the icon whole, 0.01 or less on the grey tile.
      XCTAssertTrue(
        edges.allSatisfy { $0 > 0.05 },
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

  /// A manual check finds the update, Later leaves it waiting behind "Update
  /// Available…", and Restart and Update goes through ClairHost's relaunch: the
  /// same windows and tabs come back, in the new version. That holds with
  /// "restore windows from previous session" off, as it is by default, which
  /// otherwise gathers the tabs into one window and leaves a blank window out.
  func testFoundUpdateInstallsAndRestoresWindows() async throws {
    try skipAutomaticCheck()
    let browser = try await startBrowser(feed: updateFeed)
    let first = try await browser.open("\(page)?first")
    let second = try await browser.open("\(page)?second")
    let third = try await browser.open("\(page)?third", newWindow: true)
    browser.ui.activate()
    // A page with a title of its own.
    try await browser.openBlankWindow([("\(fixture.baseURL)/pages/counter.html?blank", "Counter blank")])
    defer {
      first.close()
      second.close()
      third.close()
    }
    let windowsBefore = try await browser.windowCount()
    try require(windowsBefore >= 3, "The second or the blank window didn't open")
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
    // In the relaunched process, which `browser.ui` doesn't follow.
    let blank = XCUIApplication(url: browser.appPath).nativeWindowQuery
      .containing(.any, identifier: "clair.blankWindowHeader")
    let isBack = await Harness.wait(for: 30) { blank.count == 1 }
    try require(isBack, "The blank window didn't come back blank: \(blank.count)")
    let rows = blank.firstMatch.descendants(matching: .any).matching(identifier: "clair.tabRow")
    let titles = rows.allElementsBoundByIndex.map(\.label)
    XCTAssertEqual(titles, ["Counter blank"], "The blank window doesn't list its tab alone")
  }

  /// The sidebar's banners: a background update shows the pill in every
  /// window, and its Restart and Update relaunches with no alert. The new
  /// version's first launch shows "Update Complete!", whose See What's New
  /// opens the release page and closes it, and the next launch doesn't show
  /// it again.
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
    let windows = browser.ui.nativeWindowQuery
    let both = await Harness.wait(for: 30) { windows.count >= 2 }
    try require(both, "The second window didn't open")
    for window in windows.allElementsBoundByIndex {
      XCTAssertTrue(
        browser.element("clair.updateBanner", in: window).appears(within: 10),
        "A window has no update banner")
    }

    // 2. Hovering opens the card, and its button relaunches at once: an alert
    // would hold the relaunch, since nothing here answers one. The second
    // window closes first: it may cover the first one's pill, so the pointer
    // would land on the window in front.
    try await browser.closeWindow(showing: second)
    let one = await Harness.wait(for: 30) { windows.count == 1 }
    try require(one, "The second window didn't close")
    makeKey(windows.firstMatch, of: browser.ui)
    let banner = browser.element("clair.updateBanner")
    try require(banner.appears(within: 10), "There's no update banner")
    banner.hover()
    let restart = browser.element("clair.updateBanner.restart")
    try require(restart.appears(within: 10), "Hovering the banner showed no Restart and Update")
    let oldProcess = try browser.runningProcessID()
    restart.click()
    try await waitForRelaunch(of: browser, from: oldProcess, within: 120)
    XCTAssertEqual(browser.installedVersion, fixture.updateVersion, "The update didn't install")

    // 3. "Update Complete!", in the relaunched process, which `browser.ui`
    // doesn't follow.
    let relaunched = XCUIApplication(url: browser.appPath)
    let relaunchedWindow = relaunched.nativeWindowQuery.firstMatch
    try require(relaunchedWindow.appears(within: 60), "The new version shows no window")
    makeKey(relaunchedWindow, of: relaunched)
    let complete = relaunched.descendants(matching: .any).matching(identifier: "clair.updateComplete").firstMatch
    try require(complete.appears(within: 60), "The new version shows no \"Update Complete!\" card")

    // 4. See What's New opens the release page in a tab.
    let whatsNew = relaunched.descendants(matching: .any).matching(identifier: "clair.updateComplete.whatsNew")
      .firstMatch
    try require(whatsNew.appears(within: 10), "The card has no See What's New")
    whatsNew.click()
    let release = "/releases/tag/v\(fixture.updateVersion)"
    var urls: [String] = []
    let opened = await Harness.wait(for: 30) {
      urls = try await browser.pageTargets().map(\.url)
      return urls.contains { $0.hasSuffix(release) }
    }
    XCTAssertTrue(opened, "No tab opened \(release): \(urls)")

    // 5. The card is gone.
    XCTAssertTrue(complete.disappears(within: 10), "See What's New didn't close the card")

    // 6. It doesn't come back on the next launch.
    try await browser.quit()
    try await browser.start(feed: upToDateFeed)
    browser.ui.activate()
    try require(browser.sidebar.appears(within: 30), "Clair shows no sidebar after relaunching")
    XCTAssertFalse(
      browser.element("clair.updateComplete").appears(within: 5),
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
/// interrupted. Nothing here touches the mouse or keyboard except to open
/// and close the incognito window, since input restarts the idle clock. Clicks
/// in pages go through the DevTools protocol, which the Mac doesn't count as
/// input.
@MainActor
final class IdleInstallTests: RuntimeTestCase {
  // Clair checks every half period once an update is waiting, and tries to
  // install at most once a period (IdleInstaller), so a blocker alone sees
  // its first try within a period and a half, which is as long as the test
  // holds it: until Clair logs that try (heldInstalls). The download starts
  // within seconds of launch and the update waits 15 to 25 seconds after it,
  // so the first check, half a period later, finds the download. Every step
  // that hands one blocker to the next starts the next first and waits until
  // Clair sees it, so the period doesn't race them; what's left is the
  // audible tab's two-second tail after its tone stops, during which a try
  // names both.
  private let idleSeconds = 5

  /// The engine's reasons not to relaunch, as `ClairRelaunchBlockers` numbers
  /// them in ClairHost.h and Clair logs them.
  private enum Blocker: Int {
    case incognitoWindow = 1
    case unloadPrompt = 2
    case downloadInProgress = 4
    case audioPlaying = 8
  }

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

  /// The blockers of each idle install Clair held back since `time`, oldest
  /// first, from the line UpdateController logs when the user has been away
  /// long enough and something would be interrupted ("Not installing the
  /// update while idle: blockers 4, onboarding false"). run.sh reads the same
  /// log for the layout check.
  private func heldInstalls(by process: Int32, since time: Date) throws -> [Int] {
    let start = DateFormatter()
    start.locale = Locale(identifier: "en_US_POSIX")
    start.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let stamp = DateFormatter()
    stamp.locale = Locale(identifier: "en_US_POSIX")
    stamp.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
    let prefix = "Not installing the update while idle: blockers "
    let result = try Harness.run(
      "/usr/bin/log",
      [
        "show", "--start", start.string(from: time), "--info", "--style", "ndjson", "--predicate",
        "processID == \(process) AND subsystem == \"com.clairbrowser.clair\" AND category == \"Updates\""
          + " AND eventMessage BEGINSWITH \"\(prefix)\"",
      ])
    try require(result.status == 0, "Couldn't read Clair's log: \(result.output.suffix(300))")
    return result.output.split(separator: "\n").compactMap { line -> Int? in
      // --start takes whole seconds, so each entry's own time decides.
      guard let entry = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
        let message = entry["eventMessage"] as? String, message.hasPrefix(prefix),
        let logged = (entry["timestamp"] as? String).flatMap(stamp.date(from:)), logged > time
      else { return nil }
      return Int(message.dropFirst(prefix.count).prefix { $0.isNumber })
    }
  }

  /// Waits until Clair has tried to install with `blocker` alone in the way,
  /// since `time`, when the blocker before it ended, and held back: the
  /// engine reported the blocker, and the install had its chance. Checks
  /// that Clair is still as it was. ClairUITests' UpdateTests and
  /// IdleInstallScheduleTests pin that any blocker holds every later try.
  private func assertHolds(
    _ browser: Browser, _ blocker: Blocker, since time: Date, reason: String
  ) async throws {
    let process = try XCTUnwrap(try browser.runningProcessID(), "Clair isn't running")
    var held: [Int] = []
    // A try comes at most a period and a half after the last, or after the
    // input that opened the incognito window.
    let tried = await Harness.wait(for: TimeInterval(idleSeconds * 9)) {
      held = try self.heldInstalls(by: process, since: time)
      return held.contains(blocker.rawValue)
    }
    // A relaunch here makes the rest of the test pointless, so this stops it.
    try require(try browser.runningProcessID() == process, "Clair relaunched despite \(reason)")
    try require(browser.installedVersion == fixture.version, "The update installed despite \(reason)")
    try require(tried, "Clair logged no idle install held back by \(reason) alone: blockers \(held)")
  }

  /// Checks that Clair installs the update once nothing stands in the way.
  private func assertInstalls(_ browser: Browser, from process: Int32?) async throws {
    let beside = try browser.itemsBesideApp()
    try await waitForRelaunch(of: browser, from: process)
    XCTAssertEqual(browser.installedVersion, fixture.updateVersion, "The update didn't install")
    assertUpdateLeftNothingBeside(browser, before: beside)
  }

  /// Each blocker in turn holds an idle install on its own: the next one is
  /// in place before the last one ends, so the update never sees a moment
  /// with none. Once the last one ends, the update installs and the tabs
  /// come back.
  ///
  /// A runtime test for the package (Sparkle's install and the relaunch) and
  /// for the engine, which reports each blocker.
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
    let launched = Date.now
    try waitForWaitingUpdate(browser)
    try await assertHolds(browser, .downloadInProgress, since: launched, reason: "a download in progress")

    // An audible tab.
    let audio = try await browser.open("\(fixture.baseURL)/pages/audio.html")
    defer { audio.close() }
    let state = try await audio.evaluate("startTone()") as? String
    try require(state == "running", "The test tone didn't start")
    // The tab counts as audible once Clair has heard it, which its speaker
    // shows; only then may the download end. Reading the sidebar isn't input.
    let speaker = browser.element("clair.tabSpeaker")
    let audible = await Harness.wait(for: 15) { speaker.exists }
    try require(audible, "The tab playing the tone shows no speaker: \(browser.tabTitles)")
    let finish = URL(string: "\(fixture.baseURL)/slow-download/finish")!
    var handed = Date.now
    _ = try await URLSession.shared.data(from: finish)
    try await assertHolds(browser, .audioPlaying, since: handed, reason: "an audible tab")

    // A page that would ask "Leave site?": it holds the install rather than
    // asking.
    let asking = try await browser.open("\(fixture.baseURL)/pages/beforeunload.html")
    defer { asking.close() }
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")
    handed = Date.now
    _ = try await audio.evaluate("stopTone()")
    try await assertHolds(browser, .unloadPrompt, since: handed, reason: "a page that would ask before leaving")
    XCTAssertFalse(browser.ui.buttons["Leave"].exists, "The idle install asked before leaving a page")

    // An incognito window.
    browser.ui.activate()
    try require(browser.ui.windows.firstMatch.appears(within: 30), "Clair shows no window")
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let opened = await Harness.wait(for: 30) { browser.ui.windows.count >= 2 }
    try require(opened, "No incognito window opened")
    // Its handler stays until the page is left, so the page goes elsewhere.
    handed = Date.now
    _ = try await asking.evaluate("window.guard = false; location.href = '\(page)'; 1")
    try await assertHolds(browser, .incognitoWindow, since: handed, reason: "an incognito window")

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
