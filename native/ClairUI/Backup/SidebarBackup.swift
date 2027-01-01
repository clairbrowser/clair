// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// A copy of the sidebar, as one file (`sidebar-backup`).
nonisolated struct SidebarBackup: Codable, Equatable, Sendable {
  enum Reason: String, Codable, Sendable {
    /// The day's.
    case daily
    /// Before iCloud's sidebar took this Mac's place.
    case beforeSync
    /// Before another backup was restored.
    case beforeRestore
  }

  struct Item: Codable, Equatable, Sendable {
    var record: SidebarRecord
    /// The page's icon, as PNG data.
    var icon: Data?
  }

  var version = SidebarRecord.version
  var date: Date
  var reason: Reason
  var items: [Item]

  /// Whether `other` has the same sidebar. When tabs were last used and what
  /// their pages' icons look like don't count.
  func isSame(as other: SidebarBackup) -> Bool {
    Self.comparable(items) == Self.comparable(other.items)
  }

  private static func comparable(_ items: [Item]) -> [String: SidebarRecord] {
    Dictionary(
      items.map { item in
        var record = item.record
        record["used"] = nil
        return (record.id, record)
      }, uniquingKeysWith: { $1 })
  }

  func count(_ kinds: SidebarRecord.Kind...) -> Int {
    items.count { kinds.contains($0.record.kind) }
  }
}

/// What a list of backups shows of one.
nonisolated struct SidebarBackupSummary: Equatable, Identifiable, Sendable {
  let file: URL
  let date: Date
  let reason: SidebarBackup.Reason
  let spaces: Int
  /// Pinned tabs, favorites and Today tabs.
  let tabs: Int

  var id: URL { file }
}

/// The folder of backups. Its calls read and write files, so they're made off
/// the main thread.
nonisolated struct SidebarBackupStore: Sendable {
  static let dailyLimit = 7
  static let replacementLimit = 5

  let folder: URL

  init(folder: URL = ClairDataFolder.url().appending(path: "Sidebar Backups", directoryHint: .isDirectory)) {
    self.folder = folder
  }

  /// Every backup that can be read, newest first.
  func summaries() -> [SidebarBackupSummary] {
    files().compactMap { file in
      guard let backup = read(file) else { return nil }
      return SidebarBackupSummary(
        file: file, date: backup.date, reason: backup.reason, spaces: backup.count(.space),
        tabs: backup.count(.pin, .tab))
    }.sorted { $0.date > $1.date }
  }

  /// The newest backup that can be read, or nil.
  func latest() -> SidebarBackup? {
    files().compactMap(read).max { $0.date < $1.date }
  }

  /// Nil for a file that isn't a backup, or is a newer Clair's.
  func read(_ file: URL) -> SidebarBackup? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    guard let data = try? Data(contentsOf: file), let backup = try? decoder.decode(SidebarBackup.self, from: data),
      backup.version <= SidebarRecord.version
    else { return nil }
    return backup
  }

  /// Writes `backup`, which only the user can read, then deletes the oldest of
  /// its sort that are over the limit.
  @discardableResult
  func write(_ backup: SidebarBackup) throws -> URL {
    let manager = FileManager.default
    try manager.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .secondsSince1970
    encoder.outputFormatting = .sortedKeys
    let data = try encoder.encode(backup)
    let file = folder.appending(path: "\(UUID().uuidString).json")
    // Whole or not at all: under another name until it's written.
    let partial = file.appendingPathExtension("partial")
    guard manager.createFile(atPath: partial.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
      throw CocoaError(.fileWriteUnknown)
    }
    do {
      let handle = try FileHandle(forWritingTo: partial)
      try handle.write(contentsOf: data)
      try handle.synchronize()
      try handle.close()
      try manager.moveItem(at: partial, to: file)
    } catch {
      try? manager.removeItem(at: partial)
      throw error
    }
    prune()
    return file
  }

  private func prune() {
    let all = summaries()
    let daily = all.filter { $0.reason == .daily }.dropFirst(Self.dailyLimit)
    let others = all.filter { $0.reason != .daily }.dropFirst(Self.replacementLimit)
    for backup in daily + others {
      try? FileManager.default.removeItem(at: backup.file)
    }
  }

  private func files() -> [URL] {
    let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    return (contents ?? []).filter { $0.pathExtension == "json" }
  }
}
