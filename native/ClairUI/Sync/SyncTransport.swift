// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// Which zone in iCloud has the sidebar in use. Replacing the sidebar fills
/// another zone and then changes this, so other Macs see all of it or nothing.
nonisolated struct SyncIndex: Codable, Equatable, Sendable {
  var zone: String
  /// `SidebarRecord.version` of what is in it.
  var version = SidebarRecord.version
}

/// An item as it goes to iCloud and comes from it.
nonisolated struct SyncRecord: Equatable, Sendable {
  var record: SidebarRecord
  /// The page's icon, as PNG data.
  var icon: Data?
  /// What iCloud needs to take a change to it.
  var tag: Data?
}

/// What keeps sync from going on, for the status line.
nonisolated enum SyncProblem: Error, Equatable, Sendable {
  /// This copy of Clair isn't signed for iCloud.
  case unsupported
  case signedOut
  /// iCloud is turned off for Clair, by the user or by an organization.
  case restricted
  case offline
  case storageFull
  /// A newer Clair wrote what is in iCloud.
  case needsUpdate
  /// iCloud answered with something else, which goes to the log.
  case failed
}

/// What the transport tells. Every call is made on the main actor.
@MainActor
protocol SyncTransportDelegate: AnyObject {
  /// The item to save, as it should be now, or nil when there's nothing to save
  /// any more.
  func recordToSave(_ id: String) -> SyncRecord?
  func didSave(_ records: [SyncRecord])
  /// iCloud has these as another Mac left them, and took no change to them.
  func didConflict(_ records: [SyncRecord])
  /// iCloud no longer has these, removed from here.
  func didRemove(_ ids: [String])
  func didFetch(changed: [SyncRecord], removed: [String])
  /// Everything there was to fetch has come.
  func didFinishFetching()
  /// The sidebar in iCloud was replaced, or deleted (nil).
  func indexDidChange(_ index: SyncIndex?)
  /// The transport's own state, to give it at the next start.
  func stateDidChange(_ state: Data)
  func accountDidChange()
  /// The user reset the keys of what they have encrypted in iCloud, which can't
  /// be read any more.
  func encryptedDataWasReset()
  /// Nil once it goes on.
  func didMeet(_ problem: SyncProblem?)
}

/// iCloud, or what stands for it in a test. It keeps one sidebar in one zone in
/// step with what the delegate wants, in its own time.
@MainActor
protocol SyncTransport: AnyObject {
  var delegate: (any SyncTransportDelegate)? { get set }

  /// The account's name for itself, which changes with the account. Throws a
  /// `SyncProblem`.
  func account() async throws -> String
  /// What is in iCloud, or nil for nothing.
  func index() async throws -> SyncIndex?
  /// Everything in `zone`.
  func records(in zone: String) async throws -> [SyncRecord]
  /// Makes a new zone with `records` and then makes it the one in use, unless
  /// the index is no longer `old`: then it throws `SyncIndexChanged`. Returns
  /// what iCloud has taken, each with its tag.
  func replace(_ old: SyncIndex?, with records: [SyncRecord]) async throws -> (SyncIndex, [SyncRecord])
  /// Deletes everything of Clair's.
  func deleteEverything() async throws

  /// Keeps `zone` in step from now on, from where `state` left off.
  func start(zone: String, state: Data?)
  func stop()
  /// The delegate has something to save or to remove.
  func enqueue(save: [String], remove: [String])
  /// Asks for what is new now, and sends what waits.
  func syncNow() async
}

/// Another Mac uploaded a sidebar meanwhile.
nonisolated struct SyncIndexChanged: Error {}
