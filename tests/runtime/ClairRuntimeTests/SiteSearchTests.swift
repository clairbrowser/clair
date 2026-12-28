// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import XCTest

/// The site searches Clair adds to each profile's search engines, and the
/// command bar offering them. Nothing here reaches the sites: every HTTPS
/// request goes to run.sh's server, as SearchTests' for Google do.
///
/// Runtime tests for the engine, which adds the sites and matches the text to
/// them, and for what one launch writes and another reads: the profile's
/// search engines and the version of the list it has.
@MainActor
final class SiteSearchTests: NativeWindowTestCase {
  /// The arguments that send every HTTPS request to run.sh's server
  /// (SearchTests, `googleAtTheTestServer`).
  private func sitesAtTheTestServer() throws -> [String] {
    let hash = try String(contentsOf: Fixture.directory.appending(path: "tls/spki.txt"), encoding: .utf8)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    try require(!hash.isEmpty, "run.sh wrote no hash of the test server's key")
    return ["--host-resolver-rules=MAP *:443 127.0.0.1:8124", "--ignore-certificate-errors-spki-list=\(hash)"]
  }

  /// Opens the command bar for a new tab and returns its field.
  private func openCommandBar(_ browser: Browser) throws -> XCUIElement {
    browser.ui.typeKey("t", modifierFlags: .command)
    let field = browser.element("clair.commandBarField")
    try require(field.waitForExistence(timeout: 10), "Cmd+T didn't open the command bar")
    return field
  }

  /// The search the command bar offers with Tab, such as "Search YouTube", or
  /// nil.
  private func offer(_ browser: Browser) -> String? {
    let hint = browser.ui.staticTexts.matching(NSPredicate(format: "value ENDSWITH ', Tab'")).firstMatch
    guard hint.exists, let value = hint.value as? String else { return nil }
    return String(value.dropLast(", Tab".count))
  }

