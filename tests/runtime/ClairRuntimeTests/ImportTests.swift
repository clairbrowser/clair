// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Clair › Import from Another Browser…, then waits for the dialog.
  func openImportDialog() throws {
    ui.activate()
    let clair = ui.menuBars.menuBarItems["Clair"]
    try require(clair.appears(within: 30), "There's no Clair menu")
    clair.click()
    let item = clairMenuItem(titled: "Import from Another Browser…")
    try require(item.appears(within: 10), "The Clair menu has no Import from Another Browser…")
    try choose(item)
    try require(dialog.appears(within: 15), "Import from Another Browser… opened no dialog")
  }

  func importElement(_ identifier: String) -> XCUIElement {
    dialog.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  func waitForDialogTitle(_ title: String, seconds: TimeInterval = 15) async -> Bool {
    await Harness.wait(for: seconds) { self.dialogTitle == title }
  }

  /// Selects a browser's card on the first step and continues.
  func chooseImportSource(_ id: String, named name: String) async throws {
    let card = importElement("clair.importSource.\(id)")
    try require(card.appears(within: 10), "The first step has no \(name) card")
    card.click()
    dialogButton("clair.dialogDefault").click()
    let shown = await waitForDialogTitle("Import from \(name)")
    try require(shown, "Continue didn't show \(name)'s step: \(dialogTitle ?? "no title")")
  }

  /// Continue on the profiles step, to the extensions step, when the ticked
  /// profiles have store extensions.
  func continueToExtensions() async throws {
    let button = dialogButton("clair.dialogDefault")
    try require(button.label == "Continue", "The default button reads \(button.label), not Continue")
    button.click()
    let shown = await waitForDialogTitle("Import your extensions")
    try require(shown, "Continue didn't show the extensions step: \(dialogTitle ?? "no title")")
  }

  /// Clicks Import, after Continue when the ticked profiles have extensions,
  /// leaving them as they're ticked, and waits for the summary; returns its
  /// counts.
  func runImport(seconds: TimeInterval = 240) async throws -> String {
    if dialogButton("clair.dialogDefault").label == "Continue" {
      try await continueToExtensions()
    }
    let button = dialogButton("clair.dialogDefault")
    try require(button.label == "Import", "The default button reads \(button.label), not Import")
    button.click()
    let done = await waitForDialogTitle("Import Complete", seconds: seconds)
    try require(done, "The import didn't finish: \(dialogTitle ?? "no title")")
    return lines("clair.importCount")
  }

  /// The texts with `identifier` on the dialog, one per line.
  func lines(_ identifier: String) -> String {
    dialog.descendants(matching: .any).matching(identifier: identifier).allElementsBoundByIndex
      .map { ($0.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? $0.label }.joined(separator: "\n")
  }

  /// Done on the summary.
  func finishImport() async throws {
    dialogButton("clair.dialogDefault").click()
    let closed = await waitForDialog(false)
    try require(closed, "Done didn't close the dialog")
  }

  /// Local State's profiles, by directory.
  func profileNames() throws -> [String: String] {
    let localState = dataDirectory.appending(path: "Local State")
    let state = try JSONSerialization.jsonObject(with: Data(contentsOf: localState)) as? [String: Any]
    let cache = (state?["profile"] as? [String: Any])?["info_cache"] as? [String: [String: Any]] ?? [:]
    return cache.compactMapValues { $0["name"] as? String }
  }

  /// A profile's Other Bookmarks and Bookmarks Bar, from its file.
  func bookmarks(ofProfile directory: String) throws -> (bar: [String], other: [String]) {
    let file = dataDirectory.appending(path: "\(directory)/Bookmarks")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
    let roots = json?["roots"] as? [String: Any] ?? [:]
    func titles(_ root: String) -> [String] {
      ((roots[root] as? [String: Any])?["children"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "" }
    }
    return (titles("bookmark_bar"), titles("other"))
  }

  /// `savedLinkRules()`, each as "<match> <text> in <Space>".
  func savedLinkRulesInWords() throws -> [String] {
    let spaces = try spaceRecords()
    return try savedLinkRules().map { rule in
      let space = rule["space"].flatMap { spaces[$0]?["name"] as? String } ?? "no Space"
      return "\(rule["match"] ?? "no match") \(rule["text"] ?? "no text") in \(space)"
    }
  }

  /// Sends `link` from another app and waits for the window to show
  /// `space`.
  func expectRouted(_ link: String, to space: String) async throws -> Bool {
    nativeWindow.click()
    try await openFromAnotherApp(link)
    return await Harness.wait(for: 30) { self.spaceName == space }
  }

  /// How many times the suite's server has served a path containing `text`.
  func hits(_ text: String, baseURL: String) async throws -> Int {
    let query = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
    let (data, _) = try await URLSession.shared.data(from: URL(string: "\(baseURL)/hits?\(query)")!)
    return Int(String(decoding: data, as: UTF8.self)) ?? -1
  }
}

/// The per-user temporary directory, where Clair keeps an import's private
/// folder.
private var userTemporaryDirectory: URL {
  var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
  let length = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
  guard length > 0 else { return FileManager.default.temporaryDirectory }
  let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
  return URL(fileURLWithPath: path, isDirectory: true)
}

/// Importing from another browser: fixtures of Arc, Dia, Chrome and Safari
/// data in a fake home that `CLAIR_TEST_IMPORT_ROOT` points Clair at,
/// imported through the dialog, then checked in Local State, the Bookmarks
/// files and menu, the command bar's suggestions, the open tabs and the
/// suite's server log.
@MainActor
final class ImportTests: NativeWindowTestCase {
  var home: ImportHome!

  override func setUp() async throws {
    // Each import reads, writes and installs, some twice.
    executionTimeAllowance = 600
    try await super.setUp()
    home = try ImportHome(baseURL: fixture.baseURL)
  }

  override func tearDown() async throws {
    home?.remove()
    try await super.tearDown()
  }

  private func start() async throws -> Browser {
    let browser = try await startBrowser(environment: home.environment)
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")
    return browser
  }

  /// Each folder's path from its Space's top level, by its ID, read while
  /// Clair isn't running.
  private func folderPaths(in browser: Browser) throws -> [String: String] {
    let folders = try browser.pinRecords().filter { $0.value["kind"] as? String == "group" }
    func path(_ id: String) -> String {
      let name = folders[id]?["name"] as? String ?? "?"
      return (folders[id]?["group"] as? String).map { "\(path($0)) > \(name)" } ?? name
    }
    return Dictionary(uniqueKeysWithValues: folders.keys.map { ($0, path($0)) })
  }

  private func leftoverFolders() -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: userTemporaryDirectory.path)) ?? [])
      .filter { $0.hasPrefix("clair-import-") }
  }

  /// The Clair menu's items and the first step's cards, then Arc's profiles
  /// into new profiles of their names, and again into the same ones. An
  /// unticked profile's routes, and Dia's rules without its key, are
  /// ClairUITests' ImportSourceTests.
  func testArcImportAndImportingAgain() async throws {
    try home.addArc()
    let browser = try await start()
    browser.ui.menuBars.menuBarItems["Clair"].click()
    let item = browser.clairMenuItem(titled: "Import from Another Browser…")
    try require(item.appears(within: 10), "The Clair menu has no Import from Another Browser…")
    XCTAssertFalse(
      browser.ui.menuBars.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", "Import Bookmarks")).firstMatch
        .exists, "Chromium's Import Bookmarks and Settings… is still in the Clair menu")
    try browser.choose(item)
    try require(browser.dialog.appears(within: 15), "Import from Another Browser… opened no dialog")
    XCTAssertEqual(browser.dialogTitle, "Import from your old browser", "The first step's title")
    XCTAssertTrue(browser.importElement("clair.importSource.safari").exists, "The first step has no Safari card")
    XCTAssertFalse(browser.importElement("clair.importSource.dia").exists, "Dia shows without its data")
    try await browser.chooseImportSource("arc", named: "Arc")
    XCTAssertTrue(browser.importElement("clair.importItem.spaces").exists)
    XCTAssertTrue(browser.importElement("clair.importProfile.0").exists)
    XCTAssertTrue(browser.importElement("clair.importProfile.1").exists)
    let counts = try await browser.runImport()
    for count in [
      "3 Spaces", "3 favorites", "4 pinned tabs", "8 Today tabs", "2 bookmarks", "1 history entry", "2 link rules",
    ] {
      XCTAssertTrue(counts.contains(count), "The summary doesn't say \(count): \(counts)")
    }
    // The fixture's Dark Reader has too little of a manifest to install with.
    XCTAssertTrue(counts.contains("– Extensions"), "The extensions, which failed, have no dash: \(counts)")
    XCTAssertEqual(browser.lines("clair.importFailure"), "Dark Reader", "The summary's failures")
    try await browser.finishImport()
    XCTAssertEqual(leftoverFolders(), [], "The import left its private folder")

    // The Today tabs exist, and none loaded its page.
    let targets = try await browser.pageTargets().map(\.url)
    for page in ["wiki/Africa", "wiki/Asia", "wiki/Dog", "news.ycombinator.com", "weather.com"] {
      XCTAssertTrue(targets.contains { $0.contains(page) }, "There's no Today tab of \(page): \(targets)")
    }

    // A route opens in the Space it came over to.
    let routed = try await browser.expectRouted(home.page("arc-routed"), to: "Space 2")
    XCTAssertTrue(routed, "A link containing arc-routed didn't open in Space 2: \(browser.spaceName)")

    // Again: into the profiles the first import created, with nothing new.
    try browser.openImportDialog()
    try await browser.chooseImportSource("arc", named: "Arc")
    let again = try await browser.runImport()
    for count in [
      "0 Spaces", "0 favorites", "0 pinned tabs", "0 Today tabs", "0 bookmarks", "0 history entries", "0 link rules",
    ] {
      XCTAssertTrue(again.contains(count), "The second import says \(again), not \(count)")
    }
    XCTAssertTrue(again.contains("Already in Clair"), "The second import doesn't say what was already in Clair: \(again)")
    XCTAssertTrue(again.contains("2 link rules"), "The second import doesn't count the rules as in Clair: \(again)")
    try await browser.finishImport()

    // Once more beside a folder an earlier version named with its path, which
    // stays as it is (browser-import spec, "Folders from an import before
    // nesting").
    let flatName = "Parent Folder / Child Folder"
    var rulesAfterTwo: [String] = []
    try await browser.relaunch {
      rulesAfterTwo = try browser.savedLinkRulesInWords()
      let space1 = try XCTUnwrap(try browser.spaceRecords().first { $0.value["name"] as? String == "Space 1" }?.key)
      try browser.editClairState { clair in
        var pins = clair["pins"] as? [String: Any] ?? [:]
        var items = pins["items"] as? [String: Any] ?? [:]
        items["00000000-0000-4000-8000-000000000001"] = [
          "kind": "group", "space": space1, "order": "a9", "name": flatName,
        ]
        pins["items"] = items
        clair["pins"] = pins
      }
    }
    try browser.openImportDialog()
    try await browser.chooseImportSource("arc", named: "Arc")
    let third = try await browser.runImport()
    XCTAssertTrue(third.contains("0 pinned tabs"), "The third import says \(third)")
    try await browser.finishImport()

    try await browser.quit()
    // Arc's routes to a Space, once each: not the text Clair doesn't accept,
    // nor the route to the most recent Space.
    let rules = ["contains arc-routed in Space 2", "contains arc-work in Space 3"]
    XCTAssertEqual(rulesAfterTwo, rules, "The link rules after two imports")
    let rulesAfterThree = try browser.savedLinkRulesInWords()
    XCTAssertEqual(rulesAfterThree, rules, "The link rules after the third import")
    let profiles = try browser.profileNames()
    XCTAssertEqual(profiles.values.filter { $0.hasPrefix("Work") }, ["Work"], "Profiles: \(profiles)")
    XCTAssertEqual(profiles.values.filter { $0.hasPrefix("Your Arc") }, ["Your Arc"], "Profiles: \(profiles)")
    let work = try XCTUnwrap(profiles.first { $0.value == "Work" }?.key)
    let spaces = try browser.spaceRecords().values
    XCTAssertEqual(spaces.filter { $0["name"] as? String == "Space 1" }.count, 1)
    XCTAssertEqual(spaces.first { $0["name"] as? String == "Space 2" }?["icon"] as? String, "😀")
    XCTAssertEqual(spaces.filter { $0["name"] as? String == "Space 3" }.count, 1)

    let pins = try browser.pinRecords().values
    // Nested as Arc has them, once each, and the folder named with a path
    // still empty beside them.
    let paths = try folderPaths(in: browser)
    let nested = ["Parent Folder", "Child Folder", "Level 3", "Level 4", "Level 5", "Level 6", "Level 7"]
    XCTAssertEqual(
      Set(paths.values), Set((1...7).map { nested.prefix($0).joined(separator: " > ") } + [flatName]),
      "The folders aren't nested as Arc's")
    XCTAssertEqual(paths.count, 8, "An import added a folder again: \(paths.values.sorted())")
    let records = try browser.pinRecords()
    let place = { (url: String) in
      (records.values.first { $0["url"] as? String == url }?["group"] as? String).flatMap { paths[$0] }
    }
    XCTAssertEqual(place("https://example.org/deep"), nested.joined(separator: " > "))
    XCTAssertEqual(place("https://www.bbc.com/news"), "Parent Folder > Child Folder")
    XCTAssertTrue(pins.contains { $0["name"] as? String == "RENAMED TAB" }, "The renamed pin lost its name")
    XCTAssertEqual(pins.filter { $0["kind"] as? String == "split" }.count, 1, "The pinned split isn't one split")
    let favorites = pins.filter { $0["profile"] != nil }.compactMap { $0["url"] as? String }.sorted()
    XCTAssertEqual(favorites, ["https://example.com/", "https://www.wikipedia.org/", "https://www.wiktionary.org/"])
    let closed = (try browser.clairState()["closed_groups"] as? [String]) ?? []
    XCTAssertEqual(
      Set(closed.compactMap { paths[$0] }), Set(paths.values).subtracting([flatName]), "The imported folders aren't closed")

    let bookmarks = try browser.bookmarks(ofProfile: work)
    XCTAssertEqual(bookmarks.other, ["Google", "Docs"], "Work's bookmarks aren't as Arc had them")
    XCTAssertEqual(bookmarks.bar, [])
  }

  /// Dia, read with the test secret in place of the keychain.
  func testDiaImport() async throws {
    try home.addDia()
    let browser = try await start()
    try browser.openImportDialog()
    try await browser.chooseImportSource("dia", named: "Dia")
    XCTAssertTrue(browser.importElement("clair.importPrivacyNote").exists, "Dia's step has no privacy note")
    let row = browser.importElement("clair.importProfile.0")
    XCTAssertTrue(row.label.contains("Profile 2, Profile 3") || row.staticTexts["Profile 2, Profile 3"].exists)
    let counts = try await browser.runImport()
    for count in ["2 Spaces", "1 favorite", "2 pinned tabs", "4 Today tabs", "3 link rules"] {
      XCTAssertTrue(counts.contains(count), "The summary doesn't say \(count): \(counts)")
    }
    try await browser.finishImport()
    // The new profile's window had no tab: the first Today tab, a split,
    // became its selected tab and loads, as session restore loads each
    // window's selected tab. Nothing else does.
    for page in ["dia-today", "dia-second", "dia-pinned", "dia-favorite"] {
      let loaded = try await browser.hits(page, baseURL: fixture.baseURL)
      XCTAssertEqual(loaded, 0, "\(page) loaded its page")
    }

    // A rule opens in the Space its Dia "profile" became.
    let routed = try await browser.expectRouted(home.page("dia-routed"), to: "Profile 3")
    XCTAssertTrue(routed, "A link containing dia-routed didn't open in Profile 3: \(browser.spaceName)")

    try await browser.quit()
    // Dia's rules with their own options.
    let rules = try browser.savedLinkRulesInWords()
    XCTAssertEqual(
      rules,
      [
        "contains dia-routed in Profile 3", "prefix https://d2.example/start in Profile 3",
        "domain d3.example in Profile 2",
      ], "The link rules Dia's became")
    let profiles = try browser.profileNames()
    XCTAssertTrue(profiles.values.contains("Profile 2"), "No profile named after Dia's first: \(profiles)")
    let spaces = try browser.spaceRecords().values.compactMap { $0["name"] as? String }
    XCTAssertTrue(spaces.contains("Profile 2") && spaces.contains("Profile 3"), "Spaces: \(spaces)")
    let pins = try browser.pinRecords().values
    let nested = ["Outer", "Inner", "Deep 3", "Deep 4", "Deep 5", "Deep 6", "Deep 7"]
    XCTAssertEqual(
      Set(try folderPaths(in: browser).values), Set((1...7).map { nested.prefix($0).joined(separator: " > ") }),
      "The folders aren't nested as Dia's groups")
    XCTAssertTrue(pins.contains { $0["name"] as? String == "Dia Renamed" })
    XCTAssertEqual(leftoverFolders(), [])
  }

  /// Safari's export, chosen through the file panel, into Clair's only
  /// profile.
  func testSafariImport() async throws {
    let zip = try home.safariExport()
    let browser = try await start()
    try browser.openImportDialog()
    try await browser.chooseImportSource("safari", named: "Safari")
    let choose = browser.dialogButton("clair.dialogDefault")
    XCTAssertEqual(choose.label, "Choose File…")
    choose.click()
    let panel = browser.ui.sheets.firstMatch
    try require(panel.appears(within: 10), "Choose File… opened no panel")
    browser.ui.typeKey("g", modifierFlags: [.command, .shift])
    browser.ui.paste(zip.path)
    browser.ui.typeText("\n")
    try await Task.sleep(for: .seconds(1))
    browser.ui.typeKey(.return, modifierFlags: [])
    let accepted = await Harness.wait(for: 10) { browser.dialogButton("clair.dialogDefault").label == "Import" }
    try require(accepted, "The export wasn't accepted")
    XCTAssertTrue(browser.importElement("clair.importItem.bookmarks").exists)
    XCTAssertFalse(browser.importElement("clair.importItem.spaces").exists)
    let counts = try await browser.runImport()
    XCTAssertTrue(counts.contains("3 bookmarks"), "Summary: \(counts)")
    XCTAssertTrue(counts.contains("1 history entry"), "Summary: \(counts)")
    try await browser.finishImport()

    let menu = try browser.openBookmarksMenu()
    browser.ui.typeKey(.escape, modifierFlags: [])
    // No Bookmarks Bar notice: nothing landed in the Bookmarks Bar. Looked for
    // again at the end, for one that takes a moment.
    XCTAssertFalse(browser.dialog.exists, "A dialog showed after the import: \(browser.dialogTitle ?? "")")
    for title in ["Safari Favorite Page", "Safari News", "Safari Loose Page"] {
      XCTAssertTrue(menu.contains(title), "The Bookmarks menu has no \(title): \(menu)")
    }
    XCTAssertFalse(menu.contains("Safari Read Later"), "The Reading List came over")
    let favoriteIndex = menu.firstIndex(of: "Safari Favorite Page") ?? 0
    let looseIndex = menu.firstIndex(of: "Safari Loose Page") ?? 0
    XCTAssertLessThan(favoriteIndex, looseIndex, "The Favorites bar's contents don't come first")

    // The history page is suggested by its title. The launch, with no tab to
    // show, opened the command bar, which Cmd+T would close.
    let field = browser.element("clair.commandBarField")
    if field.exists {
      browser.ui.typeKey(.escape, modifierFlags: [])
      _ = field.disappears(within: 5)
    }
    browser.ui.typeKey("t", modifierFlags: .command)
    try require(field.takesKeyboard(within: 10), "Cmd+T didn't open the command bar")
    field.typeText("Clair Safari History")
    let suggested = await Harness.wait(for: 15) {
      !browser.ui.descendants(matching: .any).matching(
        NSPredicate(format: "identifier == 'clair.suggestion' AND label BEGINSWITH 'Clair Safari History Page'")
      ).allElementsBoundByIndex.isEmpty
    }
    XCTAssertTrue(suggested, "The imported history page isn't suggested")
    browser.ui.typeKey(.escape, modifierFlags: [])
    XCTAssertFalse(browser.dialog.exists, "A dialog showed later on: \(browser.dialogTitle ?? "")")

    try await browser.quit()
    let pins = try browser.pinRecords().values
    XCTAssertFalse(pins.contains { $0["profile"] != nil }, "Safari's Favorites became Clair favorites")
    let profiles = try browser.profileNames()
    XCTAssertEqual(profiles.count, 1, "Safari's import made a profile: \(profiles)")
  }

  /// Chrome's last session.
  func testChromeImport() async throws {
    try home.addChrome()
    let browser = try await start()
    try browser.openImportDialog()
    try await browser.chooseImportSource("chrome", named: "Chrome")
    XCTAssertFalse(browser.importElement("clair.importItem.favorites").exists)
    let counts = try await browser.runImport()
    for count in ["1 pinned tab", "7 Today tabs", "3 bookmarks", "1 history entry"] {
      XCTAssertTrue(counts.contains(count), "The summary doesn't say \(count): \(counts)")
    }
    try await browser.finishImport()
    // Only the new profile's window's selected tab, the first, loads.
    for page in ["chrome-pinned", "chrome-b", "chrome-docs", "chrome-mail", "chrome-d", "chrome-e", "chrome-c"] {
      let loaded = try await browser.hits(page, baseURL: fixture.baseURL)
      XCTAssertEqual(loaded, 0, "\(page) loaded its page")
    }
    let targets = try await browser.pageTargets().map(\.url)
    for page in ["chrome-a", "chrome-b", "chrome-docs", "chrome-mail", "chrome-d", "chrome-e", "chrome-c"] {
      XCTAssertTrue(targets.contains { $0.contains(page) }, "There's no Today tab of \(page)")
    }

    try await browser.quit()
    let profiles = try browser.profileNames()
    let person = try XCTUnwrap(profiles.first { $0.value == "Person 1" }?.key, "Profiles: \(profiles)")
    let spaces = try browser.spaceRecords().values.compactMap { $0["name"] as? String }
    XCTAssertTrue(spaces.contains("Person 1"), "Spaces: \(spaces)")
    let pins = try browser.pinRecords().values
    XCTAssertTrue(pins.contains { ($0["url"] as? String)?.contains("chrome-pinned") == true && $0["space"] != nil })
    XCTAssertFalse(pins.contains { $0["profile"] != nil }, "Chrome's bookmarks bar became favorites")
    let bookmarks = try browser.bookmarks(ofProfile: person)
    XCTAssertEqual(bookmarks.other, ["Chrome Bar Page", "Chrome News", "Chrome Other Page"])
  }

  /// A Web Store extension, turned on and pinned in the source, starts ticked
  /// on the extensions step and installs without a prompt, turned on and
  /// pinned. It's in both of Chrome's profiles, so it installs in both, and
  /// the summary counts it once (browser-import "Counting extensions").
  func testAStoreExtensionInstallsWithoutAPrompt() async throws {
    // Dark Reader, with the manifest an installed copy keeps: its store
    // public key, and the permissions of its 4.9 releases, with a few more so
    // the store's version asks for no more and the approval holds.
    let darkReader = "eimadpbcbfnmbkopoojfekhnkhdbieeh"
    let key =
      "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAqBY2tfTtJYiVMirbII2r3WofqCDaxS2zwPddSsgxUWKRm/MW/ymL2ZaP24MmwnegGIoxHkBVyi4cps4/q76c98ViyijoQvdJjAv3ZtUOwbWlYnZ5pU6gPCeZrScHxoTJdxxJJ30DZpMc6qsc3yJVQJlABG2FQFPrhPEGFLP9sCq/M7pY1xH++KsG+jYLB6cU3ItvZ4zntUXRwG2ZBx+XZelsd6FdkVXbDXj/47TNk2Qq8PAqyiK45GgQ+KJjuISAo89ip1xI4tONLCjSHPinD3nz6HiMikQzwn4L8SsB4Wy7rBhMhPRGIWbwHed+L+W3LXhB05Lhwk0YxuOb7QNWRQIDAQAB"
    let settings: [String: Any] = [
      "location": 1, "from_webstore": true, "disable_reasons": [Int](),
      "manifest": [
        "key": key, "name": "Dark Reader", "version": "4.9.135", "manifest_version": 3,
        "background": ["service_worker": "background/index.js"],
        "permissions": ["alarms", "contextMenus", "fontSettings", "scripting", "storage", "tabs"],
        "host_permissions": ["<all_urls>"],
        "optional_permissions": ["contextMenus"],
        "content_scripts": [["matches": ["<all_urls>"], "js": ["inject/index.js"], "all_frames": true]],
      ],
    ]
    try home.addChrome(
      extensions: [darkReader: settings], pinnedExtensions: [darkReader], person2Extensions: [darkReader: settings])
    let browser = try await start()
    try browser.openImportDialog()
    try await browser.chooseImportSource("chrome", named: "Chrome")
    try await browser.continueToExtensions()
    let box = "clair.importExtension.\(darkReader)"
    try require(browser.importElement(box).appears(within: 10), "There's no \(box)")
    XCTAssertEqual((browser.importElement(box).value as? NSNumber)?.boolValue, true, "Dark Reader starts unticked")
    let counts = try await browser.runImport(seconds: 300)
    XCTAssertTrue(counts.split(separator: "\n").contains("1 extension"), "Summary: \(counts)")
    XCTAssertFalse(browser.dialogButton("clair.dialogCancel").exists, "A prompt showed")
    try await browser.finishImport()

    // An export lists it for each profile, with the manifest that lets it
    // install elsewhere without a prompt.
    let exported = home.root.appending(path: "export")
    try FileManager.default.createDirectory(at: exported, withIntermediateDirectories: true)
    let export = try Browser.unpack(try await browser.exportData(to: exported))
    for name in ["Person 1", "Person 2"] {
      let list = try JSONSerialization.jsonObject(
        with: Data(contentsOf: export.appending(path: "\(name)/extensions.json"))) as? [String: [[String: Any]]]
      let entry = list?["extensions"]?.first { $0["id"] as? String == darkReader }
      XCTAssertEqual(entry?["name"] as? String, "Dark Reader", "\(name)'s export has no Dark Reader: \(list ?? [:])")
      XCTAssertEqual(entry?["enabled"] as? Bool, true, "\(name)'s export has it turned off")
      XCTAssertTrue(
        (entry?["manifest"] as? String ?? "").contains("host_permissions"), "\(name)'s export has no manifest for it")
    }
    try await browser.quit()
    let profiles = try browser.profileNames()
    let person = try XCTUnwrap(profiles.first { $0.value == "Person 1" }?.key, "Profiles: \(profiles)")
    let person2 = try XCTUnwrap(profiles.first { $0.value == "Person 2" }?.key, "Profiles: \(profiles)")
    let preferences = browser.dataDirectory.appending(path: "\(person)/Preferences")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: preferences)) as? [String: Any]
    let extensions = json?["extensions"] as? [String: Any]
    XCTAssertTrue(
      (extensions?["pinned_extensions"] as? [String] ?? []).contains(darkReader), "Dark Reader isn't pinned")
    for directory in [person, person2] {
      let secure = try JSONSerialization.jsonObject(
        with: Data(contentsOf: browser.dataDirectory.appending(path: "\(directory)/Secure Preferences")))
        as? [String: Any]
      let installed =
        ((secure?["extensions"] as? [String: Any])?["settings"] as? [String: Any])?[darkReader] as? [String: Any]
      XCTAssertNotNil(installed, "Dark Reader isn't installed in \(directory)")
      XCTAssertEqual((installed?["disable_reasons"] as? [Int]) ?? [], [], "Dark Reader isn't turned on in \(directory)")
    }
  }
}
