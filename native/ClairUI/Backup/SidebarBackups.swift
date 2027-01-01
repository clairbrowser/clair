// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation

/// Makes the sidebar's backups, and puts one back (`sidebar-backup`).
@MainActor
final class SidebarBackups {
  enum RestoreError: Error, Equatable {
    /// The sidebar as it is couldn't be backed up first, or its tabs brought
    /// back to be.
    case noBackup
    /// The file can't be read any more.
    case unreadable
  }

  /// How long after the launch the day's backup is made, and how often it's
  /// looked at again whether another day has come.
  static let launchDelay: Duration = .seconds(90)
  static let interval: Duration = .seconds(30 * 60)

  private let host: any ClairHost
  let store: SidebarBackupStore
  private let now: () -> Date
  private let calendar: Calendar
  private var daily: Task<Void, Never>?
  /// The day the sidebar was last looked at for a daily backup.
  private var lookedAt: Date?
  /// Puts a whole sidebar in place on every Mac once it's in place here, while
  /// sync is on.
  var onRestore: (() -> Void)?
  /// Called just before the sidebar is replaced.
  var willRestore: (() -> Void)?
  /// Whether sync is on, which the dialog says.
  var isSyncing: () -> Bool = { false }

  init(
    host: any ClairHost, store: SidebarBackupStore = SidebarBackupStore(), now: @escaping () -> Date = Date.init,
    calendar: Calendar = .autoupdatingCurrent
  ) {
    self.host = host
    self.store = store
    self.now = now
    self.calendar = calendar
  }

  /// From now on, backs the sidebar up once each day.
  func start() {
    guard daily == nil else { return }
    daily = Task { [weak self] in
      try? await Task.sleep(for: Self.launchDelay)
      while !Task.isCancelled {
        await self?.backUpForToday()
        try? await Task.sleep(for: Self.interval)
      }
    }
  }

  // MARK: Backing up

  /// Makes the day's backup, unless there is one or nothing changed. The tabs
  /// of a profile that hasn't come back are those of the backup before.
  func backUpForToday() async {
    let date = now()
    if let lookedAt, calendar.isDate(lookedAt, inSameDayAs: date) { return }
    guard let snapshot = host.sidebarSnapshot else { return }
    // No profile's tabs are back: no window has opened yet.
    guard snapshot.unread.count < max(snapshot.all(.space).count, 1) else { return }
    lookedAt = date
    let backup = backup(of: snapshot, because: .daily, at: date)
    let (store, calendar, unread) = (store, calendar, snapshot.unread)
    await Task.detached(priority: .utility) { [backup] in
      var backup = backup
      let latest = store.latest()
      if let latest, !unread.isEmpty {
        let known = Set(backup.items.map(\.record.id))
        backup.items += latest.items.filter {
          $0.record.kind == .tab && unread.contains($0.record.space ?? "") && !known.contains($0.record.id)
        }
      }
      let hasToday = store.summaries().contains {
        $0.reason == .daily && calendar.isDate($0.date, inSameDayAs: date)
      }
      if hasToday || latest?.isSame(as: backup) == true { return }
      do {
        try store.write(backup)
      } catch {
        await NativeLayer.logger.error("The sidebar wasn't backed up: \(error, privacy: .public)")
      }
    }.value
  }

  /// Backs up the whole sidebar before something replaces it, every profile's
  /// tabs included. Throws when it can't.
  func backUp(because reason: SidebarBackup.Reason) async throws {
    guard await host.bringBackTabs(), let snapshot = host.sidebarSnapshot, snapshot.unread.isEmpty else {
      throw RestoreError.noBackup
    }
    let backup = backup(of: snapshot, because: reason, at: now())
    let store = store
    do {
      _ = try await Task.detached { try store.write(backup) }.value
    } catch {
      NativeLayer.logger.error("The sidebar wasn't backed up: \(error, privacy: .public)")
      throw RestoreError.noBackup
    }
  }

  private func backup(
    of snapshot: SidebarSnapshot, because reason: SidebarBackup.Reason, at date: Date
  ) -> SidebarBackup {
    let used = snapshot.usedProfiles
    let items = snapshot.records.values
      .filter { $0.kind != .profile || used.contains($0.id) }
      .sorted { $0.id < $1.id }
      .map { record in
        SidebarBackup.Item(
          record: record,
          icon: record.kind == .pin || record.kind == .tab ? host.pageIcon(ofSidebarItem: record.id) : nil)
      }
    return SidebarBackup(date: date, reason: reason, items: items)
  }

  // MARK: Restoring

  /// Puts the sidebar back as it was in the backup at `file`, once the one
  /// there is has been backed up.
  func restore(_ file: URL) async throws {
    let store = store
    guard let backup = await Task.detached(operation: { store.read(file) }).value else {
      throw RestoreError.unreadable
    }
    try await backUp(because: .beforeRestore)
    willRestore?()
    await put(backup)
    onRestore?()
  }

  /// Replaces the sidebar with a backup's.
  private func put(_ backup: SidebarBackup) async {
    let profiles = await profileIDs(for: backup)
    guard let snapshot = host.sidebarSnapshot else { return }
    var change = SidebarChange(force: true)
    for item in backup.items where item.record.kind != .profile {
      var record = item.record
      if let profile = record.profile {
        guard let here = profiles[profile] else { continue }
        record["profile"] = .string(here)
      }
      change.put.append(.init(record: record, icon: item.icon))
    }
    let restored = Set(change.put.map(\.record.id))
    change.remove = snapshot.records.values
      .filter { $0.kind != .profile && !restored.contains($0.id) }
      .map(\.id).sorted()
    await applyAll(change)
  }

  /// Applies `change`, and again what had to wait for a profile's window.
  private func applyAll(_ change: SidebarChange) async {
    let waiting = Set(host.apply(change).waiting)
    guard !waiting.isEmpty, await host.bringBackTabs() else { return }
    var rest = SidebarChange(force: change.force)
    rest.put = change.put.filter { waiting.contains($0.record.id) }
    host.apply(rest)
  }

  /// The record ID here of each profile the backup's items use: the same
  /// profile, or the one of its name, or else a new one.
  private func profileIDs(for backup: SidebarBackup) async -> [String: String] {
    var ids: [String: String] = [:]
    for item in backup.items where item.record.kind == .profile {
      let profiles = host.sidebarSnapshot?.all(.profile) ?? []
      if let same = profiles.first(where: { $0.id == item.record.id })
        ?? profiles.first(where: { $0.name == item.record.name })
      {
        ids[item.record.id] = same.id
      } else if let directory = await host.createProfile(named: item.record.name) {
        let snapshot = host.sidebarSnapshot
        ids[item.record.id] = snapshot?.local.first { $0.value.directory == directory }?.key
      }
    }
    return ids
  }
}
