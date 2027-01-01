// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// The sidebar's backups (`sidebar-backup`).
@MainActor
final class SidebarBackupTests {
  let host = FakeHost()
  let folder = FileManager.default.temporaryDirectory.appending(path: "SidebarBackupTests-\(UUID().uuidString)")
  var date = Date(timeIntervalSince1970: 1_798_700_000)
  lazy var store = SidebarBackupStore(folder: folder)
  lazy var backups = SidebarBackups(host: host, store: store, now: { [weak self] in self?.date ?? Date() })

  init() {
    host.sidebar = [
      "p": ["id": "p", "kind": "profile", "name": "Personal", "default": true, "directory": "Default"],
      "home": ["id": "home", "kind": "space", "name": "Home", "profile": "p", "order": "a0"],
      "mail": [
        "id": "mail", "kind": "pin", "space": "home", "order": "a0", "url": "https://mail.example/", "title": "Mail",
      ],
      "news": [
        "id": "news", "kind": "tab", "space": "home", "order": "a0", "url": "https://news.example/", "title": "News",
        "used": 1000,
      ],
    ]
    host.pageIcons["mail"] = Data("png".utf8)
  }

  deinit { try? FileManager.default.removeItem(at: folder) }

  private func nextDay() { date += 86_400 }
  private func rename(_ id: String, _ name: String) { host.sidebar[id]!["name"] = name }

  // MARK: Each day

  @Test func aDayHasOneBackupAndOnlyAfterAChange() async {
    await backups.backUpForToday()
    #expect(store.summaries().map(\.tabs) == [2])
    rename("home", "House")
    await backups.backUpForToday()
    #expect(store.summaries().count == 1)
    nextDay()
    await backups.backUpForToday()
    #expect(store.summaries().count == 2)
    // When a tab was last used is no change.
    nextDay()
    host.sidebar["news"]!["used"] = 2000
    await backups.backUpForToday()
    #expect(store.summaries().count == 2)
  }

  /// A relaunch on the same day.
  @Test func aRelaunchMakesNoSecondBackup() async {
    await backups.backUpForToday()
    rename("home", "House")
    await SidebarBackups(host: host, store: store, now: { [date] in date + 60 }).backUpForToday()
    #expect(store.summaries().count == 1)
  }

  /// "A Space not shown since the launch".
  @Test func aProfileThatIsntBackKeepsItsTabsFromTheBackupBefore() async throws {
    host.sidebar["work"] = ["id": "work", "kind": "space", "name": "Work", "profile": "q", "order": "a1"]
    host.sidebar["q"] = ["id": "q", "kind": "profile", "name": "Work", "directory": "Profile 1"]
    host.sidebar["doc"] = [
      "id": "doc", "kind": "tab", "space": "work", "order": "a0", "url": "https://doc.example/", "title": "",
    ]
    await backups.backUpForToday()
    nextDay()
    host.unreadSpaces = ["work"]
    rename("home", "House")
    await backups.backUpForToday()
    #expect(host.bringBackTabsCount == 0)
    let latest = try #require(store.latest())
    #expect(latest.items.contains { $0.record.id == "doc" })
    #expect(latest.items.contains { $0.record.name == "House" })
  }

  @Test func nothingIsBackedUpBeforeAWindowOpens() async {
    host.unreadSpaces = ["home"]
    await backups.backUpForToday()
    #expect(store.summaries().isEmpty)
    host.unreadSpaces = []
    await backups.backUpForToday()
    #expect(store.summaries().count == 1)
  }

  /// A full disk, say, which has room again later that day.
  @Test func aBackupThatFailedIsTriedAgainTheSameDay() async throws {
    try Data().write(to: folder)
    await backups.backUpForToday()
    try FileManager.default.removeItem(at: folder)
    await backups.backUpForToday()
    #expect(store.summaries().count == 1)
  }

  // MARK: The files

  @Test func sevenDailyBackupsAndFiveOthersAreKept() throws {
    for day in 0..<9 {
      try store.write(SidebarBackup(date: date + Double(day) * 86_400, reason: .daily, items: []))
    }
    for hour in 0..<6 {
      try store.write(
        SidebarBackup(date: date + Double(hour), reason: hour % 2 == 0 ? .beforeSync : .beforeRestore, items: []))
    }
    let kept = store.summaries()
    #expect(kept.count { $0.reason == .daily } == 7)
    #expect(kept.count { $0.reason != .daily } == 5)
    #expect(kept.filter { $0.reason == .daily }.map(\.date).min() == date + 2 * 86_400)
  }

  @Test func onlyTheUserReadsThem() throws {
    let file = try store.write(SidebarBackup(date: date, reason: .daily, items: []))
    let permissions = { (url: URL) in
      try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }
    #expect(try permissions(file) == 0o600)
    #expect(try permissions(folder) == 0o700)
  }

  @Test func aDamagedOrNewerFileIsLeftOut() throws {
    try store.write(SidebarBackup(date: date, reason: .daily, items: []))
    try Data("{".utf8).write(to: folder.appending(path: "damaged.json"))
    try store.write(SidebarBackup(version: SidebarRecord.version + 1, date: date, reason: .daily, items: []))
    #expect(store.summaries().count == 1)
  }

  // MARK: Restoring

