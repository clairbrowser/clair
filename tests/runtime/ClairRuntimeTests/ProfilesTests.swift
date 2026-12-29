// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Opens Settings on its Profiles page.
  func openProfilesPage() throws {
    ui.typeKey(",", modifierFlags: .command)
    let page = ui.toolbars.buttons["Profiles"]
    try require(page.waitForExistence(timeout: 15), "Settings has no Profiles page")
    page.click()
    try require(ui.windows["Profiles"].waitForExistence(timeout: 10), "The Profiles page didn't open")
  }

  /// The Profiles list's rows, in order, as "name" or "name, 2 Spaces".
  var profileRows: [XCUIElement] {
    ui.windows["Profiles"].descendants(matching: .any).matching(identifier: "clair.profileRow").allElementsBoundByIndex
  }

  func profileRow(_ name: String) -> XCUIElement? {
    profileRows.first { $0.label.hasPrefix(name) }
  }

  func settingsElement(_ identifier: String) -> XCUIElement {
    ui.windows["Profiles"].descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// A part of the dialog on any window (DialogTests' `dialog`).
  func dialogElement(_ identifier: String) -> XCUIElement {
    dialog.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// The enabled menu item titled `title` in the menu that's open, or nil
  /// when none shows in time: not one of the same title in a closed menu, such
  /// as Spaces › Change Profile's, nor a disabled header, such as a profile's
  /// name in a popup grouped by profile.
  private func shownMenuItem(_ title: String) async -> XCUIElement? {
    var found: XCUIElement?
    _ = await Harness.wait(for: 5) {
      found = self.ui.menuItems.matching(NSPredicate(format: "title == %@", title)).allElementsBoundByIndex
        .first { $0.isHittable && $0.isEnabled }
      return found != nil
    }
    return found
  }

  /// `shownMenuItem`, which must show.
  func openMenuItem(_ title: String) async throws -> XCUIElement {
    guard let item = await shownMenuItem(title) else { throw HarnessError("No open menu has \(title)") }
    return item
  }

  /// Opens `popup`'s menu and chooses `title` in it. A menu that has closed
  /// again gets one more click: on a busy runner the click's release can come
  /// half a second late, and AppKit takes that for a press and hold, whose
  /// release over the button closes the menu.
  func choose(_ title: String, from popup: XCUIElement) async throws {
    popup.click()
    if let item = await shownMenuItem(title) {
      item.click()
      return
    }
    popup.click()
    try await openMenuItem(title).click()
  }

  /// Types `name` into the open dialog's field and presses its default
  /// button.
  func answerDialog(field: String, with name: String) throws {
    let input = dialogElement(field)
    // The dialog was waited for, and the click gives the field the focus.
    try require(input.appears(within: 10), "The dialog has no field \(field)")
    input.click()
    input.typeKey("a", modifierFlags: .command)
    input.typeText(name)
    dialogElement("clair.dialogDefault").click()
  }

  /// Adds a profile from Settings › Profiles, which must be open.
  func addProfile(_ name: String) async throws {
    settingsElement("clair.profilesAdd").click()
    try require(dialog.waitForExistence(timeout: 10), "Add didn't ask for a name")
    let create = dialogElement("clair.dialogDefault")
    XCTAssertFalse(create.isEnabled, "Create Profile is on before a name is typed")
    try answerDialog(field: "clair.newProfileName", with: name)
    let listed = await Harness.wait(for: 30) { self.profileRow(name) != nil }
    try require(listed, "\(name) isn't in the Profiles list")
  }

  /// Creates a Space from the Spaces menu on `profile`, chosen in the form's
  /// popup, and waits for the window to show it.
  func createSpace(_ name: String, profile: String? = nil) async throws {
    try chooseSpacesItem("New Space…")
    let field = element("clair.newSpaceName")
    try require(field.waitForExistence(timeout: 10), "The New Space form didn't open")
    field.click()
    field.typeText(name)
    if let profile {
      // The form was waited for before typing the name.
      let popup = element("clair.profilePopup")
      try require(popup.appears(within: 5), "The form has no profile popup")
      try await choose(profile, from: popup)
    }
    element("clair.createSpace").click()
    let shown = await waitForSpace(name, seconds: 30)
    try require(shown, "The window doesn't show the new Space \(name): \(spaceName)")
    ui.typeKey(.escape, modifierFlags: [])
  }

  /// Chooses `profile` in the Space header's Set Profile menu.
  func setProfileFromHeader(_ profile: String) async throws {
    element("clair.spaceHeader").rightClick()
    let menu = try await openMenuItem("Set Profile")
    menu.hover()
    try await openMenuItem(profile).click()
  }

  /// Whether `tab`'s page sees the cookie the cookie page sets.
  func hasCookie(_ tab: DevToolsSession) async throws -> Bool {
    try await tab.evaluate("window.hasCookie()") as? Bool ?? false
  }

  /// The native windows on screen.
  var visibleNativeWindowCount: Int {
    ui.nativeWindowQuery.count
  }
}

/// Profiles, driven through Settings, the Space menus and the New Space form,
/// with the counter page, whose state shows that a tab kept its page, and the
/// cookie page, whose cookie shows which profile a page uses.
@MainActor
final class ProfilesTests: NativeWindowTestCase {
  /// Chromium's name for the first profile.
  static let defaultProfile = "Your Clair"

  func counter(_ name: String) -> String { url("counter.html?\(name)") }
  func cookie(_ name: String) -> String { url("cookie.html?\(name)") }

  /// Starts with Home on the default profile, a "Work" profile and a Space
  /// "Work" using it, shown.
  func startWithWorkProfile(arguments: [String] = []) async throws -> (Browser, DevToolsSession) {
    try Harness.setRestoreWindows(false)
    let (browser, tab) = try await startWithPage("counter.html?home", arguments: arguments)
    try browser.openProfilesPage()
    try await browser.addProfile("Work")
    browser.ui.windows["Profiles"].typeKey("w", modifierFlags: .command)
    browser.nativeWindow.click()
    try await browser.createSpace("Work", profile: "Work")
    return (browser, tab)
  }

  /// Work's downloads, listed while the window shows Home, on the default
  /// profile: a PDF, moved and renamed since, which opens in Work from where it
  /// is, one over plain HTTP, which downloads with no question and leaves the
  /// list from its menu, two that end without a file and say why, and a download
  /// still running once Work has no tab, which can be cancelled.
  ///
  /// A runtime test for the engine: it follows each profile's downloads,
  /// opens a file in the profile it's from, marks one over HTTP for macOS to
  /// check, says why a download failed and names one that never had a file,
  /// leaves the file of one it takes off the list, and keeps a profile loaded
  /// while it downloads.
  func testDownloadsOfAnotherProfile() async throws {
    try Harness.setRestoreWindows(false)
    let browser = try Browser()
    self.browser = browser
    let folder = browser.workDirectory.appending(path: "downloads")
    try browser.addProfile("Work", savingDownloadsTo: folder)
    try await browser.start(arguments: ["--host-resolver-rules=MAP insecure.test 127.0.0.1"])
    let home = try await browser.open(counter("home"))
    home.close()
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    try await browser.createSpace("Work", profile: "Work")
    // Before anything is downloaded: never to the user's own Downloads.
    let work = try await browser.open("chrome://settings/downloads")
    var saves: String?
    _ = await Harness.wait(for: 15) {
      saves = try await work.evaluate(
        "(async () => (await new Promise(r => chrome.settingsPrivate.getPref('download.default_directory', r))).value)()")
        as? String
      return saves != nil
    }
    try require(saves == folder.path, "Work saves its downloads to \(saves ?? "nothing"), not to the test's folder")
    try await work.navigate(to: counter("work"))
    defer { work.close() }
    func value() -> String { browser.element("clair.downloads").value as? String ?? "" }

    _ = try await work.evaluate("location.href = '/download/clair.pdf'; 1")
    browser.ui.typeKey("1", modifierFlags: .control)
    var shown = await browser.waitForSpace("Home")
    try require(shown, "Ctrl+1 didn't show Home")
    let marked = await Harness.wait(for: 30) { value() == "New" }
    XCTAssertTrue(marked, "Home doesn't mark Work's finished download")
    let moved = folder.appending(path: "Moved/renamed.pdf")
    try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.moveItem(at: folder.appending(path: "clair.pdf"), to: moved)
    try await browser.openDownloads(count: 1, "Work's PDF is done")
    browser.downloadRows[0].click()
    shown = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(shown, "Work's PDF didn't open in Work: \(browser.spaceName)")
    let opened = await browser.waitForTarget("/Moved/renamed.pdf", seconds: 30)
    XCTAssertTrue(opened, "The moved PDF didn't open in a tab")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The PDF opened a second window")

    // Over plain HTTP, which Chromium would hold until the user keeps it. It
    // looks only where DevTools doesn't set the folder, so not in
    // `DownloadsTests`.
    let insecure = fixture.baseURL.replacing(/\/\/[^:]+/, with: "//insecure.test")
    _ = try await work.evaluate("location.href = '\(insecure)/download/clair.pdf'; 1")
    let overHTTP = folder.appending(path: "clair.pdf")
    let saved = await Harness.wait(for: 15) { FileManager.default.fileExists(atPath: overHTTP.path) }
    XCTAssertTrue(saved, "The PDF over HTTP didn't download by itself")
    XCTAssertGreaterThan(
      getxattr(overHTTP.path, "com.apple.quarantine", nil, 0, 0, 0), 0,
      "The PDF over HTTP isn't marked for macOS to check")
    // Seen, so that only what fails next marks the button.
    try await browser.openDownloads(count: 2, "A PDF over HTTP is here")
    // It's where the first PDF was, which is still found where that was moved.
    XCTAssertEqual(
      browser.downloadRows.map { $0.label.prefix(while: { $0 != "," }) }, ["renamed.pdf", "clair.pdf"],
      "The moved PDF is taken for the one that has its old path")

    // A file the server doesn't have, whose error page is HTML, and one that would
    // be saved over itself, which never gets a file's name.
    browser.card.hover()
    _ = try await work.evaluate(
      "document.body.insertAdjacentHTML('beforeend', '<a id=missing href=\"/missing.bin\" download>'); "
        + "document.getElementById('missing').click(); 1")
    let failed = await Harness.wait(for: 15) { value() == "New" }
    XCTAssertTrue(failed, "The downloads button doesn't mark the failed download")
    try await browser.openDownloads(count: 3, "A file is missing")
    let own = folder.appending(path: "own.bin")
    try Data("Clair".utf8).write(to: own)
    _ = try await work.send("Page.navigate", ["url": own.absoluteString])
    try await browser.openDownloads(count: 4, "A file was downloaded onto itself")
    let ended = browser.downloadRows.suffix(2).map { $0.value as? String ?? "" }
    XCTAssertEqual(ended, ["missing.bin, File not available", "own.bin, Already downloaded"])

    // A running one, once Work's tabs have closed and its browser with them.
    _ = try await work.evaluate("location.href = '/slow-download'; 1")
    let running = await Harness.wait(for: 30) { value().hasSuffix("%") }
    try require(running, "Work's download didn't start")
    browser.ui.typeKey("1", modifierFlags: .control)
    shown = await browser.waitForSpace("Home")
    try require(shown, "Ctrl+1 didn't show Home again")
    let session = try await browser.browserSession()
    defer { session.close() }
    for target in try await browser.pageTargets() where !target.url.hasSuffix("?home") {
      _ = try await session.send("Target.closeTarget", ["targetId": target.id])
    }
    let onlyHome = await Harness.wait(for: 30) { try await browser.pageTargets().count == 1 }
    try require(onlyHome, "Work's tabs didn't close: \(try await browser.pageTargets().map(\.url))")
    try await browser.openDownloads(count: 4, "Work has no tab")
    XCTAssertTrue(
      browser.downloadRows[3].label.contains("slow.bin"),
      "The newest download isn't last: \(browser.downloadRows[3].label)")
    browser.downloadRows[0].rightClick()
    let remove = browser.ui.menuItems["Remove from List"]
    try require(remove.waitForExistence(timeout: 5), "The PDF's row has no menu")
    remove.click()
    // The older one takes its row, and isn't taken for the file it leaves behind.
    let removed = await Harness.wait(for: 15) { browser.downloadRows.first?.label.hasPrefix("renamed.pdf") == true }
    XCTAssertTrue(removed, "Remove from List didn't take the PDF off the list: \(browser.downloadRows.map(\.label))")
    try await browser.openDownloads(count: 4, "The PDF over HTTP is off the list")
    XCTAssertTrue(FileManager.default.fileExists(atPath: overHTTP.path), "Remove from List deleted the PDF")
    let row = browser.downloadRows[3]
    XCTAssertTrue(row.label.contains("slow.bin"), "The wrong download left the list: \(row.label)")
    browser.clickButton(ofDownload: row)
    // Nothing keeps Work loaded now, so its rows may go too.
    let cancelled = await Harness.wait(for: 30) { !value().hasSuffix("%") }
    XCTAssertTrue(cancelled, "The download of a profile with no tab wasn't cancelled")
  }

  func testProfilesInSettingsAndTheMenuBar() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, tab) = try await startWithPage("counter.html?a")
    defer { tab.close() }
    // The menu bar has no Profiles menu, and the Clair menu no "Warn Before
    // Quitting".
    XCTAssertFalse(browser.ui.menuBars.menuBarItems["Profiles"].exists, "The menu bar has a Profiles menu")
    browser.ui.menuBars.menuBarItems["Clair"].click()
    XCTAssertFalse(
      browser.ui.menuBars.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", "Warn Before Quitting"))
        .firstMatch.exists,
      "The Clair menu has Warn Before Quitting")
    browser.ui.typeKey(.escape, modifierFlags: [])

    // The Profiles page adds, renames and removes profiles in the engine;
    // the unit tests check its dialogs.
    try browser.openProfilesPage()
    XCTAssertEqual(browser.profileRows.count, 1, "There isn't one profile at first")
    try await browser.addProfile("Client")

    // Rename.
    browser.settingsElement("clair.profilesRename").click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Rename didn't open its dialog")
    try browser.answerDialog(field: "clair.renameProfileName", with: "Office")
    let renamed = await Harness.wait(for: 15) { browser.profileRow("Office") != nil }
    XCTAssertTrue(renamed, "The profile wasn't renamed")

    // Remove, after typing the name.
    let folders = try FileManager.default.contentsOfDirectory(atPath: browser.dataDirectory.path)
    browser.profileRow("Office")?.click()
    browser.settingsElement("clair.profilesRemove").click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Remove didn't ask")
    let field = browser.dialogElement("clair.deleteProfileName")
    field.click()
    field.typeText("Office")
    browser.dialogElement("clair.dialogDefault").click()
    let removed = await Harness.wait(for: 30) { browser.profileRow("Office") == nil }
    XCTAssertTrue(removed, "The profile wasn't removed")
    let created = folders.filter { $0.hasPrefix("Profile ") }
    let gone = await Harness.wait(for: 60) {
      let now = try FileManager.default.contentsOfDirectory(atPath: browser.dataDirectory.path)
      return created.allSatisfy { !now.contains($0) }
    }
    XCTAssertTrue(gone, "The removed profile's data folder is still there")
  }

  /// A Space of another profile doesn't see a cookie, in the same window at
  /// the same frame, and a third Space on the first profile does. Then,
  /// with those three Spaces: Move to within a profile keeps the page;
  /// across profiles it reopens it. Moving the active tab takes the window
  /// with it; moving another leaves a notice. A split, in Today or pinned,
  /// keeps its focused pane across profiles.
  ///
  /// A runtime test for the engine: its profiles keep the cookies apart, and
  /// it moves or reopens the tab's page.
  func testIsolationSwitchingAndMoveToSpace() async throws {
    executionTimeAllowance = 240
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    let frame = browser.nativeWindow.frame
    let sidebarWidth = browser.sidebar.frame.width

    // Home sets a cookie.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let setter = try await browser.open(cookie("set"))
    defer { setter.close() }
    let set = await Harness.wait(for: 15) { try await browser.hasCookie(setter) }
    try require(set, "The cookie page didn't set its cookie")

    // Work, of another profile, doesn't see it, in the same window.
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    try require(work, "Ctrl+2 didn't show Work")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Switching profile showed a second window")
    XCTAssertEqual(browser.nativeWindow.frame, frame, "Switching profile changed the window's frame")
    XCTAssertEqual(browser.sidebar.frame.width, sidebarWidth, "Switching profile changed the sidebar's width")
    let other = try await browser.open(cookie("work"))
    defer { other.close() }
    let leaked = try await browser.hasCookie(other)
    XCTAssertFalse(leaked, "A Space of another profile sees the cookie")

    // A third Space on the default profile sees it.
    try await browser.createSpace("Errands", profile: Self.defaultProfile)
    let same = try await browser.open(cookie("errands"))
    defer { same.close() }
    let seen = await Harness.wait(for: 15) { try await browser.hasCookie(same) }
    XCTAssertTrue(seen, "Another Space of the same profile doesn't see the cookie")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Switching back showed a second window")

    // Move to, between Home, Work and Errands. The cookie pages stay
    // where they are, as rows the moves don't touch.
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Ctrl+1 didn't show Home for the moves: \(browser.spaceName)")
    let moving = try await browser.open(counter("moving"))
    let staying = try await browser.open(counter("staying"))
    defer {
      moving.close()
      staying.close()
    }
    _ = try await moving.evaluate("window.counter = 5; 1")

    // The active tab, within the profile: the window follows it to Errands,
    // the tab still active, its page kept.
    browser.tabRow("Counter moving")?.click()
    let selected = await browser.waitForActiveRow("Counter moving")
    try require(selected, "The tab to move isn't active")
    try await moveRow("Counter moving", to: "Errands", in: browser)
    var shown = await browser.waitForSpace("Errands")
    XCTAssertTrue(shown, "Moving the active tab didn't show Errands: \(browser.spaceName)")
    var active = await browser.waitForActiveRow("Counter moving")
    XCTAssertTrue(active, "The moved tab isn't active in Errands: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.tabTitles.first, "Counter moving", "The moved tab isn't first in Errands")
    let kept = try await moving.evaluate("window.counter") as? Double
    XCTAssertEqual(kept, 5, "Moving the tab within its profile reloaded its page")
    browser.ui.typeKey("1", modifierFlags: .control)
    shown = await browser.waitForSpace("Home")
    try require(shown, "Ctrl+1 didn't show Home")
    let gone = await browser.waitForTabs { !$0.contains("Counter moving") }
    XCTAssertTrue(gone, "The moved tab is still in Home")

    // Another tab, across profiles: the window stays, and a notice says
    // where it went.
    browser.tabRow("Counter staying")?.click()
    _ = await browser.waitForActiveRow("Counter staying")
    try await moveRow("Counter home", to: "Work", in: browser)
    let notice = browser.element("clair.tabMoved")
    XCTAssertTrue(notice.waitForExistence(timeout: 10), "Moving another tab showed no notice")
    XCTAssertEqual(notice.value as? String, "Tab was moved to Work", "The notice doesn't name Work")
    XCTAssertEqual(browser.spaceName, "Home", "Moving another tab left Home")

    // The active tab, across profiles: the window follows it, reopened at
    // the top of Work.
    browser.ui.typeKey("3", modifierFlags: .control)
    shown = await browser.waitForSpace("Errands")
    try require(shown, "Ctrl+3 didn't show Errands")
    browser.tabRow("Counter moving")?.click()
    _ = await browser.waitForActiveRow("Counter moving")
    try await moveRow("Counter moving", to: "Work", in: browser)
    let followed = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(followed, "Moving the active tab didn't show Work")
    active = await browser.waitForActiveRow("Counter moving")
    XCTAssertTrue(active, "The moved tab isn't active in Work: \(browser.activeRow ?? "none")")
    XCTAssertEqual(browser.tabTitles.first, "Counter moving", "The moved tab isn't at the top of Work")
    let target = try await browser.target(endingWith: "?moving")
    try require(target != nil, "The moved tab isn't open")
    let reopened = try await browser.session(onTarget: target!.id)
    defer { reopened.close() }
    let count = try await reopened.evaluate("window.counter") as? Double
    XCTAssertEqual(count, 0, "The tab kept its page across profiles")

    // A Today split of it, shown with its leading pane focused, to Home.
    let row = try XCTUnwrap(browser.tabRow("Counter moving"))
    try browser.choose("Counter home", inSubmenu: "Split with Tab", ofMenuOf: row)
    let split = "Counter moving, Counter home"
    let made = await browser.waitForSplitRows { $0 == [split] }
    try require(made, "Split with Tab made no split: \(browser.splitRows)")
    browser.element("clair.pane.0").click()
    var focused = await browser.waitForFocusedPane(0)
    try require(focused, "A click in the leading pane didn't focus it")
    try browser.choose("Home", inSubmenu: "Move to", ofMenuOf: browser.splitRow(split))
    shown = await browser.waitForSpace("Home", seconds: 30)
    try require(shown, "Moving the shown split didn't show Home")
    focused = await browser.waitForFocusedPane(0)
    XCTAssertTrue(focused, "The split moved to another profile lost its leading pane's focus")

    // Pinned, with its trailing pane focused, back to Work.
    browser.ui.typeKey("d", modifierFlags: .command)
    browser.element("clair.pane.1").click()
    focused = await browser.waitForFocusedPane(1)
    try require(focused, "A click in the trailing pane didn't focus it")
    try browser.choose("Work", inSubmenu: "Move to", ofMenuOf: browser.splitRow(split))
    shown = await browser.waitForSpace("Work", seconds: 30)
    try require(shown, "Moving the shown pinned split didn't show Work")
    focused = await browser.waitForFocusedPane(1)
    XCTAssertTrue(focused, "The pinned split moved to another profile lost its trailing pane's focus")
  }

  /// Setting a Space's profile asks when the Space has tabs and reopens them
  /// in order; then Close Tab in an emptied Space closes the window.
  func testSettingASpacesProfileAndEmptyingIt() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    // Work lists a tab, so it asks; Cancel changes nothing.
    let inWork = try await browser.open(counter("work"))
    defer { inWork.close() }
    _ = await browser.waitForActiveRow("Counter work")
    try await browser.setProfileFromHeader(Self.defaultProfile)
    try require(browser.dialog.waitForExistence(timeout: 10), "A Space with a tab didn't ask")
    browser.dialogElement("clair.dialogCancel").click()
    XCTAssertEqual(browser.tabTitles, ["Counter work"], "Cancel changed Work's tabs")

    // Home, with tabs, one of which asks before leaving: confirming reopens
    // them in Work, in order, without the page asking.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let asks = try await browser.open(url("beforeunload.html"))
    // The page asks only after a click.
    _ = try await asks.evaluate("document.body.id = 'body'; 1")
    try await asks.click("body")
    let checker = try await browser.open(cookie("check"))
    let before = browser.tabTitles
    asks.close()
    checker.close()
    try await browser.setProfileFromHeader("Work")
    try require(browser.dialog.waitForExistence(timeout: 10), "A Space with tabs didn't ask")
    browser.dialogElement("clair.dialogDefault").click()
    let reopened = await browser.waitForTabs(30) { $0 == before }
    XCTAssertTrue(reopened, "Home doesn't list the same tabs in order: \(browser.tabTitles) vs \(before)")
    XCTAssertFalse(browser.dialog.exists, "A page asked before leaving")
    XCTAssertEqual(browser.spaceName, "Home", "The window left Home")
    let moved = try await browser.target(endingWith: "?check")
    try require(moved != nil, "The cookie page didn't come back")
    let session = try await browser.session(onTarget: moved!.id)
    defer { session.close() }
    let counter = try await browser.target(endingWith: "?home")
    XCTAssertNotNil(counter, "The counter page didn't come back")

    // Work's only tab closes, leaving the window with no tab, which the next
    // Cmd+W closes.
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    try require(work, "Ctrl+2 didn't show Work")
    _ = await browser.waitForActiveRow("Counter work")
    browser.ui.typeKey("w", modifierFlags: .command)
    let emptied = await browser.waitForNoTab()
    try require(emptied, "Closing Work's only tab didn't leave the window with no tab: \(browser.tabTitles)")
    let windowsBefore = try await browser.windowCount()
    browser.ui.typeKey("w", modifierFlags: .command)
    let closed = await Harness.wait(for: 30) { try await browser.windowCount() < windowsBefore }
    XCTAssertTrue(closed, "Cmd+W with no tab didn't close the window")

    // The window reopens on the emptied Space, with no tab, and Home's tabs
    // were kept.
    let gone = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 0 }
    try require(gone, "The window is still on screen")
    try browser.clickDockIcon()
    let windowBack = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    try require(windowBack, "The Dock icon didn't reopen the window")
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    XCTAssertTrue(onWork, "The window reopened on \(browser.spaceName), not Work")
    let empty = await browser.waitForNoTab(seconds: 30)
    XCTAssertTrue(empty, "Work shows or lists a tab: \(browser.tabTitles)")
    browser.ui.typeKey(.escape, modifierFlags: [])
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeKept = await browser.waitForTabs(30) { $0 == before }
    XCTAssertTrue(homeKept, "Home doesn't list the tabs it had: \(browser.tabTitles) vs \(before)")
  }

  func moveRow(_ title: String, to space: String, in browser: Browser) async throws {
    browser.tabRow(title)?.rightClick()
    // The row's menu's own item: the Tabs menu has one of the same title.
    let found = browser.visibleMenuItem("Move to")
    try require(found != nil, "\(title) has no Move to")
    let move = try XCTUnwrap(found)
    move.hover()
    // The submenu's own item: the Spaces menu has one of the same title.
    let item = move.menuItems[space]
    try require(item.appears(within: 5), "Move to doesn't list \(space)")
    item.click()
  }

  /// Changing the profile of a Space two windows show swaps both, including
  /// the one that only shows a still of its tab.
  func testSettingTheProfileOfASpaceTwoWindowsShow() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let second = try await browser.open(counter("second"), newWindow: true)
    defer { second.close() }
    let windows = try await browser.waitForNativeWindows(2)
    // Both show Home; the second takes Counter home, so the first shows a
    // still of it and holds no tab it shows.
    guard let taker = windows.first(where: { $0.activeRow == "Counter second" }),
      let other = windows.first(where: { $0.frame != taker.frame })
    else {
      throw HarnessError("No window shows Counter second: \(windows.map(\.activeRow))")
    }
    try require(other.spaceName == "Home" && taker.spaceName == "Home", "The windows don't both show Home")
    taker.tabRow("Counter home")?.click()
    let still = await other.waitForStill()
    try require(still, "The other window doesn't show a still of Counter home")
    let before = taker.tabTitles
    try await browser.setProfileFromHeader("Work")
    try require(browser.dialog.waitForExistence(timeout: 10), "A Space with tabs didn't ask")
    browser.dialogElement("clair.dialogDefault").click()
    // Both windows show Home in Work's profile and list its rows alike: the
    // reopened ones, and no other. The one that showed the still shows no tab,
    // with the command bar; the other shows Counter home again.
    let after = try await browser.waitForNativeWindows(2)
    let same = await Harness.wait(for: 30) {
      let titles = after.map(\.tabTitles)
      return titles.count == 2 && titles[0].sorted() == titles[1].sorted()
        && titles[0].sorted() == before.sorted()
    }
    XCTAssertTrue(same, "The windows don't list Home's tabs as expected: \(after.map(\.tabTitles)) from \(before)")
    XCTAssertTrue(after.allSatisfy { $0.spaceName == "Home" }, "A window left Home")
    let reopened = await taker.waitForActiveRow("Counter home")
    XCTAssertTrue(reopened, "The window that showed Counter home shows \(taker.activeRow ?? "none")")
    let empty = await Harness.wait(for: 15) { browser.showsNoTab(in: other.element) }
    XCTAssertTrue(empty, "The window that showed the still shows \(other.activeRow ?? "a page")")
    XCTAssertFalse(other.showsStill || taker.showsStill, "A window shows a still")
    XCTAssertTrue(
      other.element("clair.commandBarField").waitForExistence(timeout: 5), "The still's end opened no command bar")
  }

  /// In full screen, Work covers Home's full-screen window. When Home's
  /// window closes under it, as its only tab closes from outside Clair,
  /// Work's window stays, as a window of its own.
  func testTheCoverStaysWhenTheFullScreenWindowCloses() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    // Work holds a page of its own.
    let work = try await browser.open(counter("work"))
    defer { work.close() }
    _ = await browser.waitForTabs { $0.contains("Counter work") }
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    browser.ui.typeKey("f", modifierFlags: [.control, .command])
    let screen = NSScreen.main?.frame.size ?? .zero
    let full = await Harness.wait(for: 30) { browser.nativeWindow.frame.size == screen }
    try require(full, "The window didn't go full screen: \(browser.nativeWindow.frame)")
    try await Task.sleep(for: .seconds(1))
    browser.ui.typeKey("2", modifierFlags: .control)
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    try require(onWork, "Ctrl+2 didn't show Work in full screen")
    browser.tabRow("Counter work")?.click()
    _ = await browser.waitForActiveRow("Counter work")
    // Every tab of Home's full-screen window closes from outside Clair, and
    // the window with them.
    let session = try await browser.browserSession()
    for target in try await browser.pageTargets()
    where target.url.hasSuffix("?home") {
      _ = try? await session.send("Target.closeTarget", ["targetId": target.id])
    }
    session.close()
    let gone = await browser.waitForTarget("?home", open: false, seconds: 30)
    try require(gone, "Counter home didn't close")
    let alone = await Harness.wait(for: 15) { browser.visibleNativeWindowCount == 1 }
    XCTAssertTrue(alone, "Work's window didn't stay alone: \(browser.visibleNativeWindowCount)")
    XCTAssertEqual(browser.spaceName, "Work", "The window doesn't show Work")
    let controls = await Harness.wait(for: 10) {
      browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].exists
    }
    XCTAssertTrue(controls, "The window kept the cover's hidden controls")
  }

  /// One launch with the popup-badge extension, loaded into both profiles.
  ///
  /// A window of a profile the group doesn't show hears of its extensions'
  /// changes when it shows again: its pinned action's latest badge.
  ///
  /// Then, what an extension asks of the window of a profile the window
  /// doesn't show leaves it hidden, and leaves the group's full screen as it
  /// is. This comes second: it ends in full screen.
  ///
  /// A runtime test for another process, an extension, and the engine's
  /// windows it acts on.
  func testAnExtensionAndAHiddenProfilesWindow() async throws {
    let extensionPath = Fixture.directory.appending(path: "extensions/popup-badge").path
    let (browser, home) = try await startWithWorkProfile(arguments: ["--load-extension=\(extensionPath)"])
    defer { home.close() }
    // The default profile's worker (the extension is loaded into Work's too),
    // while it still runs from start-up: the session keeps it from going
    // idle.
    let worker = try await extensionWorker(browser, named: "Clair Test Action", pageEndingWith: "counter.html?home")
    defer { worker.close() }

    // The badge Home's action got while Work showed.
    browser.ui.typeKey("1", modifierFlags: .control)
    let homeShown = await browser.waitForSpace("Home")
    try require(homeShown, "Ctrl+1 didn't show Home to pin the action")
    let pinned = try browser.pinExtensionFromSiteControls()
    let badge = await Harness.wait(for: 15) { (pinned.value as? String) == "3" }
    try require(badge, "The pinned action doesn't show its badge")

    browser.ui.typeKey("2", modifierFlags: .control)
    let workShown = await browser.waitForSpace("Work")
    try require(workShown, "Ctrl+2 didn't show Work to hide the action")
    let set = try await worker.evaluate(
      "chrome.action.setBadgeText({text: '7'}).then(() => 'done', error => error.message)") as? String
    try require(set == "done", "chrome.action.setBadgeText failed: \(set ?? "nil")")
    try await Task.sleep(for: .seconds(2))

    browser.ui.typeKey("1", modifierFlags: .control)
    let homeAgain = await browser.waitForSpace("Home")
    try require(homeAgain, "Ctrl+1 didn't show Home again")
    let shown = browser.element("clair.extensionAction")
    let updated = await Harness.wait(for: 5) { (shown.value as? String) == "7" }
    XCTAssertTrue(updated, "Home's pinned action shows \(shown.value ?? "nothing"), not the badge it got while hidden")

    // The default profile's one window is Home's, which the window hides
    // while it shows Work.
    browser.ui.typeKey("2", modifierFlags: .control)
    let hidden = await browser.waitForSpace("Work")
    try require(hidden, "Ctrl+2 didn't show Work to hide Home's window")
    let ids = try await worker.evaluate("chrome.windows.getAll().then(all => all.map(w => w.id))") as? [Int] ?? []
    try require(ids.count == 1, "The default profile has \(ids.count) windows")
    func update(_ info: String) async throws -> String? {
      try await worker.evaluate(
        "chrome.windows.update(\(ids[0]), \(info)).then(() => 'done', error => error.message)") as? String
    }
    let frame = browser.nativeWindow.frame
    // Each call's promise resolves once the engine has handled it, and a
    // hidden window's refusal is immediate (ClairBrowserWindow's
    // IsHiddenMember() returns), so nothing sleeps after a call: what one
    // wrongly started and hadn't finished, as a full screen transition, the
    // later calls' checks and the ones after Ctrl+1 below find.
    for info in [
      "{focused: false}", "{state: 'minimized'}", "{state: 'maximized'}", "{state: 'fullscreen'}",
      "{state: 'normal'}", "{left: 40, top: 60, width: 500, height: 400}",
    ] {
      let result = try await update(info)
      XCTAssertEqual(result, "done", "chrome.windows.update(\(info)) failed")
      XCTAssertEqual(browser.visibleNativeWindowCount, 1, "\(info) showed Home's window")
      XCTAssertEqual(browser.spaceName, "Work", "\(info) took the window away from Work")
      XCTAssertEqual(browser.nativeWindow.frame, frame, "\(info) changed the window's frame")
    }
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Ctrl+1 didn't show Home")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Switching to Home showed a second window")
    XCTAssertEqual(browser.nativeWindow.frame, frame, "Home came back at another frame")

    // Home goes full screen at the extension's request, which it leaves at
    // the extension's request too, and Work covers it.
    let entered = try await update("{state: 'fullscreen'}")
    try require(entered == "done", "Home didn't take the extension's full screen: \(entered ?? "nil")")
    let screen = NSScreen.main?.frame.size ?? .zero
    let full = await Harness.wait(for: 30) { browser.nativeWindow.frame.size == screen }
    try require(full, "The window didn't go full screen: \(browser.nativeWindow.frame)")
    try await Task.sleep(for: .seconds(1))
    browser.ui.typeKey("2", modifierFlags: .control)
    let onWork = await browser.waitForSpace("Work", seconds: 30)
    try require(onWork, "Ctrl+2 didn't show Work in full screen")
    let left = try await update("{state: 'normal'}")
    XCTAssertEqual(left, "done", "chrome.windows.update({state: 'normal'}) failed")
    try await Task.sleep(for: .seconds(3))
    XCTAssertEqual(browser.spaceName, "Work", "The window doesn't show Work")
    // Home's window, under Work's, kept the full screen Work shows.
    browser.ui.typeKey("1", modifierFlags: .control)
    let back = await browser.waitForSpace("Home", seconds: 30)
    try require(back, "Ctrl+1 didn't show Home")
    let stillFull = await Harness.wait(for: 10) { browser.nativeWindow.frame.size == screen }
    XCTAssertTrue(stillFull, "Home's window left full screen under Work's: \(browser.nativeWindow.frame)")
  }
  /// Taking a tab of another profile between windows keeps its page and
  /// leaves a still; closing a window with tabs of two profiles keeps them
  /// all, without a reload or a page asking. Closing the last window keeps
  /// both profiles' Today tabs, which come back when it reopens, and after a
  /// quit with no window open, without their Spaces being shown.
  func testSharedTabsAndClosingWindowsAcrossProfiles() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    _ = try await home.evaluate("window.counter = 9; 1")
    // Window A, on Work, holds Counter w; Counter home, of the default
    // profile, is in its hidden member.
    let w = try await browser.open(counter("w"))
    defer { w.close() }
    _ = await browser.waitForTabs { $0.contains("Counter w") }
    _ = try await w.evaluate("window.counter = 5; 1")
    let b = try await browser.open(counter("b"), newWindow: true)
    defer { b.close() }
    _ = try await browser.waitForNativeWindows(2)
    try await tile([w, b], in: browser)
    try await Task.sleep(for: .seconds(1))
    let windows = try await browser.waitForNativeWindows(2).sorted { $0.frame.minX < $1.frame.minX }
    let windowA = windows[0], windowB = windows[1]

    // B shows Home and takes Counter home, which no window shows.
    windowB.click()
    browser.ui.typeKey("1", modifierFlags: .control)
    let bOnHome = await Harness.wait(for: 15) { windowB.spaceName == "Home" }
    try require(bOnHome, "B didn't switch to Home")
    windowB.tabRow("Counter home")?.click()
    let tookHome = await windowB.waitForActiveRow("Counter home")
    try require(tookHome, "B didn't show Counter home: \(windowB.activeRow ?? "none")")

    // B switches to Work and takes Counter w from A.
    browser.ui.typeKey("2", modifierFlags: .control)
    let bOnWork = await Harness.wait(for: 15) { windowB.spaceName == "Work" }
    try require(bOnWork, "B didn't switch to Work")
    windowB.tabRow("Counter w")?.click()
    let taken = await windowB.waitForActiveRow("Counter w")
    try require(taken, "B didn't show Counter w: \(windowB.activeRow ?? "none")")
    let takenCount = try await w.evaluate("window.counter") as? Double
    XCTAssertEqual(takenCount, 5, "Taking the tab reloaded its page")
    let still = await windowA.waitForStill()
    XCTAssertTrue(still, "A shows no still of the tab B took")

    // B also holds a page that asks before it closes, armed by a click.
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")

    // Closing B keeps its tabs, of two profiles, in A, without asking.
    windowB.click()
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    _ = try await browser.waitForNativeWindows(1)
    XCTAssertFalse(browser.ui.buttons["Leave"].waitForExistence(timeout: 3), "Closing B asked about a page")
    let workKept = await browser.waitForTabs { $0.contains("Counter w") }
    XCTAssertTrue(workKept, "A's Work doesn't list Counter w: \(browser.tabTitles)")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeKept = await browser.waitForTabs { $0.contains("Counter home") }
    XCTAssertTrue(homeKept, "A's Home doesn't list Counter home: \(browser.tabTitles)")
    let wCount = try await w.evaluate("window.counter") as? Double
    let homeCount = try await home.evaluate("window.counter") as? Double
    XCTAssertEqual(wCount, 5, "Counter w reloaded")
    XCTAssertEqual(homeCount, 9, "Counter home reloaded")
    let askingKept = try await browser.target(endingWith: "beforeunload.html")
    XCTAssertNotNil(askingKept, "Closing B closed the page that asks")

    // Closing the last window keeps both profiles' Today tabs: the Dock
    // icon brings back both, though only one Space shows.
    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    try browser.clickDockIcon()
    let reopened = await Harness.wait(for: 60) { browser.visibleNativeWindowCount == 1 }
    try require(reopened, "The Dock icon didn't reopen the window")
    let shownSpace = browser.spaceName
    for suffix in ["?w", "?home"] {
      let back = await browser.waitForTarget(suffix, seconds: 30)
      XCTAssertTrue(back, "Counter \(suffix.dropFirst()) didn't come back with the window")
    }
    XCTAssertEqual(browser.spaceName, shownSpace, "Bringing the other profile's tabs back switched Space")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The reopen showed a second window")

    // And after a quit with no window open.
    try await Task.sleep(for: .seconds(3))
    try await browser.closeLastWindow()
    try await browser.quit()
    try await browser.start()
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    for suffix in ["?w", "?home"] {
      let back = await browser.waitForTarget(suffix, seconds: 60)
      XCTAssertTrue(back, "Counter \(suffix.dropFirst()) didn't come back after the relaunch")
    }
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The relaunch showed more than one window")
  }

  /// A data folder from before profiles, whose Spaces name no profile, loads
  /// with every Space on the default profile.
  func testAnOldDataFolderLoadsOnTheDefaultProfile() async throws {
    let (browser, home) = try await startWithWorkProfile()
    home.close()
    try await browser.quit()
    let localState = browser.dataDirectory.appending(path: "Local State")
    guard var state = try JSONSerialization.jsonObject(with: Data(contentsOf: localState)) as? [String: Any],
      var clair = state["clair"] as? [String: Any],
      var store = clair["spaces"] as? [String: Any],
      var entries = store["spaces"] as? [String: [String: Any]]
    else {
      throw HarnessError("Local State has no clair.spaces")
    }
    for id in entries.keys {
      entries[id]?.removeValue(forKey: "profile")
    }
    store["spaces"] = entries
    clair["spaces"] = store
    state["clair"] = clair
    try JSONSerialization.data(withJSONObject: state).write(to: localState)

    try await browser.start()
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    try browser.openProfilesPage()
    let labels = await Harness.wait(for: 15) {
      browser.profileRows.map(\.label) == ["\(Self.defaultProfile), 2 Spaces", "Work"]
    }
    XCTAssertTrue(labels, "Both Spaces aren't on the default profile: \(browser.profileRows.map(\.label))")
  }

  /// Settings act for a profile, with no window open and with one.
  ///
  /// A Settings link for a profile opens with no window open: a new window,
  /// on a Space of that profile, behind which the Today tabs the last window
  /// kept come back.
  ///
  /// Then, in that window: Work's download location applies to Work only,
  /// Search Engine opens Chromium's page in a Space of Work, and Manage
  /// Extensions… opens in the shown Space's profile.
  ///
  /// A runtime test for the engine: its profiles' preferences and pages, and
  /// the window it opens for a link.
  func testSettingsPagesFollowTheProfileWithNoWindowOpenAndWithOne() async throws {
    let (browser, home) = try await startWithWorkProfile()
    home.close()
    // The window's two members, Home's hidden one first, close with it
    // (#147).
    browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].click()
    let closed = await Harness.wait(for: 30) { try await browser.pageTargets().isEmpty }
    try require(closed, "The window didn't close: \(try await browser.pageTargets().map(\.url))")
    try browser.openProfilesPage()
    browser.profileRow("Work")?.click()
    let linksWithNoWindow = browser.ui.windows["Profiles"].descendants(matching: .any)
      .matching(identifier: "clair.profileLink").allElementsBoundByIndex
    try require(linksWithNoWindow.count == 4, "With no window open, the page doesn't have four link rows")
    linksWithNoWindow[1].click()
    let privacyOpened = await browser.waitForTarget("chrome://settings/privacy", seconds: 30)
    XCTAssertTrue(privacyOpened, "Privacy and Security didn't open chrome://settings/privacy")
    let window = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 1 }
    // The rest needs the window.
    try require(window, "No window opened for the link")
    let onWork = await browser.waitForSpace("Work", seconds: 15)
    XCTAssertTrue(onWork, "The privacy page isn't in a Space of Work: \(browser.spaceName)")
    let kept = await browser.waitForTarget("?home", seconds: 30)
    XCTAssertTrue(kept, "Home's Today tab didn't come back behind the link's window")
    try await Task.sleep(for: .seconds(2))
    let privacy = try await browser.session(endingWith: "settings/privacy")
    let visible = try await browser.visibility(of: privacy)
    privacy.close()
    XCTAssertEqual(visible, "visible", "The kept tabs took the window from the settings page")
    XCTAssertEqual(browser.spaceName, "Work", "The kept tabs switched the window's Space")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The kept tabs opened a second window")

    // With the window open, on Work.
    try browser.openProfilesPage()
    browser.profileRow("Work")?.click()
    let popup = browser.settingsElement("clair.downloadLocation")
    try require(popup.waitForExistence(timeout: 10), "The page has no Download location")
    // Profiles save to their download folder without asking by default: Work
    // asks instead, and the default profile goes on saving without asking.
    try await browser.choose("Ask every time", from: popup)
    try await Task.sleep(for: .seconds(1))

    // Search Engine opens Chromium's page in a Space of Work.
    let links = browser.ui.windows["Profiles"].descendants(matching: .any).matching(identifier: "clair.profileLink")
      .allElementsBoundByIndex
    try require(links.count == 4, "The page doesn't have four link rows")
    links[0].click()
    let opened = await browser.waitForTarget("chrome://settings/search", seconds: 30)
    XCTAssertTrue(opened, "Search Engine didn't open chrome://settings/search")
    let shown = await browser.waitForSpace("Work", seconds: 15)
    XCTAssertTrue(shown, "The settings page isn't in a Space of Work: \(browser.spaceName)")
    XCTAssertFalse(browser.ui.windows["Profiles"].exists, "Settings didn't close")

    // Asking applies to Work only.
    let searchTarget = try await browser.target(endingWith: "/search")
    try require(searchTarget != nil, "The settings tab isn't open")
    let workSettings = try await browser.session(onTarget: searchTarget!.id)
    defer { workSettings.close() }
    let asks = try await workSettings.evaluate(
      "(async () => (await new Promise(r => chrome.settingsPrivate.getPref('download.prompt_for_download', r))).value)()")
    XCTAssertEqual(asks as? Bool, true, "Choosing Ask every time didn't apply to Work")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeSettings = try await browser.open("chrome://settings/downloads")
    defer { homeSettings.close() }
    // Read once the page can answer.
    var homeAsks: Bool?
    _ = await Harness.wait(for: 15) {
      homeAsks = try await homeSettings.evaluate(
        "(async () => (await new Promise(r => chrome.settingsPrivate.getPref('download.prompt_for_download', r))).value)()")
        as? Bool
      return homeAsks != nil
    }
    XCTAssertEqual(homeAsks, false, "Work's Ask every time applied to the default profile")

    // The Extensions menu acts for the shown Space's profile.
    func manageExtensions() {
      browser.ui.menuBars.menuBarItems["Extensions"].click()
      browser.ui.menuItems["Manage Extensions…"].click()
    }
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    manageExtensions()
    let inWork = await browser.waitForTabs(30) { $0.contains("Extensions") }
    XCTAssertTrue(inWork, "Manage Extensions… didn't open in Work: \(browser.tabTitles)")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    manageExtensions()
    let inHome = await browser.waitForTabs(30) { $0.contains("Extensions") }
    XCTAssertTrue(inHome, "Manage Extensions… didn't open in Home: \(browser.tabTitles)")
    // One page per profile: within one profile Chromium would reuse its tab.
    let pages = try await browser.pageTargets().filter { $0.url.hasPrefix("chrome://extensions") }
    XCTAssertEqual(pages.count, 2, "The two Spaces' profiles share an extensions page")
  }
  /// Staying on a page that asks stops the window's close, and every member
  /// stays; closing again, and leaving, closes all of it (#147). The page
  /// asks in its own Space, which staying leaves shown and a new window opens
  /// on; a hidden member's pages stay as they were while the shown one's page
  /// asks; and the window reopens on the Space it was closed on.
  func testStayingOnAPageStopsTheWindowsClose() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    // Home's member, hidden behind Work's, holds a page that asks.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let asking = try await browser.open(url("beforeunload.html"))
    defer { asking.close() }
    // The page asks only after a click.
    _ = try await asking.evaluate("document.body.id = 'body'; 1")
    try await asking.click("body")
    browser.ui.typeKey("2", modifierFlags: .control)
    let work = await browser.waitForSpace("Work")
    try require(work, "The window doesn't show Work: \(browser.spaceName)")

    browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].click()
    let cancel = browser.ui.buttons["Cancel"]
    try require(cancel.waitForExistence(timeout: 15), "Closing the window didn't ask about Home's page")
    XCTAssertEqual(browser.spaceName, "Home", "The page asked without its Space shown")
    cancel.click()
    try await Task.sleep(for: .seconds(2))
    let urls = try await browser.pageTargets().map(\.url)
    XCTAssertTrue(urls.contains { $0.hasSuffix("beforeunload.html") }, "Staying on the page closed it: \(urls)")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "Staying on the page didn't keep one window")
    XCTAssertEqual(browser.spaceName, "Home", "Staying on the page left its Space")

    // The Space the page asked in is the Space last shown: a new window
    // opens on it.
    browser.ui.typeKey("n", modifierFlags: .command)
    let windows = try await browser.waitForNativeWindows(2)
    let onHome = await Harness.wait(for: 15) { windows.allSatisfy { $0.spaceName == "Home" } }
    XCTAssertTrue(onHome, "A new window after staying didn't open on Home: \(windows.map(\.spaceName))")
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    _ = try await browser.waitForNativeWindows(1)

    // Work's member, hidden, holds a counter; the page that asks is the shown
    // member's. Staying keeps the counter's page as it was: no tab closed
    // before the page asked.
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    let workCounter = try await browser.open(counter("w"))
    defer { workCounter.close() }
    _ = try await workCounter.evaluate("window.counter = 7; 1")
    browser.ui.typeKey("1", modifierFlags: .control)
    let backHome = await browser.waitForSpace("Home")
    try require(backHome, "Ctrl+1 didn't show Home: \(browser.spaceName)")
    browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].click()
    try require(cancel.waitForExistence(timeout: 15), "Closing the window didn't ask about Home's page again")
    cancel.click()
    try await Task.sleep(for: .seconds(2))
    let count = try await workCounter.evaluate("window.counter") as? Double
    XCTAssertEqual(count, 7, "Staying on the page reloaded or closed the hidden member's counter")
    let stayed = try await browser.pageTargets().map(\.url)
    XCTAssertTrue(
      stayed.contains { $0.hasSuffix("?w") } && stayed.contains { $0.hasSuffix("beforeunload.html") },
      "Staying didn't keep both profiles' tabs: \(stayed)")

    // Closed showing Work, leaving the page that asks in Home: the window
    // reopens on Work.
    browser.ui.typeKey("2", modifierFlags: .control)
    _ = await browser.waitForSpace("Work")
    browser.nativeWindow.buttons[XCUIIdentifierCloseWindow].click()
    let leave = browser.ui.buttons["Leave"]
    try require(leave.waitForExistence(timeout: 15), "Closing the window again didn't ask about Home's page")
    XCTAssertEqual(browser.spaceName, "Home", "The page asked without its Space shown")
    leave.click()
    let closed = await Harness.wait(for: 30) { try await browser.pageTargets().isEmpty }
    try require(closed, "The window didn't close: \(try await browser.pageTargets().map(\.url))")
    try browser.clickDockIcon()
    let reopened = await browser.waitForSpace("Work", seconds: 60)
    XCTAssertTrue(reopened, "The window reopened on \(browser.spaceName), not on Work, where it was closed")
  }

  /// A hidden profile's page that has unload listeners but doesn't ask leaves
  /// the window on its Space while it closes (spaces spec, "Closing a window
  /// keeps the Space last shown").
  func testClosingTheWindowDoesNotShowAProfileThatDoesNotAsk() async throws {
    let (browser, home) = try await startWithWorkProfile()
    defer { home.close() }
    try await browser.open(url("unload.html?work")).close()
    browser.ui.typeKey("1", modifierFlags: .control)
    let onHome = await browser.waitForSpace("Home")
    try require(onHome, "Ctrl+1 didn't show Home: \(browser.spaceName)")
    try await Task.sleep(for: .seconds(3))

    var shown: Set<String> = ["Home"]
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await Harness.wait(for: 30) {
      let name = browser.spaceName
      if !name.isEmpty {
        shown.insert(name)
      }
      return browser.visibleNativeWindowCount == 0
    }
    try require(closed, "Shift+Cmd+W didn't close the window")
    XCTAssertEqual(shown, ["Home"], "The window showed another profile's Space while it closed")
    // A close faster than a poll samples nothing: the profile last used says
    // whether Work's member was shown.
    try await Task.sleep(for: .seconds(2))
    try await browser.quit()
    let data = try Data(contentsOf: browser.dataDirectory.appending(path: "Local State"))
    let state = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let profile = state?["profile"] as? [String: Any]
    XCTAssertEqual(profile?["last_used"] as? String, "Default", "Closing the window made Work the profile last used")
  }

  /// Cmd+Q and Clair › Quit Clair ask in Dia's dialog; Cancel keeps Clair
  /// running, and "Always quit" quits and turns the warning off, so after a
  /// relaunch Cmd+Q quits at once. The dialog's sentence and buttons are
  /// `ClairDialogTests`' to check.
  ///
  /// A runtime test for the engine's quit and for a preference written to
  /// Local State and read by the next launch.
  func testWarnBeforeQuitting() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, tab) = try await startWithPage("counter.html?a")
    tab.close()
    browser.nativeWindow.click()
    browser.ui.typeKey("q", modifierFlags: .command)
    try require(browser.dialog.waitForExistence(timeout: 10), "Cmd+Q didn't ask before quitting")
    browser.dialogButton("clair.dialogCancel").click()
    try await Task.sleep(for: .seconds(2))
    XCTAssertNotNil(try browser.runningProcessID(), "Cancel quit Clair")
    XCTAssertFalse(browser.dialog.exists, "Cancel left the dialog open")

    let clair = browser.ui.menuBars.menuBarItems["Clair"]
    try require(clair.appears(within: 10), "There's no Clair menu")
    clair.click()
    let quitItem = browser.clairMenuItem(titled: "Quit Clair")
    try require(quitItem.appears(within: 10), "The Clair menu has no Quit Clair item")
    quitItem.click()
    try require(browser.dialog.waitForExistence(timeout: 10), "Quit Clair didn't ask before quitting")
    browser.dialogButton("clair.dialogLeading").click()
    let quit = await Harness.wait(for: 30) { try browser.runningProcessID() == nil }
    try require(quit, "Always quit didn't quit")

    let localState = browser.dataDirectory.appending(path: "Local State")
    let state = try JSONSerialization.jsonObject(with: Data(contentsOf: localState)) as? [String: Any]
    let warns = (state?["browser"] as? [String: Any])?["confirm_to_quit"] as? Bool
    XCTAssertEqual(warns, false, "Always quit didn't turn Warn before quitting off")

    try await browser.start()
    try require(browser.nativeWindow.waitForExistence(timeout: 60), "Clair didn't come back")
    browser.nativeWindow.click()
    browser.ui.typeKey("q", modifierFlags: .command)
    let quitAtOnce = await Harness.wait(for: 15) { try browser.runningProcessID() == nil }
    XCTAssertTrue(quitAtOnce, "Cmd+Q didn't quit at once with the warning off")
  }
}
