// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// A file that stands for iCloud in a package for tests, which can't be signed
/// for it. Two copies of Clair given the same folder sync through it, and a
/// test can read and write it (`docs/testing.md`, "Local checks"). A file that
/// isn't what it should be stands for an iCloud that can't be reached.
@MainActor
final class FolderTransport: SyncTransport {
  /// Names the folder. Only a package marked `ClairNonOfficialPackage` reads
  /// it.
  nonisolated static let variable = "CLAIR_TEST_SYNC_FOLDER"

  nonisolated struct Contents: Codable {
    struct Entry: Codable {
      var record: SidebarRecord
      var icon: Data?
      var version: Int
    }

    var index: SyncIndex?
    var zones: [String: [String: Entry]] = [:]
    /// What was removed, with when.
    var removed: [String: [String: Int]] = [:]
    /// Counts every change.
    var clock = 0
  }

  static func folder(environment: [String: String], isNonOfficial: Bool) -> URL? {
    guard isNonOfficial, let path = environment[variable], !path.isEmpty else { return nil }
    return URL(filePath: path, directoryHint: .isDirectory)
  }

  weak var delegate: (any SyncTransportDelegate)?
  private let file: URL
  private var zone: String?
  private var seen = 0
  private var saves: [String] = []
  private var removes: [String] = []
  private var sending: Task<Void, Never>?

  init(folder: URL) { file = folder.appending(path: "cloud.json") }

  private func read() throws -> Contents {
    guard let data = try? Data(contentsOf: file) else { return Contents() }
    guard let contents = try? JSONDecoder().decode(Contents.self, from: data) else { throw SyncProblem.offline }
    return contents
  }

  /// Keeps the other copy of Clair from reading and writing the file meanwhile, or
  /// one's change would undo the other's.
  private func locked<Value>(_ body: () throws -> Value) throws -> Value {
    let lock = open(file.deletingLastPathComponent().appending(path: "cloud.lock").path, O_CREAT | O_RDWR, 0o600)
    guard lock >= 0 else { throw SyncProblem.offline }
    defer { close(lock) }
    guard flock(lock, LOCK_EX) == 0 else { throw SyncProblem.offline }
    return try body()
  }

  private func write(_ contents: Contents) throws { try JSONEncoder().encode(contents).write(to: file, options: .atomic) }

  private func tag(_ version: Int) -> Data { Data("\(version)".utf8) }

  private func item(_ entry: Contents.Entry) -> SyncRecord {
    SyncRecord(record: entry.record, icon: entry.icon, tag: tag(entry.version))
  }

  func account() async throws -> String { "test" }
  func index() async throws -> SyncIndex? { try read().index }

  func records(in zone: String) async throws -> [SyncRecord] {
    let contents = try read()
    seen = contents.clock
    return contents.zones[zone, default: [:]].values.map(item)
  }

  func replace(_ old: SyncIndex?, with records: [SyncRecord]) async throws -> (SyncIndex, [SyncRecord]) {
    try locked { try replaceNow(old, with: records) }
  }

  private func replaceNow(_ old: SyncIndex?, with records: [SyncRecord]) throws -> (SyncIndex, [SyncRecord]) {
    var contents = try read()
    guard contents.index == old else { throw SyncIndexChanged() }
    let index = SyncIndex(zone: CloudKitTransport.zonePrefix + UUID().uuidString)
    contents.zones = [index.zone: [:]]
    contents.removed = [:]
    for record in records {
      contents.clock += 1
      contents.zones[index.zone]?[record.record.id] = .init(
        record: record.record, icon: record.icon, version: contents.clock)
    }
    contents.index = index
    try write(contents)
    seen = contents.clock
    return (index, contents.zones[index.zone, default: [:]].values.map(item))
  }

  func deleteEverything() async throws { try locked { try write(Contents()) } }

  func start(zone: String, state: Data?) {
    self.zone = zone
    if let state { seen = Int(String(decoding: state, as: UTF8.self)) ?? 0 }
  }

  func stop() { zone = nil }

  func enqueue(save: [String], remove: [String]) {
    (saves, removes) = (save, remove)
    guard !save.isEmpty || !remove.isEmpty else { return }
    // Sent by itself a moment later, as CKSyncEngine does.
    sending?.cancel()
    sending = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(300))
      if !Task.isCancelled { await self?.syncNow() }
    }
  }

  func syncNow() async {
    do { try locked(syncLocked) } catch { delegate?.didMeet(.offline) }
  }

  private func syncLocked() {
    guard let zone else { return }
    guard var contents = try? read() else {
      delegate?.didMeet(.offline)
      return
    }
    delegate?.didMeet(nil)
    guard contents.index?.zone == zone else {
      delegate?.indexDidChange(contents.index)
      return
    }
    let changed = contents.zones[zone, default: [:]].values.filter { $0.version > seen }.map(item)
    let removed = contents.removed[zone, default: [:]].filter { $0.value > seen }.map(\.key)
    seen = contents.clock
    if !changed.isEmpty || !removed.isEmpty { delegate?.didFetch(changed: changed, removed: removed) }
    delegate?.didFinishFetching()
    var saved: [SyncRecord] = []
    for id in saves {
      guard let record = delegate?.recordToSave(id) else { continue }
      contents.clock += 1
      let entry = Contents.Entry(
        record: record.record, icon: record.icon ?? contents.zones[zone]?[id]?.icon, version: contents.clock)
      contents.zones[zone, default: [:]][id] = entry
      contents.removed[zone]?[id] = nil
      saved.append(item(entry))
    }
    for id in removes {
      contents.clock += 1
      contents.zones[zone]?[id] = nil
      contents.removed[zone, default: [:]][id] = contents.clock
    }
    let gone = removes
    (saves, removes) = ([], [])
    if !saved.isEmpty || !gone.isEmpty {
      do { try write(contents) } catch { return }
      seen = contents.clock
      delegate?.didSave(saved)
      delegate?.didRemove(gone)
    }
    delegate?.stateDidChange(tag(seen))
  }
}