  private func restoreNewest(_ reason: SidebarBackup.Reason = .daily) async throws {
    try await backups.restore(try #require(store.summaries().first { $0.reason == reason }).file)
  }

  /// "A deleted Space" and "A tab opened since", and back again.
  @Test func restoringPutsTheSidebarBackAndCanBeUndone() async throws {
    await backups.backUpForToday()
    let before = host.sidebar
    for id in ["mail", "news", "home"] { host.sidebar[id] = nil }
    host.sidebar["away"] = ["id": "away", "kind": "space", "name": "Away", "profile": "p", "order": "a0"]
    host.sidebar["new"] = [
      "id": "new", "kind": "tab", "space": "away", "order": "a0", "url": "https://new.example/", "title": "",
    ]
    let after = host.sidebar
    try await restoreNewest()
    #expect(NSDictionary(dictionary: host.sidebar) == NSDictionary(dictionary: before))
    #expect(host.pageIcons["mail"] == Data("png".utf8))
    #expect(host.appliedChanges.last?["force"] as? Bool == true)
    try await restoreNewest(.beforeRestore)
    #expect(NSDictionary(dictionary: host.sidebar) == NSDictionary(dictionary: after))
  }

  /// "A profile removed since": the one of its name, or a new one.
  @Test func aProfileThatIsGoneIsFoundByNameOrMade() async throws {
    await backups.backUpForToday()
    host.sidebar["p"] = nil
    host.sidebar["r"] = ["id": "r", "kind": "profile", "name": "Personal", "directory": "Profile 2"]
    try await restoreNewest()
    #expect(host.sidebar["home"]?["profile"] as? String == "r")

    host.sidebar["r"] = nil
    host.canCreateProfiles = false
    let applied = host.appliedChanges.count
    await #expect(throws: SidebarBackups.RestoreError.noProfile) { try await self.restoreNewest() }
    #expect(host.appliedChanges.count == applied)
    host.canCreateProfiles = true
    try await restoreNewest()
    let made = try #require(host.sidebar.values.first { $0["kind"] as? String == "profile" })
    #expect(made["name"] as? String == "Personal" && host.sidebar["home"]?["profile"] as? String == made["id"] as? String)
  }

  /// Waiting for a profile's window in vain isn't a restored sidebar.
  @Test func aRestoreInPartSaysSo() async throws {
    await backups.backUpForToday()
    host.sidebar["news"] = nil
    host.itemsThatWait = ["news"]
    var whole: Bool?
    backups.didRestore = { whole = $0 }
    await #expect(throws: SidebarBackups.RestoreError.incomplete) { try await self.restoreNewest() }
    #expect(whole == false)
    host.itemsThatWait = []
    try await restoreNewest()
    #expect(whole == true && host.sidebar["news"] != nil)
  }

  @Test func nothingChangesWithoutABackupFirst() async throws {
    await backups.backUpForToday()
    rename("home", "House")
    host.canBringBackTabs = false
    await #expect(throws: SidebarBackups.RestoreError.noBackup) { try await self.restoreNewest() }
    host.canBringBackTabs = true
    // No room, or no permission, for the backup.
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
    await #expect(throws: SidebarBackups.RestoreError.noBackup) { try await self.restoreNewest() }
    #expect(host.appliedChanges.isEmpty)
  }

  // MARK: The dialog

  @Test func restoreNeedsASelection() async throws {
    let flow = RestoreSidebarFlow(source: backups)
    await flow.load()
    #expect(RestoreSidebarDialog.page(for: flow).message == RestoreSidebarDialog.emptyMessage)
    #expect(RestoreSidebarDialog.page(for: flow).buttons.map(\.isEnabled) == [true, false])

    await backups.backUpForToday()
    backups.isSyncing = { true }
    let syncing = RestoreSidebarFlow(source: backups)
    await syncing.load()
    #expect(RestoreSidebarDialog.page(for: syncing).message == RestoreSidebarDialog.syncMessage)
    syncing.selection = syncing.backups.first?.id
    #expect(RestoreSidebarDialog.page(for: syncing).buttons.map(\.isEnabled) == [true, true])
  }

  /// `help-menu`, "Help menu items" and "Troubleshooting submenu".
  @Test func theHelpMenuEndsWithTroubleshooting() {
    let help = NSMenu(title: "Help")
    HelpMenu(host: host).install(in: help)
    let menu = TroubleshootingMenu(backups: backups)
    menu.install(in: help)
    menu.install(in: help)
    #expect(help.items.suffix(2).map(\.title) == ["", "Troubleshooting"])
    #expect(help.numberOfItems == 5)
    #expect(menu.item.submenu?.items.map(\.title) == ["Restore Sidebar…"])
    #expect(menu.restoreItem.isEnabled)
  }

  // MARK: Records

  /// `icloud-sync`, "Different versions of Clair".
  @Test func aPropertyThisClairDoesntKnowIsKept() throws {
    let text = #"{"id":"a","kind":"pin","order":"a0","later":{"x":[1,true,null,"y"]}}"#
    let record = try JSONDecoder().decode(SidebarRecord.self, from: Data(text.utf8))
    let again = try JSONDecoder().decode(SidebarRecord.self, from: JSONEncoder().encode(record))
    #expect(again == record)
    #expect(again["later"]?.object?["x"] == .array([.number(1), .bool(true), .null, .string("y")]))
  }

  @Test func theDataFolderFollowsTheLaunch() {
    #expect(ClairDataFolder.url(arguments: ["Clair", "--user-data-dir=/tmp/x y"]).path == "/tmp/x y")
    #expect(ClairDataFolder.url(arguments: ["Clair"]).path.hasSuffix("/Library/Application Support/Clair"))
  }
}
