// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

extension Browser {
  /// Types a path in the open or save panel on the dialog's window and accepts
  /// the panel.
  func chooseInPanel(_ path: String) async throws {
    try require(ui.sheets.firstMatch.appears(within: 10), "No file panel opened")
    ui.typeKey("g", modifierFlags: [.command, .shift])
    ui.typeText(path + "\n")
    // The panel says nothing once it has gone to the folder.
    try await Task.sleep(for: .seconds(1))
    ui.typeKey(.return, modifierFlags: [])
  }

  /// Exports everything with Clair › Export Clair Data… into `folder`, which
  /// has no other .zip, and returns the file.
  func exportData(to folder: URL) async throws -> URL {
    ui.menuBars.menuBarItems["Clair"].click()
    let item = clairMenuItem(titled: "Export Clair Data…")
    try require(item.appears(within: 10), "The Clair menu has no Export Clair Data…")
    item.click()
    let opened = await waitForDialogTitle("Export your Clair data")
    try require(opened, "Export Clair Data… opened no dialog")
    dialogButton("clair.dialogDefault").click()
    try await chooseInPanel(folder.path)
    let saved = await waitForDialogTitle("Export Complete", seconds: 60)
    try require(saved, "The export didn't finish: \(dialogTitle ?? "no title")")
    try await finishImport()
    let name = try FileManager.default.contentsOfDirectory(atPath: folder.path).first { $0.hasSuffix(".zip") }
    return folder.appending(path: try XCTUnwrap(name, "No file was saved"))
  }

  /// Unpacks an export beside it.
  static func unpack(_ zip: URL) throws -> URL {
    let folder = zip.deletingPathExtension()
    let unzip = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", zip.path, folder.path])
    unzip.waitUntilExit()
    return folder
  }
}

/// Exporting Clair's data and importing it back, which needs the engine on
/// both sides: it reads the stores, the tab strips, the bookmarks, the history
/// and the icons, and writes them again from the file.
@MainActor
final class ExportTests: NativeWindowTestCase {
  private var folder: URL!

