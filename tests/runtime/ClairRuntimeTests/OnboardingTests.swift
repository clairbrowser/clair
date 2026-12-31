// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Onboarding's window.
  var onboardingWindow: XCUIElement {
    ui.windows.matching(identifier: "clair.onboarding").firstMatch
  }

  func onboardingElement(_ identifier: String) -> XCUIElement {
    onboardingWindow.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// The title of onboarding's import, privacy or location bar screen.
  var onboardingTitle: String? {
    let title = onboardingElement("clair.onboarding.title")
    return title.exists ? (title.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? title.label : nil
  }

  /// Waits for onboarding's window to show.
  func waitForOnboarding(seconds: TimeInterval = 60) throws {
    try require(onboardingWindow.appears(within: seconds), "Onboarding didn't show")
  }

  /// Clicks the onboarding button with `identifier`.
  func clickOnboarding(_ identifier: String) throws {
    let button = onboardingElement(identifier)
    try require(button.appears(within: 15), "Onboarding has no \(identifier)")
    button.click()
  }

  /// Next, Skip, the privacy screen's Continue, the location bar choice and
  /// Get Started, then waits for the first browser window's page.
  func finishOnboarding(sidebar: Bool = false, blockingCookieBanners: Bool = false) async throws {
    try waitForOnboarding()
    try clickOnboarding("clair.onboarding.next")
    try clickOnboarding("clair.onboarding.skip")
    if blockingCookieBanners {
      try clickOnboarding("clair.blocking.cookieBanners")
      let on = await Harness.wait(for: 5) {
        PeekTests.isOn(self.onboardingElement("clair.blocking.cookieBanners")) == true
      }
      try require(on, "Onboarding's “Block cookie banners” didn't turn on")
      // Return did nothing here: the button had taken the place of the import's
      // disabled one, which has no key.
      ui.typeKey(.return, modifierFlags: [])
    } else {
      try clickOnboarding("clair.onboarding.privacyContinue")
    }
    try clickOnboarding(sidebar ? "clair.locationBar.sidebar" : "clair.locationBar.toolbar")
    try clickOnboarding("clair.onboarding.getStarted")
    let opened = await Harness.wait(for: 60) { try await !self.pageTargets().isEmpty }
    try require(opened, "Get Started opened no browser window")
  }

  /// Whether no browser window or tab opens within `seconds`.
  func opensNoPage(within seconds: Duration = .seconds(3)) async throws -> Bool {
    try await Task.sleep(for: seconds)
    return try await pageTargets().isEmpty
  }
}

/// Onboarding on a first run: it shows instead of a browser window, holds
/// windows back until Get Started, shows again after a quit until then, and
/// keeps an import's Today tabs for the first window.
@MainActor
final class OnboardingTests: NativeWindowTestCase {
  var home: ImportHome!

  override func setUp() async throws {
    // An import, and relaunches.
    executionTimeAllowance = 600
    try await super.setUp()
    home = try ImportHome(baseURL: fixture.baseURL)
  }

  override func tearDown() async throws {
    home?.remove()
    try await super.tearDown()
  }

  /// A first run: onboarding, and no browser window.
  private func startFirstRun() async throws -> Browser {
    let browser = try await startBrowser(
      arguments: ["--force-first-run"], environment: home.environment, waitsForPage: false)
    try browser.waitForOnboarding()
    return browser
  }

  /// The same data folder again, without --force-first-run.
  private func relaunch(_ browser: Browser, waitsForPage: Bool) async throws {
    try await browser.quit()
    try await browser.start(environment: home.environment, waitsForPage: waitsForPage)
  }

  /// Nothing opens a browser window during onboarding: not the launch, Cmd+N,
  /// a Dock click or a link from another app, and the menu items that would are
  /// off. The last three are waited for once, after the link.
  func testOnboardingHoldsBrowserWindowsBack() async throws {
    let browser = try await startFirstRun()
    XCTAssertTrue(browser.onboardingElement("clair.onboarding.welcome").exists, "The welcome word doesn't show")
    XCTAssertFalse(browser.nativeWindow.exists, "A browser window shows beside onboarding")
    let noStartupPage = try await browser.opensNoPage(within: .seconds(1))
    XCTAssertTrue(noStartupPage, "A first run opened a page")

    // Cmd+N, and File › New Window disabled.
    browser.ui.activate()
    browser.ui.typeKey("n", modifierFlags: .command)
    let file = browser.ui.menuBars.menuBarItems["File"]
    if file.appears(within: 10) {
      file.click()
      let newWindow = browser.ui.menuBars.menuItems["New Window"]
      XCTAssertTrue(newWindow.appears(within: 10), "The File menu has no New Window")
      XCTAssertFalse(newWindow.isEnabled, "New Window is enabled during onboarding")
      // The engine removes Chromium's item, which shows until a profile loads.
      XCTAssertFalse(
        browser.ui.menuBars.menuItems["New Isolated Window"].exists, "The File menu shows New Isolated Window")
      browser.ui.typeKey(.escape, modifierFlags: [])
    }

    // View › Hide Toolbar disabled: onboarding's last screen makes its choice.
    let view = browser.ui.menuBars.menuBarItems["View"]
    if view.appears(within: 10) {
      view.click()
      let toolbar = browser.ui.menuBars.menuItems.matching(
        NSPredicate(format: "title IN %@", ["Hide Toolbar", "Show Toolbar"])
      ).firstMatch
      XCTAssertTrue(toolbar.appears(within: 10), "The View menu has no Hide Toolbar")
      XCTAssertFalse(toolbar.isEnabled, "Hide Toolbar is enabled during onboarding")
      browser.ui.typeKey(.escape, modifierFlags: [])
    }

    // Reopening the app, as a Dock click does, brings onboarding forward.
    _ = try Harness.run("/usr/bin/open", ["-a", browser.appPath.path])
    XCTAssertTrue(browser.onboardingWindow.exists, "Cmd+N or reopening the app closed onboarding")

    // A link from another app opens nothing, and onboarding stays.
    try await browser.openFromAnotherApp(page)
    let noWindow = try await browser.opensNoPage()
    XCTAssertTrue(noWindow, "Cmd+N, reopening the app or a link from another app opened a window during onboarding")
    XCTAssertTrue(browser.onboardingWindow.exists, "A link from another app closed onboarding")
    XCTAssertTrue(try browser.runningProcessID() != nil, "Clair quit")
  }

  /// A first run, from Get Started to a relaunch. What onboarding's last two
  /// screens choose holds in the first window and after the relaunch. A page
  /// renders, and ungoogled-chromium's first run page doesn't open, nor load by
  /// its URL (no-first-run-page.patch). And the run that did onboarding keeps
  /// the last window's Today tabs as any other does (spaces spec, "Closing a
  /// window keeps its tabs"): Chromium forces the new tab page on a first run,
  /// for as long as its process lives, whatever opens the window
  /// (always-restore.patch).
  func testGetStartedKeepsTheChoicesAndTheFirstRunKeepsItsTabs() async throws {
    try Harness.setRestoreWindows(false)
    let browser = try await startFirstRun()
    try await browser.finishOnboarding(sidebar: true, blockingCookieBanners: true)
    try require(browser.nativeWindow.appears(within: 30), "Get Started showed no browser window")
    XCTAssertFalse(browser.onboardingWindow.exists, "Onboarding's window stayed open")
    XCTAssertFalse(browser.element("clair.toolbar").exists, "The window shows a toolbar with Sidebar chosen")

    for name in ["maps", "docs"] {
      try await browser.open(url("counter.html?\(name)")).close()
    }
    let docsShown = await browser.waitForActiveRow("Counter docs")
    try require(docsShown, "Counter docs isn't active: \(browser.activeRow ?? "none")")

    let tab = try await browser.open(page)
    let height = try await tab.evaluate("document.getElementById('rendered').getBoundingClientRect().height")
    XCTAssertGreaterThan(height as? Double ?? 0, 0, "The test page has no rendered text in a first run")
    let shot = try await tab.send("Page.captureScreenshot")
    XCTAssertFalse(shot["data"] as? String ?? "" == "", "The page has no pixels in a first run")
    let result = try await tab.send("Page.navigate", ["url": "chrome://ungoogled-first-run"])
    XCTAssertNotNil(result["errorText"], "chrome://ungoogled-first-run loaded: \(result)")
    tab.close()
    browser.ui.typeKey("w", modifierFlags: .command)
    let docsAgain = await browser.waitForActiveRow("Counter docs")
    try require(docsAgain, "Cmd+W didn't close the first run page's tab: \(browser.tabTitles)")
    // Chromium opens its first run tabs with the first window, long since.
    let firstRunTabs = try await browser.pageTargets().filter { $0.url.contains("ungoogled-first-run") }
    XCTAssertTrue(firstRunTabs.isEmpty, "A first run opened \(firstRunTabs.map(\.url))")

    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    try await browser.waitForReopenedWindow(on: "Home", showing: "Counter docs", "from the Dock")
    let kept = await browser.waitForTabs(30) { $0 == ["Counter docs", "Counter maps"] }
    XCTAssertTrue(kept, "The first run's Today tabs didn't come back: \(browser.tabTitles)")

    try await relaunch(browser, waitsForPage: true)
    try require(browser.nativeWindow.appears(within: 30), "The relaunch showed no browser window")
    XCTAssertFalse(browser.onboardingWindow.exists, "Onboarding showed again after Get Started")
    XCTAssertFalse(browser.element("clair.toolbar").exists, "The window shows a toolbar after a relaunch")
    try browser.openPrivacyPage()
    for category in ["ads", "trackers", "cookieBanners"] {
      XCTAssertEqual(browser.isBlocking(category), true, "\(category): its switch is off after a relaunch")
    }
  }

  // MARK: An import in onboarding

  private static let todayPages = ["wiki/Africa", "wiki/Asia", "wiki/Dog", "news.ycombinator.com", "weather.com"]

  /// Arc's import on onboarding's import screen, up to its summary's counts.
  private func importArc(_ browser: Browser) async throws -> String {
    try browser.clickOnboarding("clair.onboarding.next")
    let card = browser.onboardingElement("clair.importSource.arc")
    try require(card.appears(within: 15), "The import screen has no Arc card")
    card.click()
    try browser.clickOnboarding("clair.dialogDefault")
    let details = await Harness.wait(for: 15) { browser.onboardingTitle == "Import from Arc" }
    try require(details, "Continue didn't show Arc's step: \(browser.onboardingTitle ?? "no title")")
    if browser.onboardingElement("clair.dialogDefault").label == "Continue" {
      try browser.clickOnboarding("clair.dialogDefault")
      let extensions = await Harness.wait(for: 15) { browser.onboardingTitle == "Import your extensions" }
      try require(extensions, "Continue didn't show the extensions: \(browser.onboardingTitle ?? "no title")")
    }
    try browser.clickOnboarding("clair.dialogDefault")
    let done = await Harness.wait(for: 240) { browser.onboardingTitle == "Import Complete" }
    try require(done, "The import didn't finish: \(browser.onboardingTitle ?? "no title")")
    return browser.onboardingWindow.descendants(matching: .any).matching(identifier: "clair.importCount")
      .allElementsBoundByIndex.map { ($0.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? $0.label }
      .joined(separator: "\n")
  }

  /// Checks that the window has Arc's Today tabs, `when`.
  private func expectTodayTabs(_ browser: Browser, _ when: String) async throws {
    let shown = await Harness.wait(for: 30) {
      let urls = try await browser.pageTargets().map(\.url)
      return Self.todayPages.allSatisfy { page in urls.contains { $0.contains(page) } }
    }
    let urls = try await browser.pageTargets().map(\.url)
    XCTAssertTrue(shown, "The window doesn't have Arc's Today tabs \(when): \(urls)")
  }

  /// An import's Today tabs open in the first window, with only what Arc
  /// brought saved as profiles and Spaces. The tabs the user hasn't opened
  /// come back too, of every profile and on the Space the window showed,
  /// after the window closes and after a relaunch: they have never loaded, so
  /// only the importer tells the session their URLs. Their pages load after
  /// the relaunch.
  ///
  /// A runtime test for the first run and for what's written to disk and
  /// read by another launch: the session, the profiles and the Spaces.
  func testAnImportsTodayTabsOpenInTheFirstWindowAndSurviveAClose() async throws {
    try Harness.setRestoreWindows(false)
    try home.addArc()
    let browser = try await startFirstRun()
    let counts = try await importArc(browser)
    XCTAssertTrue(counts.contains("8 Today tabs"), "The summary doesn't count Arc's Today tabs: \(counts)")
    XCTAssertTrue(counts.contains("3 Spaces"), "The summary doesn't count Arc's Spaces: \(counts)")
    try browser.clickOnboarding("clair.onboarding.continue")
    try browser.clickOnboarding("clair.onboarding.privacyContinue")
    try browser.clickOnboarding("clair.onboarding.getStarted")
    try require(browser.nativeWindow.appears(within: 30), "Get Started showed no browser window")
    try await expectTodayTabs(browser, "after Get Started")
    let space = browser.spaceName

    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    let reopened = await browser.waitForSpace(space, seconds: 60)
    XCTAssertTrue(reopened, "The window reopened on \(browser.spaceName), not on \(space), where it was closed")
    try await expectTodayTabs(browser, "after the window closed and reopened")

    try await browser.quit()
    // Read while Clair is quit, only what Arc brought: the first run's
    // profile and Space became Arc's, with no "Home" beside them.
    let profiles = try browser.profileNames().values.sorted()
    XCTAssertEqual(profiles, ["Work", "Your Arc"], "Profiles after an import in onboarding: \(profiles)")
    let spaces = try browser.spaceRecords().values.compactMap { $0["name"] as? String }.sorted()
    XCTAssertEqual(spaces, ["Space 1", "Space 2", "Space 3"], "Spaces after an import in onboarding: \(spaces)")
    try await browser.start(environment: home.environment, waitsForPage: true)
    let back = await browser.waitForSpace(space, seconds: 60)
    XCTAssertTrue(back, "Clair came back on \(browser.spaceName), not on \(space)")
    try await expectTodayTabs(browser, "after a relaunch")
    // Its page loads. Chromium killed each one that had never loaded before the
    // quit, as the session held no valid sequence number for it. Selected, as
    // Chromium loads the others a few at a time, and one of Arc's sites that
    // never finishes would hold this one back.
    let title = "Clair runtime test page"
    let row = browser.tabRow("Europe - Wikipedia") ?? browser.tabRow(title)
    try XCTUnwrap(row, "The imported tab has no row after a relaunch: \(browser.tabTitles)").click()
    let loads = await Harness.wait(for: 60) {
      let page = try await browser.session(endingWith: "?arc-today")
      defer { page.close() }
      return try await page.evaluate("document.title") as? String == title
    }
    XCTAssertTrue(loads, "An imported tab's page doesn't load after a relaunch")
  }

  /// A quit before Get Started, here on the import's last screen: onboarding
  /// shows again from its welcome screen, with no browser window, and the
  /// import's Today tabs are kept for the first window it opens.
  ///
  /// A runtime test for the first run, and for an import's tabs read by
  /// another launch.
  func testAQuitBeforeGetStartedShowsOnboardingAgainAndKeepsTodayTabs() async throws {
    try home.addArc()
    let browser = try await startFirstRun()
    let counts = try await importArc(browser)
    XCTAssertTrue(counts.contains("8 Today tabs"), "The summary doesn't count Arc's Today tabs: \(counts)")

    try await relaunch(browser, waitsForPage: false)
    try browser.waitForOnboarding()
    XCTAssertTrue(
      browser.onboardingElement("clair.onboarding.welcome").exists, "Onboarding didn't start from the welcome screen")
    let noPage = try await browser.opensNoPage()
    XCTAssertTrue(noPage, "A browser window opened beside onboarding after the relaunch")

    try await browser.finishOnboarding()
    try await expectTodayTabs(browser, "after a quit before Get Started")
  }
}
