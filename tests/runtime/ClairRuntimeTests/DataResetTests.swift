// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import XCTest

extension Browser {
  /// Opens Settings on its Advanced page and clicks "Delete All Data &
  /// Reset…", up to its dialog.
  func openDataResetDialog() throws {
    ui.typeKey(",", modifierFlags: .command)
    let page = ui.toolbars.buttons["Advanced"]
    try require(page.waitForExistence(timeout: 15), "Settings has no Advanced page")
    page.click()
    let window = ui.windows["Advanced"]
    try require(window.waitForExistence(timeout: 10), "The Advanced page didn't open")
    let button = window.descendants(matching: .any).matching(identifier: "clair.deleteAllDataButton").firstMatch
    try require(button.waitForExistence(timeout: 10), "The Advanced page has no Delete All Data & Reset…")
    button.click()
    try require(dialog.waitForExistence(timeout: 10), "Delete All Data & Reset… didn't ask")
    XCTAssertTrue(dialog.staticTexts["Delete all data and reset Clair?"].exists, "The dialog isn't the reset's")
  }

  /// Clicks the open dialog's "Delete and Quit" and waits for Clair's process
  /// to end, which nothing may hold up by asking.
  func confirmDataReset() async throws {
    let delete = dialogButton("clair.dialogDestructive")
    try require(delete.appears(within: 5), "The dialog has no Delete and Quit button")
    delete.click()
    let ended = await Harness.wait(for: 60) { try self.runningProcessID() == nil }
    try require(ended, "Clair didn't quit for the reset")
  }
}

/// Settings › Advanced › Delete All Data & Reset… (add-data-reset design D8):
/// what a reset deletes and keeps, and the first run that follows. It deletes
/// Clair's real data folder, preferences and keychain item, as the rest of the
/// suite does.
@MainActor
final class DataResetTests: NativeWindowTestCase {
  private let library = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library")
  private var support: URL { library.appending(path: "Application Support") }
  private var caches: URL { library.appending(path: "Caches") }
  /// Clair's default data folder.
  private var dataFolder: URL { support.appending(path: "Clair") }
  private let webApps = FileManager.default.homeDirectoryForCurrentUser
    .appending(path: "Applications/Clair Apps.localized")
  private var hadWebApps = false
  private var createdWebApps: [URL] = []

  override func setUp() async throws {
    // Two launches with a quit between, or the leftovers' 4 minutes.
    executionTimeAllowance = 600
    try await super.setUp()
    try removeLeftovers()
    hadWebApps = exists(webApps)
  }

  override func tearDown() async throws {
    createdWebApps.forEach { try? FileManager.default.removeItem(at: $0) }
    if !hadWebApps {
      try? FileManager.default.removeItem(at: webApps)
    }
    try await super.tearDown()
    try removeLeftovers()
  }

  // MARK: Helpers