  override func setUp() async throws {
    executionTimeAllowance = 300
    try await super.setUp()
    folder = FileManager.default.temporaryDirectory.appending(path: "ClairExportTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
    try await super.tearDown()
  }

  /// ClairUI's version 1 export, whose Today tab is a page of the suite's
  /// server, with a visit an hour old, since history drops older ones, a pinned
  /// tab's icon, and, as a file made to deceive would have it, Dark Reader's ID
  /// and permissions under another name.
  private func export() throws -> URL {
    let export = folder.appending(path: "export")
    try FileManager.default.copyItem(at: ImportHome.unitFixtures.appending(path: "Clair Export 1"), to: export)
    let clair = export.appending(path: "clair.json")
    try String(contentsOf: clair, encoding: .utf8)
      .replacingOccurrences(of: "https://pie.example/", with: "\(page)?clair-export-today")
      .write(to: clair, atomically: true, encoding: .utf8)
    let personal = export.appending(path: "Personal")
    let visit = (Date.now.timeIntervalSince1970 - 3600) * 1_000_000
    try Data(
      #"{"history":[{"url":"https://visited.example/","title":"Visited","time_usec":\#(visit.rounded()),"visit_count":3}]}"#
        .utf8
    ).write(to: personal.appending(path: "History.json"))
    try Data(
      #"{"icons":[{"file":"1.png","pages":["https://map.example/"],"url":"https://map.example/icon.png"}]}"#.utf8
    ).write(to: personal.appending(path: "icons.json"))
    let manifest = String(decoding: try JSONSerialization.data(withJSONObject: DarkReader.manifest), as: UTF8.self)
    let disguised: [String: Any] = [
      "id": DarkReader.id, "name": "Another Tool", "enabled": true, "pinned": false, "manifest": manifest,
    ]
    try JSONSerialization.data(withJSONObject: ["extensions": [disguised]])
      .write(to: personal.appending(path: "extensions.json"))
    return export
  }

  private func json(_ file: URL) throws -> [String: Any] {
    try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any], file.path)
  }

  /// `item` without its title, which a page that loads can change.
  private func untitled(_ item: Any) -> NSObject {
    if let list = item as? [Any] { return list.map(untitled) as NSArray }
    if let dictionary = item as? [String: Any] {
      return dictionary.filter { $0.key != "title" }.mapValues(untitled) as NSDictionary
    }
    return item as? NSObject ?? NSNull()
  }

  /// An export imported, then exported again, holds what it did: both profiles
  /// with their Spaces in order, a nested folder, a named split, names, icons,
  /// favorites, bookmarks, history, link rules and settings, whether or not a
  /// window has shown its Spaces since the launch.
  func testAnExportComesBackAsItWas() async throws {
    let source = try export()
    let browser = try await startBrowser()
    browser.ui.activate()
    try require(browser.nativeWindow.appears(within: 30), "Clair shows no native window")

    try browser.openImportDialog()
    try await browser.chooseImportSource("clair", named: "Clair")
    browser.dialogButton("clair.dialogDefault").click()
    try await browser.chooseInPanel(source.path)
    let accepted = await Harness.wait(for: 10) { browser.dialogButton("clair.dialogDefault").label == "Continue" }
    try require(accepted, "The export wasn't accepted")
    let counts = try await browser.runImport()
    for count in ["3 Spaces", "1 favorite", "3 pinned tabs", "1 Today tab", "2 bookmarks", "1 history entry", "2 link rules", "Settings"] {
      XCTAssertTrue(counts.contains(count), "The summary doesn't say \(count): \(counts)")
    }
    // ImportTests installs it with the same manifest under its own name.
    XCTAssertEqual(
      browser.lines("clair.importFailure"), "Another Tool", "An extension under another's name isn't listed as failed")
    try await browser.finishImport()

    // Quit and relaunched into Clair's own Space, so nothing has shown the
    // imported profiles' Spaces before they're exported.
    try await browser.relaunch()
    browser.ui.activate()
    let zip = try await browser.exportData(to: folder)
    XCTAssertTrue(
      zip.lastPathComponent.wholeMatch(of: /Clair Export \d{4}-\d\d-\d\d\.zip/) != nil,
      "The file is named \(zip.lastPathComponent)")
    let mode = try FileManager.default.attributesOfItem(atPath: zip.path)[.posixPermissions] as? Int
    XCTAssertEqual(mode, 0o600, "Others can read the file")
    let again = try Browser.unpack(zip)

    let before = try json(source.appending(path: "clair.json")), after = try json(again.appending(path: "clair.json"))
    let profiles = { (export: [String: Any]) in
      (export["profiles"] as? [[String: Any]] ?? []).filter { ["Personal", "Work"].contains($0["name"] as? String) }
    }
    let spaces = { (profile: [String: Any]) in profile["spaces"] as? [[String: Any]] ?? [] }
    XCTAssertEqual(profiles(after).count, 2, "Profiles: \(profiles(after).map { $0["name"] ?? "" })")
    for (was, now) in zip2(profiles(before), profiles(after)) {
      XCTAssertEqual(untitled(was["favorites"] as Any), untitled(now["favorites"] as Any), "The favorites changed")
      for (was, now) in zip2(spaces(was), spaces(now)) {
        for key in ["name", "icon", "pinned", "today"] {
          XCTAssertEqual(
            was[key].map(untitled), now[key].map(untitled), "\(was["name"] ?? "")'s \(key) changed")
        }
      }
    }
    let order = profiles(after).flatMap(spaces).sorted { ($0["position"] as? Int ?? -1) < ($1["position"] as? Int ?? -1) }
    XCTAssertEqual(order.map { $0["name"] as? String }, ["Home", "Office", "Travel"], "The Spaces' order changed")
    XCTAssertEqual(
      untitled(before["linkRules"] as Any), untitled(after["linkRules"] as Any), "The link rules changed")

    let personal = again.appending(path: "Personal")
    XCTAssertEqual(
      try String(contentsOf: personal.appending(path: "Bookmarks.html"), encoding: .utf8),
      try String(contentsOf: source.appending(path: "Personal/Bookmarks.html"), encoding: .utf8), "The bookmarks changed")
    let history = try json(personal.appending(path: "History.json"))["history"] as? [[String: Any]] ?? []
    let visited = history.first { $0["url"] as? String == "https://visited.example/" }
    XCTAssertEqual(visited?["title"] as? String, "Visited", "The history lost its page: \(history)")
    let extensions = try String(contentsOf: personal.appending(path: "extensions.json"), encoding: .utf8)
    XCTAssertFalse(extensions.contains(DarkReader.id), "The extension under another's name was installed: \(extensions)")
    let icons = try json(personal.appending(path: "icons.json"))["icons"] as? [[String: Any]] ?? []
    let icon = icons.first { ($0["pages"] as? [String])?.contains("https://map.example/") == true }
    let picture = try XCTUnwrap(
      NSBitmapImageRep(
        data: Data(contentsOf: personal.appending(path: "icons/\(try XCTUnwrap(icon?["file"] as? String, "\(icons)"))"))),
      "The pinned tab's icon doesn't read")
    let original = try XCTUnwrap(
      NSBitmapImageRep(data: Data(contentsOf: source.appending(path: "Personal/icons/1.png"))))
    XCTAssertEqual(picture.pixelsWide, original.pixelsWide, "The pinned tab's icon has another size")
    XCTAssertEqual(picture.colorAt(x: 0, y: 0), original.colorAt(x: 0, y: 0), "The pinned tab's icon changed")

    let settingsBefore = try json(source.appending(path: "settings.json"))
    let settingsAfter = try json(again.appending(path: "settings.json"))
    for key in settingsBefore.keys where !["blockLists", "sites"].contains(key) {
      XCTAssertEqual(
        settingsBefore[key] as? NSObject, settingsAfter[key] as? NSObject, "The setting \(key) changed")
    }
    // Added to the suite's own, which turns developer mode off for the
    // server's hosts.
    let sitesAfter = settingsAfter["sites"] as? [String: [String]] ?? [:]
    for (key, sites) in try XCTUnwrap(settingsBefore["sites"] as? [String: [String]]) {
      XCTAssertTrue(
        Set(sites).isSubset(of: sitesAfter[key] ?? []), "The sites \(key) lost some: \(sitesAfter[key] ?? [])")
    }
  }

  private func zip2<A, B>(_ a: [A], _ b: [B]) -> [(A, B)] {
    XCTAssertEqual(a.count, b.count)
    return Array(zip(a, b))
  }
}