  /// Replaces the field's text with `text` and requires the bar to offer
  /// `expected`, or nothing, once it lists what the text gives.
  private func type(_ text: String, into field: XCUIElement, _ browser: Browser, offers expected: String?) async throws {
    field.typeKey("a", modifierFlags: .command)
    field.typeText(text)
    let row = browser.ui.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == 'clair.suggestion' AND label CONTAINS[c] %@", text)
    ).firstMatch
    try require(row.waitForExistence(timeout: 15), "Typing \(text) lists no row for it")
    let offered = await Harness.wait(for: 10) { self.offer(browser) == expected }
    try require(offered, "Typing \(text) offers \(offer(browser) ?? "nothing"), not \(expected ?? "nothing")")
  }

  /// The paths the test server was asked for that a site would get for its icon
  /// or a search.
  private func siteRequests() async throws -> Int {
    var count = 0
    for text in ["favicon", "wiki", "index.php"] {
      let (data, _) = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(fixture.baseURL)/hits?\(text)")))
      count += try XCTUnwrap(Int(String(decoding: data, as: UTF8.self)))
    }
    return count
  }

  /// On a new profile, the start of a site's keyword offers its search, the
  /// first site added of several; more than a keyword, and a built-in engine's
  /// start, offer none; Delete puts back what was typed; Tab and Return search
  /// the site; and an incognito window offers it too (command-bar spec, "Site
  /// search from the start of a keyword"). No site is contacted before the
  /// search (search-engine spec, "Offering a site never visited").
  func testTheStartOfAKeywordOffersItsSite() async throws {
    let (browser, tab) = try await startWithPage(arguments: try sitesAtTheTestServer())
    defer { tab.close() }
    let field = try openCommandBar(browser)
    try await type("duck", into: field, browser, offers: nil)
    let before = try await siteRequests()
    try await type("d", into: field, browser, offers: "Search Google Drive")
    try await type("do", into: field, browser, offers: "Search Google Docs")
    try await type("dro", into: field, browser, offers: "Search Dropbox")
    try await type("you are here", into: field, browser, offers: nil)

    try await type("you", into: field, browser, offers: "Search YouTube")
    field.typeKey(.tab, modifierFlags: [])
    let chip = browser.element("clair.commandBarKeyword")
    try require(chip.waitForExistence(timeout: 5), "Tab didn't enter YouTube's search")
    XCTAssertEqual(field.value as? String, "", "Tab left text in the field")
    field.typeKey(.delete, modifierFlags: [])
    let left = await Harness.wait(for: 5) { field.value as? String == "you" }
    XCTAssertTrue(left, "Delete put back \(field.value ?? "nothing"), not you")

    try await type("wiki", into: field, browser, offers: "Search Wikipedia")
    let after = try await siteRequests()
    XCTAssertEqual(after, before, "Offering a site sent it a request")
    field.typeKey(.tab, modifierFlags: [])
    try require(chip.waitForExistence(timeout: 5), "Tab didn't enter Wikipedia's search")
    field.typeText("Arc\n")
    let search = "https://en.wikipedia.org/w/index.php?search=Arc"
    let searched = await Harness.wait(for: 30) { try await browser.pageTargets().contains { $0.url == search } }
    let pages = try await browser.pageTargets().map(\.url)
    XCTAssertTrue(searched, "Return didn't search Wikipedia for Arc: \(pages)")

    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let incognito = browser.ui.windows.containing(.staticText, identifier: "Incognito").firstMatch
    try require(incognito.waitForExistence(timeout: 30), "No incognito window opened")
    let incognitoField = browser.element("clair.commandBarField", in: incognito)
    try require(incognitoField.waitForExistence(timeout: 10), "The incognito window didn't open the command bar")
    try await type("you", into: incognitoField, browser, offers: "Search YouTube")
    try await optionReturnSwitchesToAnotherIncognitoWindowsTab(browser)
  }

  /// No tab moves between incognito windows, so Option+Return on one's in
  /// another switches to it, rather than close the bar with nothing done
  /// (command-bar spec, "Opening a row in a split"). Starts in an incognito
  /// window with its command bar open.
  private func optionReturnSwitchesToAnotherIncognitoWindowsTab(_ browser: Browser) async throws {
    func page(_ name: String) -> String { url("index.html?\(name)") }
    func enter(_ name: String) async throws {
      browser.ui.typeKey("a", modifierFlags: .command)
      browser.ui.typeText(page(name) + "\n")
      let opened = await browser.waitForTarget("?\(name)")
      try require(opened, "The incognito window didn't open ?\(name)")
    }
    try await enter("private")
    browser.ui.typeKey("t", modifierFlags: .command)
    try await enter("cover")
    let tab = try await browser.session(endingWith: "?private")
    defer { tab.close() }
    let covered = await Harness.wait(for: 10) { try await browser.visibility(of: tab) == "hidden" }
    try require(covered, "The first incognito tab still shows")
    browser.ui.typeKey("n", modifierFlags: [.command, .shift])
    let windows = browser.ui.windows.containing(.staticText, identifier: "Incognito")
    let second = await Harness.wait(for: 30) { windows.count == 2 }
    try require(second, "No second incognito window opened")
    try await enter("own")
    browser.ui.typeKey("t", modifierFlags: .command)
    browser.ui.typeText(page("private"))
    let row = browser.ui.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == 'clair.suggestion' AND label CONTAINS 'Switch to Tab'")
    ).firstMatch
    try require(row.waitForExistence(timeout: 15), "The other incognito window's tab isn't offered")
    for _ in 0..<5 where !row.isSelected { browser.ui.typeKey(.downArrow, modifierFlags: []) }
    browser.ui.typeKey(.return, modifierFlags: .option)
    let switched = await Harness.wait(for: 10) { try await browser.visibility(of: tab) == "visible" }
    XCTAssertTrue(switched, "Option+Return didn't switch to the other incognito window's tab")
    let copies = try await browser.pageTargets().filter { $0.url.hasSuffix("?private") }.count
    XCTAssertEqual(copies, 1, "Option+Return opened the page again")
  }

  /// One of the default profile's search engines, as its database has it.
  private struct Engine: Equatable {
    var keyword: String
    var url: String
    /// 1 active, 2 deactivated by the user, 0 collected and never activated.
    var active: Int
  }

  /// Runs `sql` on the default profile's search engines, while Clair is quit,
  /// and returns what it prints.
  @discardableResult
  private func searchEngines(_ browser: Browser, _ sql: String) throws -> String {
    let file = browser.dataDirectory.appending(path: "Default/Web Data")
    let result = try Harness.run("/usr/bin/sqlite3", [file.path, sql], mergingErrors: false)
    try require(result.status == 0, "sqlite3 failed with status \(result.status); the log has its message")
    return result.output
  }

  /// The profile's site searches, by keyword: its search engines but
  /// Chromium's built-in ones.
  private func siteSearches(_ browser: Browser) throws -> [Engine] {
    try searchEngines(
      browser,
      "SELECT keyword, url, is_active FROM keywords WHERE prepopulate_id = 0 AND starter_pack_id = 0 ORDER BY keyword"
    ).split(separator: "\n").map { line in
      let columns = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
      try require(columns.count == 3, "Unexpected row: \(line)")
      return Engine(keyword: columns[0], url: columns[1], active: Int(columns[2]) ?? -1)
    }
  }

  /// The default profile's preferences, and Clair's among them, while Clair is
  /// quit.
  private func clairPreferences(_ browser: Browser) throws -> (all: [String: Any], clair: [String: Any]) {
    let all = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: browser.preferencesFile)) as? [String: Any])
    return (all, all["clair"] as? [String: Any] ?? [:])
  }

  /// Starts Clair on the test's profile again, has the command bar load its
  /// search engines, and quits.
  private func relaunch(
    _ browser: Browser, arguments: [String] = [], offering offered: [String: String?]
  ) async throws {
    // English first: the tests read the offers. German is in the region.
    try await browser.start(arguments: try sitesAtTheTestServer() + arguments, locale: "en_DE")
    browser.ui.activate()
    try require(browser.nativeWindow.waitForExistence(timeout: 30), "Clair shows no native window")
    let field = try openCommandBar(browser)
    for (text, expected) in offered.sorted(by: { $0.key < $1.key }) {
      try await type(text, into: field, browser, offers: expected)
    }
    try await browser.quit()
  }

  /// A new profile gets the 17 sites, active, for the Mac's region and
  /// language. What the user then removes, deactivates or changes stays so
  /// after a relaunch, and so does the store when the region changes. A profile
  /// from before Clair had the list gets the sites it lacks, active, in place
  /// of the ones Chromium collected, and keeps the user's own (search-engine
  /// spec, "Site searches are the user's to change" and "The profile's own
  /// entries win"), even when its database couldn't be opened the first time.
  func testSitesAreAddedOnceAndTheUsersOwnAreKept() async throws {
    let (browser, tab) = try await startWithPage(arguments: try sitesAtTheTestServer())
    tab.close()
    try await type("youtube.com", into: try openCommandBar(browser), browser, offers: "Search YouTube")
    try await browser.quit()
    let added = try siteSearches(browser)
    XCTAssertEqual(
      added.map(\.keyword),
      [
        "amazon.com", "calendar.google.com", "docs.google.com", "drive.google.com", "dropbox.com", "figma.com",
        "github.com", "linkedin.com", "mail.google.com", "maps.google.com", "music.apple.com", "reddit.com",
        "soundcloud.com", "spotify.com", "wikipedia.org", "x.com", "youtube.com",
      ], "A new profile's site searches")
    XCTAssertTrue(added.allSatisfy { $0.active == 1 }, "A new profile has an inactive site search: \(added)")

    // As the settings page's Delete, Deactivate and Edit leave them.
    let own = "https://github.com/search?type=code&q={searchTerms}"
    try searchEngines(
      browser,
      """
      DELETE FROM keywords WHERE keyword = 'youtube.com';
      UPDATE keywords SET is_active = 2 WHERE keyword = 'reddit.com';
      UPDATE keywords SET url = '\(own)' WHERE keyword = 'github.com';
      """)
    let changed = try siteSearches(browser)
    try await relaunch(browser, offering: ["youtube.com": nil, "reddit.com": nil, "github.com": "Search GitHub"])
    XCTAssertEqual(try siteSearches(browser), changed, "A relaunch, in Germany, changed the profile's site searches")

    // The profile as an earlier Clair left it: no version of the list, and
    // figma.com as Chromium collects a site.
    try searchEngines(
      browser,
      """
      DELETE FROM keywords WHERE keyword IN ('amazon.com', 'wikipedia.org');
      UPDATE keywords SET is_active = 0, safe_for_autoreplace = 1 WHERE keyword = 'figma.com';
      """)
    var preferences = try clairPreferences(browser)
    XCTAssertEqual(preferences.clair.removeValue(forKey: "site_searches_version") as? Int, 1, "The version of the list")
    preferences.all["clair"] = preferences.clair
    try JSONSerialization.data(withJSONObject: preferences.all).write(to: browser.preferencesFile)

    // A launch that can't open the database, with a folder in its place, has
    // the sites only in memory, so it mustn't count them as given.
    let database = browser.dataDirectory.appending(path: "Default/Web Data")
    let aside = browser.workDirectory.appending(path: "Web Data")
    try FileManager.default.moveItem(at: database, to: aside)
    try FileManager.default.createDirectory(at: database, withIntermediateDirectories: false)
    try await relaunch(browser, arguments: ["--noerrdialogs"], offering: ["ama": "Search Amazon"])
    XCTAssertNil(
      try clairPreferences(browser).clair["site_searches_version"], "Sites that weren't stored count as given")
    try FileManager.default.removeItem(at: database)
    try FileManager.default.moveItem(at: aside, to: database)
    try await relaunch(browser, offering: ["ama": "Search Amazon", "fig": "Search Figma", "reddit.com": nil])

    let upgraded = try siteSearches(browser)
    XCTAssertEqual(upgraded.count, 17, "The earlier profile's site searches: \(upgraded.map(\.keyword))")
    func engine(_ keyword: String) -> Engine? { upgraded.first { $0.keyword == keyword } }
    XCTAssertEqual(engine("youtube.com")?.active, 1, "YouTube wasn't added to the earlier profile")
    XCTAssertEqual(engine("figma.com")?.active, 1, "Figma didn't take the place of the one Chromium collected")
    XCTAssertEqual(engine("reddit.com")?.active, 2, "Reddit, which the user deactivated, was changed")
    XCTAssertEqual(engine("github.com")?.url, own, "GitHub, which the user changed, was changed back")
    XCTAssertEqual(engine("amazon.de")?.url, "https://www.amazon.de/s?k={searchTerms}", "Amazon isn't Germany's")
    XCTAssertEqual(
      engine("wikipedia.org")?.url, "https://en.wikipedia.org/w/index.php?search={searchTerms}",
      "Wikipedia isn't in the first language")
  }
}