  private func exists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path)
  }

  /// The folders a reset moved aside in `folder` and that aren't deleted yet.
  private func leftovers(in folder: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.hasPrefix("Clair") && $0.pathExtension == "CHROME_DELETE" }
  }

  private func removeLeftovers() throws {
    for folder in try leftovers(in: support) + leftovers(in: caches) {
      try FileManager.default.removeItem(at: folder)
    }
    try? FileManager.default.removeItem(at: support.appending(path: "Clair.RESET_PENDING"))
  }

  private func write(_ text: String, to file: URL) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: file)
  }

  /// The value of Clair's preference `key`, or nil when it isn't set.
  private func preference(_ key: String) throws -> String? {
    let result = try Harness.run("/usr/bin/defaults", ["read", Harness.bundleID, key])
    return result.status == 0 ? result.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
  }

  /// The keys in Clair's preferences. A deleted domain can stay as an empty
  /// file, which `defaults read` reads without an error.
  private func preferenceKeys() throws -> [String] {
    let export = try Harness.run("/usr/bin/defaults", ["export", Harness.bundleID, "-"])
    let domain = try PropertyListSerialization.propertyList(from: Data(export.output.utf8), format: nil)
    return try XCTUnwrap(domain as? [String: Any]).keys.sorted()
  }

  /// What's in `folder`, hidden files included; nothing when it's gone.
  private func contents(of folder: URL) -> [String] {
    (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []
  }

  private func hasKeychainItem() throws -> Bool {
    try Harness.run("/usr/bin/security", ["find-generic-password", "-s", "Clair Safe Storage"]).status == 0
  }

  /// How many slow downloads the server has been asked for.
  private func slowDownloads() async throws -> Int {
    let url = try XCTUnwrap(URL(string: "\(fixture.baseURL)/hits?slow-download"))
    let (data, _) = try await URLSession.shared.data(from: url)
    return Int(String(decoding: data, as: UTF8.self)) ?? 0
  }

  /// Starts a download from `tab` that stays in progress.
  private func startSlowDownload(_ tab: DevToolsSession) async throws {
    let before = try await slowDownloads()
    _ = try await tab.evaluate("location.href = '/slow-download'; 1")
    let started = await Harness.wait(for: 30) { try await self.slowDownloads() > before }
    try require(started, "The slow download didn't start")
  }

  /// Opens an incognito window and returns a session on its tab, at `page`.
  private func openIncognitoPage(_ browser: Browser) async throws -> DevToolsSession {
    let before = Set(try await browser.pageTargets().map(\.id))
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let window = browser.ui.windows.containing(.staticText, identifier: "Incognito").firstMatch
    try require(window.waitForExistence(timeout: 30), "No incognito window opened")
    var target: Browser.Target?
    let listed = await Harness.wait(for: 30) {
      target = try await browser.pageTargets().first { !before.contains($0.id) }
      return target != nil
    }
    try require(listed, "The incognito window has no tab")
    let tab = try await browser.session(onTarget: XCTUnwrap(target).id)
    try await tab.navigate(to: page)
    return tab
  }

  /// Puts a web app named `name` among Clair's, made from the data folder
  /// `folder` for all of its profiles, as Clair makes them.
  private func addWebApp(_ name: String, madeIn folder: String) throws -> URL {
    let app = webApps.appending(path: "\(name).app")
    createdWebApps.append(app)
    let info: [String: Any] = [
      "CFBundleIdentifier": "\(Harness.bundleID).app.\(UUID().uuidString)",
      "CFBundleName": name,
      "CFBundlePackageType": "APPL",
      "CrAppModeUserDataDir": "\(folder)/-/Web Applications/_crx_clairresettest",
    ]
    let plist = app.appending(path: "Contents/Info.plist")
    try FileManager.default.createDirectory(
      at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist)
    return app
  }

  // MARK: Tests

  /// A full reset with everything that would usually hold a quit up or ask
  /// about it: two profiles, Warn before quitting, a page that asks before
  /// it's left, and downloads in a normal and an incognito window.
  func testResetDeletesEverythingAndStartsOver() async throws {
    let browser = try Browser(defaultDataDirectory: true)
    self.browser = browser
    // As an existing user has it. --no-first-run never writes it, and without
    // it the last launch would be a first run whatever the reset deleted.
    let firstRun = dataFolder.appending(path: "First Run")
    try write("", to: firstRun)
    try Harness.setShowsToolbar(false)
    try await browser.start()
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")

    let downloads = try await browser.allowDownloads(to: browser.workDirectory.appending(path: "downloads"))
    defer { downloads.close() }
    let tab = try await browser.open(page)
    defer { tab.close() }
    // Saving a cookie makes Chromium create its storage key.
    _ = try await tab.evaluate("document.cookie = 'clair=1; max-age=3600'; document.cookie")
    let hasItem = await Harness.wait(for: 60) { try self.hasKeychainItem() }
    try require(hasItem, "No \"Clair Safe Storage\" keychain item")

    try browser.openProfilesPage()
    try await browser.addProfile("Work")
    browser.ui.windows["Profiles"].typeKey("w", modifierFlags: .command)
    let twoProfiles = await Harness.wait(for: 30) {
      try FileManager.default.contentsOfDirectory(atPath: self.dataFolder.path).contains { $0.hasPrefix("Profile ") }
    }
    try require(twoProfiles, "The second profile has no folder")

    browser.nativeWindow.click()
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")
    try await startSlowDownload(tab)
    let incognito = try await openIncognitoPage(browser)
    defer { incognito.close() }
    try await startSlowDownload(incognito)

    // Neither Return nor Esc deletes anything.
    try browser.openDataResetDialog()
    let warns = browser.ui.switches["clair.warnBeforeQuittingToggle"]
    XCTAssertEqual(PeekTests.isOn(warns), true, "Warn before quitting isn't on")
    browser.ui.typeKey(.return, modifierFlags: [])
    browser.ui.typeKey(.escape, modifierFlags: [])
    try await Task.sleep(for: .seconds(2))
    try require(try browser.runningProcessID() != nil, "Return or Esc quit Clair")
    XCTAssertFalse(browser.dialog.exists, "Esc left the dialog open")
    XCTAssertTrue(exists(firstRun), "Return or Esc deleted data")
    XCTAssertTrue(exists(caches.appending(path: "Clair")), "There's no cache folder to delete")

    try browser.openDataResetDialog()
    try await browser.confirmDataReset()

    // Gone from where a launch looks as soon as Clair has quit.
    // Chromium's helper that deletes the app's code-sign clone, which outlives
    // Clair, may have made the data folder again, empty (design F11).
    XCTAssertEqual(contents(of: dataFolder), [], "The data folder still has data")
    XCTAssertFalse(exists(caches.appending(path: "Clair")), "The cache folder is still there")
    XCTAssertEqual(try preferenceKeys(), [], "Clair's preferences are still there")
    XCTAssertFalse(try hasKeychainItem(), "The keychain item is still there")
    // And from the disk without another launch.
    let deleted = await Harness.wait(for: 60) {
      try self.leftovers(in: self.support).isEmpty && self.leftovers(in: self.caches).isEmpty
    }
    XCTAssertTrue(deleted, "The moved data wasn't deleted")
    XCTAssertEqual(contents(of: dataFolder), [], "Something wrote to the data folder after Clair quit")
    XCTAssertNil(try browser.runningProcessID(), "Clair reopened after the reset")
    XCTAssertFalse(exists(support.appending(path: "Clair.RESET_PENDING")), "The reset left its marker")

    // With search suggestions as they come, or the harness would write a
    // preferences file into the new data folder first.
    try await browser.start(searchSuggestions: true, waitsForPage: false, allowsFirstRun: true)
    try browser.waitForOnboarding()
    XCTAssertTrue(
      browser.onboardingElement("clair.onboarding.welcome").exists, "Onboarding didn't start from its welcome screen")
    let noPage = try await browser.opensNoPage()
    XCTAssertTrue(noPage, "A browser window opened beside onboarding")
    XCTAssertNil(try preference("ClairShowsToolbar"), "A setting survived the reset")
    let profiles = try FileManager.default.contentsOfDirectory(atPath: dataFolder.path)
    XCTAssertFalse(profiles.contains { $0.hasPrefix("Profile ") }, "The second profile survived: \(profiles)")
  }

  /// A copy with a data folder of its own, reset with no browser window open,
  /// leaves everything the default folder has or shares (design D6, F10).
  func testResettingAnotherDataFolderKeepsTheDefaultOne() async throws {
    // What an ordinary Clair would have, without launching one.
    let kept = dataFolder.appending(path: "Default/kept.txt")
    try write("kept", to: kept)
    let keptLeftover = caches.appending(path: "Clair.CHROME_DELETE/kept.txt")
    try write("kept", to: keptLeftover)
    try Harness.setShowsToolbar(false)
    let added = try Harness.run(
      "/usr/bin/security", ["add-generic-password", "-s", "Clair Safe Storage", "-a", "Clair", "-w", "test"])
    try require(added.status == 0, "Couldn't add a keychain item: \(added.output)")

    let browser = try await startBrowser()
    let copy = try XCTUnwrap(browser.userDataDirectory)
    // Chromium resolves --user-data-dir, and its web apps name that path.
    let resolved = try XCTUnwrap(realpath(copy.path, nil))
    defer { free(resolved) }
    let copyPath = String(cString: resolved)
    let copysApp = try addWebApp("Clair Reset Test Copy", madeIn: copyPath)
    let neighboursApp = try addWebApp("Clair Reset Test Neighbour", madeIn: "\(copyPath) Test")
    let defaultsApp = try addWebApp("Clair Reset Test Default", madeIn: dataFolder.path)

    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].click()
    let closed = await Harness.wait(for: 30) { try await browser.pageTargets().isEmpty }
    try require(closed, "The window didn't close")

    try browser.openDataResetDialog()
    try await browser.confirmDataReset()

    XCTAssertFalse(exists(copy), "The copy's data folder is still there")
    XCTAssertFalse(exists(copysApp), "The copy's web app is still there")
    let deleted = await Harness.wait(for: 60) { try browser.itemsBesideApp().isEmpty }
    let left = try browser.itemsBesideApp()
    XCTAssertTrue(deleted, "The copy's data wasn't deleted: \(left)")

    XCTAssertTrue(exists(kept), "The default data folder was deleted")
    XCTAssertTrue(exists(keptLeftover), "The copy deleted the default folder's leftover caches")
    XCTAssertEqual(try preference("ClairShowsToolbar"), "0", "Clair's preferences were deleted")
    XCTAssertTrue(try hasKeychainItem(), "The keychain item was deleted")
    XCTAssertTrue(exists(defaultsApp), "The default folder's web app was deleted")
    XCTAssertTrue(exists(neighboursApp), "The web app of a folder named alike was deleted")
  }

  /// What an interrupted reset left is deleted by the next launch, once, and
  /// not what only looks like it or a data folder in use (design D3).
  func testALaunchDeletesWhatAResetLeft() async throws {
    for folder in [support, caches] {
      for name in ["Clair.CHROME_DELETE", "Clair (1).CHROME_DELETE"] {
        try write("left", to: folder.appending(path: "\(name)/Default/left.txt"))
      }
    }
    let another = caches.appending(path: "Clair Test.CHROME_DELETE/kept.txt")
    try write("kept", to: another)
    // Stopped once the data folder had moved, before the rest.
    let marker = support.appending(path: "Clair.RESET_PENDING")
    try write("", to: marker)
    try Harness.setShowsToolbar(false)
    let app = try addWebApp("Clair Reset Test Default", madeIn: dataFolder.path)
    let added = try Harness.run(
      "/usr/bin/security",
      ["add-generic-password", "-s", "Clair Safe Storage", "-a", "Clair", "-j", "left by a reset", "-w", "test"])
    try require(added.status == 0, "Couldn't add a keychain item: \(added.output)")

    let browser = try await startBrowser(defaultDataDirectory: true)
    XCTAssertFalse(exists(marker), "The launch kept the marker")
    XCTAssertNil(try preference("ClairShowsToolbar"), "The launch kept the preferences")
    XCTAssertFalse(exists(app), "The launch kept the web app")
    // This launch may have made an item of its own by now.
    let item = try Harness.run("/usr/bin/security", ["find-generic-password", "-s", "Clair Safe Storage"])
    XCTAssertFalse(item.output.contains("left by a reset"), "The launch kept the keychain item")
    // Chromium sweeps once start-up is over: when a visible page has loaded,
    // or after 3 minutes at most (F4).
    let tab = try await browser.open(page)
    defer { tab.close() }
    let deleted = await Harness.wait(for: 240) {
      try (self.leftovers(in: self.support) + self.leftovers(in: self.caches))
        .allSatisfy { $0.lastPathComponent == "Clair Test.CHROME_DELETE" }
    }
    let left = try leftovers(in: support) + leftovers(in: caches)
    XCTAssertTrue(deleted, "The launch left \(left.map(\.path))")
    XCTAssertTrue(exists(another), "The launch deleted another folder's cache")
    XCTAssertTrue(exists(dataFolder.appending(path: "Default")), "The launch deleted the data folder itself")

    // With a data folder that's been in use, a marker deletes nothing.
    try await browser.quit()
    try write("", to: dataFolder.appending(path: "First Run"))
    try write("", to: marker)
    try Harness.setShowsToolbar(false)
    try await browser.start()
    XCTAssertFalse(exists(marker), "The second launch kept the marker")
    XCTAssertEqual(try preference("ClairShowsToolbar"), "0", "A marker deleted the preferences of a folder in use")
  }
}
