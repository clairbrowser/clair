// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Opens Settings on its Links page.
  func openLinksPage() throws {
    ui.typeKey(",", modifierFlags: .command)
    let page = ui.toolbars.buttons["Links"]
    try require(page.appears(within: 15), "Settings has no Links page")
    page.click()
    try require(ui.windows["Links"].appears(within: 10), "The Links page didn't open")
  }

  /// Chooses "Link Rules…" on the Links page, which must be open, and waits
  /// for the dialog.
  func openLinkRules() throws {
    let button = ui.windows["Links"].descendants(matching: .any).matching(identifier: "clair.linkRulesButton")
      .firstMatch
    // The page was waited for when it opened.
    try require(button.appears(within: 10), "The Links page has no Link Rules… button")
    button.click()
    try require(dialog.appears(within: 10), "Link Rules… didn't open the dialog")
  }

  func closeLinksPage() {
    let links = ui.windows["Links"]
    links.typeKey("w", modifierFlags: .command)
    // Gone before the next step, which may be a quit. Looked for at once:
    // XCTest's own wait makes its first check a second in.
    let deadline = Date.now.addingTimeInterval(10)
    while links.exists, Date.now < deadline {
      usleep(100_000)
    }
  }

  /// The dialog's rule rows, in order.
  var linkRuleRows: [XCUIElement] {
    dialog.descendants(matching: .any).matching(identifier: "clair.linkRule").allElementsBoundByIndex
  }

  /// A SwiftUI text's string, which XCUITest reads as its value.
  func text(_ identifier: String) -> String {
    let element = dialogElement(identifier)
    return element.exists ? element.value as? String ?? element.label : ""
  }

  func linkRulePart(_ identifier: String, of row: XCUIElement) -> XCUIElement {
    row.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// Chooses Add Rule and fills in the new row: `match` as the match popup
  /// titles it, the text, and the Space.
  func addLinkRule(_ match: String = "URLs containing", _ text: String, in space: String) async throws {
    let count = linkRuleRows.count
    dialogElement("clair.dialogLeading").click()
    let added = await Harness.wait(for: 10) { self.linkRuleRows.count == count + 1 }
    try require(added, "Add Rule didn't add a row")
    guard let row = linkRuleRows.last else { throw HarnessError("The new row is gone") }
    let field = linkRulePart("clair.linkRuleText", of: row)
    field.click()
    field.paste(text)
    if match != "URLs containing" {
      try await choose(match, from: linkRulePart("clair.linkRuleMatch", of: row))
    }
    let popup = linkRulePart("clair.linkRuleSpace", of: row)
    if popup.value as? String != space {
      try await choose(space, from: popup)
    }
  }

  /// Has a new data folder start with link rules, as the dialog would have
  /// saved them: each a stored match option, a text, and the name of a Space,
  /// which Local State must have by now (`seedSpaces`, `seedWorkProfile`).
  /// Returns the texts, in order.
  @discardableResult
  func seedLinkRules(_ rules: [(match: String, text: String, space: String)]) throws -> [String] {
    let spaces = try spaceRecords()
    let stored = try rules.enumerated().map { index, rule -> [String: Any] in
      guard let space = spaces.first(where: { $0.value["name"] as? String == rule.space })?.key else {
        throw HarnessError("Local State has no Space \(rule.space)")
      }
      let id = String(format: "00000000-0000-4000-a000-%012d", index + 1)
      return ["id": id, "match": rule.match, "text": rule.text, "space": space]
    }
    try editClairState { $0["link_rules"] = ["version": 1, "rules": stored] }
    return rules.map(\.text)
  }

  /// The link rules Local State holds, in order, read while Clair isn't running.
  func savedLinkRules() throws -> [[String: String]] {
    (try clairState()["link_rules"] as? [String: Any])?["rules"] as? [[String: String]] ?? []
  }

  /// Chooses Done and waits for the dialog to close.
  func saveLinkRules() async throws {
    dialogElement("clair.dialogDefault").click()
    let closed = await Harness.wait(for: 10) { !self.dialog.exists }
    let error = text("clair.linkRulesError")
    try require(closed, "Done didn't close the dialog: \(error.isEmpty ? "no error" : error)")
  }

  /// Hands `link` to Clair as another app does, through Launch Services: to
  /// the running Clair, or launching this copy with `arguments` when none
  /// runs.
  func openFromAnotherApp(_ link: String, arguments: [String] = []) async throws {
    guard let url = URL(string: link) else { throw HarnessError("Not a URL: \(link)") }
    // Launch Services can still list a copy whose process has just ended, and
    // opening it then failed with "a miscellaneous error".
    if try runningProcessID() == nil {
      _ = await Harness.wait(for: 10) {
        NSRunningApplication.runningApplications(withBundleIdentifier: Harness.bundleID).isEmpty
      }
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.arguments = arguments
    let failure: String? = await withCheckedContinuation { continuation in
      NSWorkspace.shared.open([url], withApplicationAt: appPath, configuration: configuration) { _, error in
        continuation.resume(returning: error?.localizedDescription)
      }
    }
    try require(failure == nil, "Launch Services didn't open \(link): \(failure ?? "")")
  }
}

/// Link rules: the Link Rules dialog driven through its identifiers, and
/// links sent from the test runner as another app sends them, through Launch
/// Services, checked through the window's Space and tabs and over DevTools.
@MainActor
final class LinkRulesTests: NativeWindowTestCase {
  override func setUp() async throws {
    // Links by the dozen, a relaunch, and a launch through Launch Services can
    // pass run.sh's default allowance.
    executionTimeAllowance = 300
    try await super.setUp()
  }

  func counter(_ name: String) -> String { url("counter.html?\(name)") }
  func cookie(_ name: String) -> String { url("cookie.html?\(name)") }

  /// The pages' host and port without a scheme, such as "localhost:8123".
  var hostAndPort: String {
    let base = URL(string: fixture.baseURL)!
    return "\(base.host() ?? "localhost"):\(base.port ?? 80)"
  }

  var port: Int { URL(string: fixture.baseURL)!.port ?? 80 }

  /// The counter page on another host of the suite's server: Chromium
  /// resolves every `*.localhost` to the loopback address.
  func counter(_ name: String, host: String) -> String { "http://\(host):\(port)/pages/counter.html?\(name)" }

  /// Sends `link` from another app while the window shows Home, and checks
  /// that its tab, titled `title`, opens active in `space`, or in Home when
  /// `space` is nil, as without link rules.
  func expect(
    _ link: String, titled title: String, toOpenIn space: String?, in browser: Browser,
    file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    if browser.spaceName != "Home" {
      browser.nativeWindow.click()
      browser.ui.typeKey("1", modifierFlags: .control)
      _ = await browser.waitForSpace("Home")
    }
    try await browser.openFromAnotherApp(link)
    let opened = await Harness.wait(for: 30) {
      browser.spaceName == (space ?? "Home") && browser.activeRow == title
    }
    XCTAssertTrue(
      opened, "\(link) didn't open in \(space ?? "Home"): \(browser.spaceName), \(browser.activeRow ?? "no row")",
      file: file, line: line)
  }

  /// Links from other apps: matching (link-rules' "Match options", "Texts
  /// without a scheme", "First matching rule wins", "Where a matched link
  /// opens", "Links opened inside Clair are not routed"); an unmatched link
  /// opens as a tab in the window already open; and with no window open, a
  /// matched link opens one. Most rules are in the data folder before the
  /// launch, among them one stored with the removed "this exact URL", which
  /// goes ("A rule stored with a removed option"); two are saved through the
  /// dialog; and all of them are kept across a relaunch ("Rules kept across
  /// launches").
  ///
  /// A runtime test for another process, whose links these are, and for the
  /// engine, which reads, rewrites and matches the rules.
  func testLinksFromOtherApps() async throws {
    try Harness.setRestoreWindows(false)
    var seeded: [String] = []
    let (browser, home) = try await startWithPage("counter.html?home") { browser in
      try browser.seedSpaces(["Work", "Personal"])
      seeded = try browser.seedLinkRules([
        ("exact", "counter.html?exact", "Work"),
        ("contains", "Counter.HTML?Meet", "Work"),
        ("prefix", "\(fixture.baseURL)/pages/counter.html?inbox", "Work"),
        ("prefix", "\(fixture.baseURL)/pages/counter.html?acme", "Personal"),
        ("contains", "counter.html?docs", "Work"),
        // Matches the same links: the first rule wins.
        ("contains", "html?docs", "Personal"),
      ])
    }
    defer { home.close() }
    seeded.removeFirst()
    func texts() -> [String] {
      browser.linkRuleRows.map { browser.linkRulePart("clair.linkRuleText", of: $0).value as? String ?? "" }
    }
    try browser.openLinksPage()
    try browser.openLinkRules()
    XCTAssertEqual(texts(), seeded, "The dialog doesn't list the stored rules in order, without the exact one")
    if let first = browser.linkRuleRows.first {
      XCTAssertEqual(
        browser.linkRulePart("clair.linkRuleSpace", of: first).value as? String, "Work",
        "The first stored rule's Space isn't Work")
    }
    // Typed without a scheme, so it gains https:// and http links don't match.
    try await browser.addLinkRule("URLs starting with", "\(hostAndPort)/pages/counter.html?secure", in: "Work")
    // Typed as a URL, so it keeps only the host. The dialog's other options,
    // placeholders and rewriting are ClairUITests' LinkRulesDialogTests; these
    // two check the engine's rewriting through the dialog.
    try await browser.addLinkRule("domains matching", "https://sub.localhost/inbox?x=1", in: "Personal")
    let rules = seeded + ["https://\(hostAndPort)/pages/counter.html?secure", "sub.localhost"]
    let kept = await Harness.wait(for: 5) { texts() == rules }
    XCTAssertTrue(kept, "The dialog didn't rewrite the texts as their options keep them: \(texts())")
    try await browser.saveLinkRules()
    browser.closeLinksPage()
    browser.nativeWindow.click()

    // Containing, ignoring case, and a text without a scheme matching an
    // http link; a matched link switches the window to the rule's Space, in
    // a new active tab.
    try await expect(counter("meet-abc"), titled: "Counter meet-abc", toOpenIn: "Work", in: browser)
    // Starting with a URL: ignoring the fragment, and the pages below it.
    try await expect(counter("inbox#top"), titled: "Counter inbox", toOpenIn: "Work", in: browser)
    try await expect(counter("inbox/old"), titled: "Counter inbox/old", toOpenIn: "Work", in: browser)
    try await expect(counter("other"), titled: "Counter other", toOpenIn: nil, in: browser)
    let windows = try await browser.windowCount()
    XCTAssertEqual(windows, 1, "An unmatched link opened a window of its own")
    // Starting with, on the same host only.
    try await expect(counter("acme/app"), titled: "Counter acme/app", toOpenIn: "Personal", in: browser)
    try await expect(counter("acme/ip", host: "127.0.0.1"), titled: "Counter acme/ip", toOpenIn: nil, in: browser)
    // Starting with https://, so not an http link.
    try await expect(counter("secure-1"), titled: "Counter secure-1", toOpenIn: nil, in: browser)
    // Domains matching: the domain and its subdomains, not a host that only
    // ends like it, nor the domain in the query.
    try await expect(counter("dom-1", host: "sub.localhost"), titled: "Counter dom-1", toOpenIn: "Personal", in: browser)
    try await expect(counter("dom-2", host: "a.sub.localhost"), titled: "Counter dom-2", toOpenIn: "Personal", in: browser)
    try await expect(counter("dom-3", host: "notsub.localhost"), titled: "Counter dom-3", toOpenIn: nil, in: browser)
    try await expect(counter("u=sub.localhost"), titled: "Counter u=sub.localhost", toOpenIn: nil, in: browser)
    // The first matching rule wins.
    try await expect(counter("docs-1"), titled: "Counter docs-1", toOpenIn: "Work", in: browser)

    // A link clicked inside Clair opens as it would without rules.
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let link = counter("docs-inside")
    _ = try await home.evaluate(
      """
      (() => { const a = document.createElement("a"); a.href = "\(link)"; a.target = "_blank";
               document.body.append(a); a.click(); return true; })()
      """)
    let inHome = await browser.waitForTabs { $0.contains("Counter docs-inside") }
    XCTAssertTrue(inHome, "A link clicked in Home didn't open in Home: \(browser.tabTitles)")
    XCTAssertEqual(browser.spaceName, "Home", "A link clicked inside Clair switched Space")

    // With no window open, a matched link opens a window showing its Space.
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closed = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 0 }
    try require(closed, "Shift+Cmd+W didn't close the window")
    try await browser.openFromAnotherApp(counter("meet-new"))
    let reopened = await Harness.wait(for: 30) {
      browser.visibleNativeWindowCount == 1 && browser.spaceName == "Work" && browser.activeRow == "Counter meet-new"
    }
    XCTAssertTrue(reopened, "The link didn't open a window showing Work: \(browser.spaceName), \(browser.tabTitles)")
    // The Today tabs the last window kept come back in their Spaces behind
    // the link's page.
    let workKept = await browser.waitForTabs(30) { $0.contains("Counter meet-abc") }
    XCTAssertTrue(workKept, "Work's kept tabs didn't come back behind the link: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(2))
    XCTAssertEqual(browser.activeRow, "Counter meet-new", "The kept tabs took the window from the link's page")
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The kept tabs opened a second window")
    browser.ui.typeKey("1", modifierFlags: .control)
    _ = await browser.waitForSpace("Home")
    let homeKept = await browser.waitForTabs(30) { $0.contains("Counter docs-inside") }
    XCTAssertTrue(homeKept, "Home's kept tabs didn't come back: \(browser.tabTitles)")

    // Every rule is saved, the seeded ones as they were. After the relaunch,
    // one from the dialog still routes its links.
    // With restoring windows on, the link opens one window, not two.
    try Harness.setRestoreWindows(true)
    try await browser.quit()
    let saved = try browser.savedLinkRules()
    XCTAssertEqual(saved.map { $0["text"] }, rules, "The quit didn't leave every rule in Local State, in order")
    try await browser.start()
    try require(browser.nativeWindow.appears(within: 60), "Clair didn't come back")
    try await Task.sleep(for: .seconds(3))
    browser.ui.typeKey("w", modifierFlags: [.command, .shift])
    let closedAgain = await Harness.wait(for: 30) { browser.visibleNativeWindowCount == 0 }
    try require(closedAgain, "Shift+Cmd+W didn't close the window with restoring on")
    try await browser.openFromAnotherApp(counter("dom-on", host: "sub.localhost"))
    let opened = await Harness.wait(for: 30) {
      browser.visibleNativeWindowCount == 1 && browser.activeRow == "Counter dom-on"
    }
    XCTAssertTrue(opened, "The link didn't open a window with restoring on: \(browser.tabTitles)")
    XCTAssertEqual(browser.spaceName, "Personal", "The dialog's domain rule didn't last through the relaunch")
    let personalBack = await browser.waitForTabs(30) { $0.contains("Counter dom-1") }
    XCTAssertTrue(personalBack, "Personal's kept tabs didn't come back with restoring on: \(browser.tabTitles)")
    try await Task.sleep(for: .seconds(3))
    XCTAssertEqual(browser.visibleNativeWindowCount, 1, "The link opened two windows with restoring on")
    XCTAssertEqual(browser.activeRow, "Counter dom-on", "The kept tabs took the window from the link's page")
  }

  /// A rule follows its Space through a rename ("Renaming a Space"), and a link
  /// that launches Clair then opens in it, of another profile (link-rules'
  /// "Clair not running" and "Work uses another profile"). XCUITest doesn't
  /// follow a launch it didn't start, so the cookie the Work profile set tells
  /// where that link opened.
  func testALinkThatLaunchesClairOpensInItsProfile() async throws {
    try Harness.setRestoreWindows(false)
    let (browser, home) = try await startWithPage("counter.html?home", workProfile: true) { browser in
      try browser.seedLinkRules([("contains", "cookie.html?cold", "Work")])
    }
    try await browser.showSeededWork()
    let setter = try await browser.open(cookie("set"))
    let set = await Harness.wait(for: 15) { try await browser.hasCookie(setter) }
    try require(set, "The cookie page didn't set its cookie in Work")

    // Renaming the Space keeps its rule.
    browser.element("clair.spaceHeader").rightClick()
    try browser.choose(browser.ui.menuItems["Rename Space…"])
    let name = browser.element("clair.spaceNameField")
    try require(name.takesKeyboard(within: 5), "Rename Space… didn't show a field")
    name.typeKey("a", modifierFlags: .command)
    name.typeText("Office\n")
    let renamed = await browser.waitForSpace("Office")
    try require(renamed, "Work wasn't renamed")
    try await expect(cookie("cold-renamed"), titled: "Cookie cold-renamed", toOpenIn: "Office", in: browser)
    [home, setter].forEach { $0.close() }
    try await browser.quit()

    try? FileManager.default.removeItem(at: browser.dataDirectory.appending(path: "DevToolsActivePort"))
    try await browser.openFromAnotherApp(cookie("cold"), arguments: try browser.launchArguments())
    let opened = await browser.waitForTarget("?cold", seconds: 120)
    try require(opened, "The link that launched Clair didn't open")
    let cold = try await browser.session(endingWith: "?cold")
    defer { cold.close() }
    let inWork = await Harness.wait(for: 15) { try await browser.hasCookie(cold) }
    XCTAssertTrue(inWork, "The link didn't open in Work's profile")
  }
}
