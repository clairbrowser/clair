// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// The export dialog's steps (data-export).
@MainActor
struct ExportFlowTests {
  let host = FakeHost()
  let folder: URL

  init() throws {
    folder = FileManager.default.temporaryDirectory.appending(path: "ExportFlowTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder.appending(path: "tmp"), withIntermediateDirectories: true)
    host.createProfile(named: "Work") { _ in }
    host.exportSnapshot = { _ in
      Data(
        #"""
        {"version":1,"linkRules":[],"profiles":[{"id":"Default","name":"Default","spaces":[],"favorites":[],
        "bookmarks":[],"extensions":[]}]}
        """#.utf8)
    }
  }

  private var file: URL { folder.appending(path: "a.zip") }
  private var leftovers: [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "tmp").path)) ?? []
  }

  private func flow() -> ExportFlow {
    // 31 December 2026, 23:30 in New York, which is 2027 already in UTC.
    ExportFlow(
      host: host, settings: { ClairSettings() }, temporaryDirectory: folder.appending(path: "tmp"),
      now: { Date(timeIntervalSince1970: 1_798_777_800) }, timeZone: TimeZone(identifier: "America/New_York")!)
  }

  @Test func theFileIsNamedForTheMacsDate() {
    #expect(flow().proposedName == "Clair Export 2026-12-31.zip")
  }

  @Test func nothingTickedCantExport() {
    let flow = flow()
    #expect(flow.rows.map(\.name) == ["Default", "Work"])
    #expect(ExportDialog.page(for: flow).buttons.map(\.isEnabled) == [true, true])
    flow.setTicked(false, at: 0)
    flow.setTicked(false, at: 1)
    #expect(ExportDialog.page(for: flow).buttons.map(\.isEnabled) == [true, false])
  }

  @Test func cancellingThePanelKeepsTheTicks() {
    let flow = flow()
    flow.setTicked(false, at: 1)
    flow.includesHistory = false
    flow.chooseDestination = { _, done in done(nil) }
    flow.chooseFile()
    #expect(flow.step == .options)
    #expect(flow.rows.map(\.isTicked) == [true, false])
    #expect(!flow.includesHistory)
    #expect(host.exportRequests.isEmpty)
  }

  @Test func theTickedProfilesAreSaved() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let flow = flow()
    flow.setTicked(false, at: 1)
    flow.includesHistory = false
    let file = file
    flow.chooseDestination = { _, done in done(file) }
    flow.chooseFile()
    #expect(flow.step == .exporting)
    #expect(ExportDialog.page(for: flow).buttons.isEmpty)
    await flow.exportTask?.value
    #expect(flow.step == .complete)
    let request = try #require(host.exportRequests.first)
    #expect(request.profileIDs == [FakeHost.defaultProfileID] && !request.includesHistory)
    #expect(SafariExport.zipEntries(file).contains("clair.json"))
    #expect(leftovers.isEmpty)
    let page = ExportDialog.page(for: flow)
    #expect(page.message == "a.zip")
    #expect(page.buttons.map(\.title) == ["Done"] && page.escapePressesDefault)
    #expect(page.leadingButton?.title == "Show in Finder")
  }

  @Test func aFailedReadOrWriteSavesNothing() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let snapshot = host.exportSnapshot
    host.exportSnapshot = { _ in nil }
    let unread = flow()
    var ends = 0
    unread.onEnd = { ends += 1 }
    unread.export(to: file)
    await unread.exportTask?.value
    #expect(ends == 1)
    #expect(unread.step == .failed)
    #expect(!FileManager.default.fileExists(atPath: file.path))

    host.exportSnapshot = snapshot
    let unwritten = flow()
    unwritten.export(to: folder.appending(path: "missing/a.zip"))
    await unwritten.exportTask?.value
    #expect(unwritten.step == .failed)
    #expect(ExportDialog.page(for: unwritten).title == "Export Failed")
    #expect(unwritten.failure == .disk)
    #expect(leftovers.isEmpty)
  }

  /// The dialog's window may close while the one the export needs opens.
  @Test func anExportOutlivesItsDialogWhileAWindowOpens() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    var ready: (@MainActor (Bool) -> Void)?
    var ended: CheckedContinuation<Void, Never>?
    do {
      // The dialog alone holds the flow.
      let flow = flow()
      flow.prepareWindow = { ready = $0 }
      flow.onEnd = { ended?.resume() }
      flow.export(to: file)
    }
    await withCheckedContinuation { continuation in
      ended = continuation
      ready?(true)
      // The last reference but the task's, which hasn't started yet.
      ready = nil
    }
    #expect(SafariExport.zipEntries(file).contains("clair.json"))
  }

  /// Chromium may refuse the window an export needs.
  @Test func noWindowFailsTheExport() {
    let flow = flow()
    flow.prepareWindow = { ready in ready(false) }
    flow.export(to: file)
    #expect(flow.step == .failed)
    #expect(host.exportRequests.isEmpty)
  }

  @Test func theFailureSaysWhatItWasAbout() async {
    defer { try? FileManager.default.removeItem(at: folder) }
    let work = host.profiles[1].profileID
    host.exportSnapshot = { _ in nil }
    let messages: [(String?, ProfileID?, String)] = [
      ("history", work, "Clair couldn't read the history of “Work”. Export again with it or History unticked."),
      ("bookmarks", work, "Clair couldn't read the bookmarks of “Work”. Export again with it unticked."),
      ("profile", work, "Clair couldn't read the profile “Work”. Export again with it unticked."),
      ("disk", work, "Clair couldn't save the file. Make sure there's enough space, or choose another place."),
      (nil, nil, "Clair couldn't export your data. Try again."),
    ]
    for (problem, profileID, message) in messages {
      host.exportFailure = (problem, profileID)
      let flow = flow()
      flow.export(to: file)
      await flow.exportTask?.value
      #expect(ExportDialog.page(for: flow).message == message)
    }
  }

  @Test func theItemFollowsTheImports() {
    let menu = NSMenu()
    let importMenu = ImportMenu(host: host)
    menu.addItem(importMenu.item)
    menu.addItem(.separator())
    let exportMenu = ExportMenu(host: host) { ClairSettings() }
    exportMenu.install(after: importMenu.item)
    exportMenu.install(after: importMenu.item)
    #expect(menu.items.map(\.title) == ["Import from Another Browser…", "Export Clair Data…", ""])
  }

  /// A dialog begun on a new window before it showed was left in the screen's
  /// corner, away from it.
  @Test func aNewWindowIsWaitedForUntilItShows() async {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    var calls = 0
    window.whenShown { calls += 1 }
    await turnOfTheRunLoop()
    #expect(calls == 0)
    window.showOffScreen()
    for _ in 0..<2 {
      NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
    }
    #expect(calls == 1)
  }

  private func turnOfTheRunLoop() async {
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
  }

  @Test func oneDialogAtATime() {
    let window = PinWindow()
    defer {
      window.controller.dialogs.cancelAll()
      window.controller.window?.close()
    }
    let exportMenu = ExportMenu(host: window.host) { ClairSettings() }
    exportMenu.show(on: window.controller)
    let first = exportMenu.dialog
    #expect(first != nil)
    exportMenu.show(on: window.controller)
    #expect(exportMenu.dialog === first)
  }
}
