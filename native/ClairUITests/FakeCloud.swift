// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

@testable import ClairUI

/// iCloud, in memory, for the Macs of one test.
@MainActor
final class FakeCloud {
  struct Entry: Equatable {
    var record: SyncRecord
    var version: Int
  }

  var account = "account"
  var index: SyncIndex?
  /// Each zone's items, and its deletions with when they happened.
  var zones: [String: [String: Entry]] = [:]
  var deletions: [String: [String: Int]] = [:]
  private(set) var clock = 0
  private(set) var saves: [String] = []

  func tick() -> Int {
    clock += 1
    return clock
  }

  /// The items in use, by ID.
  var current: [String: SidebarRecord] {
    (index.flatMap { zones[$0.zone] } ?? [:]).mapValues(\.record.record)
  }

  func noteSave(_ id: String) { saves.append(id) }
}

/// A Mac's way to a `FakeCloud`: nothing moves until a test calls `syncNow`.
@MainActor
final class FakeTransport: SyncTransport {
  weak var delegate: (any SyncTransportDelegate)?
  let cloud: FakeCloud
  /// What every call fails with, as while offline.
  var problem: SyncProblem?
  /// Fails a replacement once its items are uploaded, before it takes effect.
  var dropsReplacement = false
  /// What happens on this Mac while a replacement uploads, and while changes are
  /// on their way.
  var whileReplacing: () -> Void = {}
  var whileSending: () -> Void = {}
  private(set) var zone: String?
  private var seen = 0
  private var saves: Set<String> = []
  private var removes: Set<String> = []
  private(set) var isRunning = false

  init(_ cloud: FakeCloud) { self.cloud = cloud }

  private func check() throws { if let problem { throw problem } }

  func account() async throws -> String {
    try check()
    return cloud.account
  }

  func index() async throws -> SyncIndex? {
    try check()
    return cloud.index
  }

  func records(in zone: String) async throws -> [SyncRecord] {
    try check()
    seen = cloud.clock
    return cloud.zones[zone, default: [:]].values.map(\.record)
  }

  func replace(_ old: SyncIndex?, with records: [SyncRecord]) async throws -> (SyncIndex, [SyncRecord]) {
    try check()
    let index = SyncIndex(zone: "Sidebar-\(UUID().uuidString)")
    let saved = records.map { record in
      var record = record
      let version = cloud.tick()
      record.tag = Data("\(version)".utf8)
      cloud.zones[index.zone, default: [:]][record.record.id] = .init(record: record, version: version)
      return record
    }
    whileReplacing()
    if dropsReplacement { throw SyncProblem.offline }
    guard cloud.index == old else { throw SyncIndexChanged() }
    if let old { cloud.zones[old.zone] = nil }
    cloud.index = index
    seen = cloud.clock
    return (index, saved)
  }

  func deleteEverything() async throws {
    try check()
    cloud.index = nil
    cloud.zones = [:]
  }

  func start(zone: String, state: Data?) {
    self.zone = zone
    isRunning = true
    if let state { seen = Int(String(decoding: state, as: UTF8.self)) ?? 0 }
  }

  func stop() { isRunning = false }

  func enqueue(save: [String], remove: [String]) {
    saves = Set(save)
    removes = Set(remove)
  }

  func syncNow() async {
    guard isRunning, let zone else { return }
    if let problem {
      delegate?.didMeet(problem)
      return
    }
    delegate?.didMeet(nil)
    guard cloud.index?.zone == zone else {
      delegate?.indexDidChange(cloud.index)
      return
    }
    fetch(zone)
    send(zone)
  }

  private func fetch(_ zone: String) {
    let changed = cloud.zones[zone, default: [:]].values.filter { $0.version > seen }
    let removed = cloud.deletions[zone, default: [:]].filter { $0.value > seen }.map(\.key)
    seen = cloud.clock
    if !changed.isEmpty || !removed.isEmpty {
      delegate?.didFetch(changed: changed.sorted { $0.version < $1.version }.map(\.record), removed: removed.sorted())
    }
    delegate?.didFinishFetching()
    delegate?.stateDidChange(Data("\(seen)".utf8))
  }

  private func send(_ zone: String) {
    var saved: [SyncRecord] = []
    var conflicts: [SyncRecord] = []
    for id in saves.sorted() {
      guard var record = delegate?.recordToSave(id) else { continue }
      if let there = cloud.zones[zone]?[id], there.record.tag != record.tag {
        conflicts.append(there.record)
        continue
      }
      let version = cloud.tick()
      record.tag = Data("\(version)".utf8)
      cloud.zones[zone, default: [:]][id] = .init(record: record, version: version)
      cloud.deletions[zone]?[id] = nil
      cloud.noteSave(id)
      saved.append(record)
    }
    saves = []
    whileSending()
    for id in removes {
      cloud.zones[zone]?[id] = nil
      cloud.deletions[zone, default: [:]][id] = cloud.tick()
    }
    let removed = removes
    removes = []
    if conflicts.isEmpty { seen = cloud.clock }
    if !saved.isEmpty { delegate?.didSave(saved) }
    if !removed.isEmpty { delegate?.didRemove(removed.sorted()) }
    if !conflicts.isEmpty { delegate?.didConflict(conflicts) }
  }
}
