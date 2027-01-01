// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import CloudKit
import Foundation
import Security

/// The user's private iCloud database. CKSyncEngine schedules, batches and
/// retries what Clair sends, and hears iCloud's pushes. Those come late or not at
/// all, so `SyncController` asks too, and then this fetches with a change token of
/// its own: in a trial, an engine that had sent something before it first fetched
/// never told of another Clair's changes again, however often it was asked.
///
/// The zone "Index" has one record, which names the zone with the sidebar in
/// use. Each of that zone's records is one item: what it is, its properties as
/// JSON in an encrypted field, and its page's icon in another. So a new property
/// needs no change to the schema (`resources/cloudkit/schema.ckdb`), which can
/// only be added to.
@MainActor
final class CloudKitTransport: SyncTransport {
  nonisolated static let containerID = "iCloud.com.clairbrowser.clair"
  nonisolated static let indexZone = CKRecordZone.ID(zoneName: "Index")
  nonisolated static let indexID = CKRecord.ID(recordName: "current", zoneID: indexZone)
  nonisolated static let indexType = "SidebarIndex"
  nonisolated static let itemType = "SidebarItem"
  nonisolated static let zonePrefix = "Sidebar-"
  /// How many records go in one request. iCloud takes at most 400, and 2 MB.
  nonisolated static let batchSize = 200

  /// Whether this copy of Clair is signed for iCloud. CloudKit ends a process
  /// that uses it without being, so this comes first.
  static var isSupported: Bool {
    guard let task = SecTaskCreateFromSelf(nil),
      let services = SecTaskCopyValueForEntitlement(
        task, "com.apple.developer.icloud-services" as CFString, nil) as? [String]
    else { return false }
    return services.contains("CloudKit")
  }

  weak var delegate: (any SyncTransportDelegate)?
  private lazy var container = CKContainer(identifier: Self.containerID)
  private var database: CKDatabase { container.privateCloudDatabase }
  private var engine: CKSyncEngine?
  private var bridge: Bridge?
  private var zone: CKRecordZone.ID?
  /// When iCloud took each item this launch saved. A fetch that began before
  /// may still bring the one it replaced.
  private var savedAt: [String: Date] = [:]
  /// What is kept between launches.
  private var saved = Saved()

  private struct Saved: Codable {
    var engine: CKSyncEngine.State.Serialization?
    /// How far into the zone's changes this Mac is, archived.
    var token: Data?
    /// Items whose change came with an error, to ask for again: the token is
    /// past them.
    var failed: Set<String>?
  }

  /// Zones this Mac made or replaced that may still be in iCloud, unused. Only
  /// these are deleted: one this Mac doesn't know may be another's, filled and
  /// about to be used.
  static let leftoversKey = "ClairSyncLeftoverZones"
  /// Those being filled, by replacements under way. Turning sync off and on again
  /// can start one before another has ended.
  private var staging: Set<String> = []
  private var leftovers: [String] {
    get { UserDefaults.standard.stringArray(forKey: Self.leftoversKey) ?? [] }
    set { UserDefaults.standard.set(newValue.isEmpty ? nil : newValue, forKey: Self.leftoversKey) }
  }

  // MARK: Once

  func account() async throws -> String {
    do {
      switch try await container.accountStatus() {
      case .available: break
      case .noAccount: throw SyncProblem.signedOut
      case .restricted: throw SyncProblem.restricted
      case .temporarilyUnavailable: throw SyncProblem.signedOut
      case .couldNotDetermine: throw SyncProblem.failed
      @unknown default: throw SyncProblem.failed
      }
      return try await container.userRecordID().recordName
    } catch {
      throw Self.problem(error)
    }
  }

  func index() async throws -> SyncIndex? {
    try await indexRecord().flatMap(Self.index(from:))
  }

  private func indexRecord() async throws -> CKRecord? {
    do {
      return try await database.record(for: Self.indexID)
    } catch let error as CKError where [.unknownItem, .zoneNotFound, .userDeletedZone].contains(error.code) {
      return nil
    } catch {
      throw Self.problem(error)
    }
  }

  func records(in zone: String) async throws -> [SyncRecord] {
    do {
      var records: [SyncRecord] = []
      var token: CKServerChangeToken?
      while true {
        let page = try await database.recordZoneChanges(
          inZoneWith: CKRecordZone.ID(zoneName: zone), since: token)
        for result in page.modificationResultsByID.values {
          if let record = Self.item(from: try result.get().record) { records.append(record) }
        }
        token = page.changeToken
        if !page.moreComing { return records }
      }
    } catch {
      throw Self.problem(error)
    }
  }

  func replace(_ old: SyncIndex?, with records: [SyncRecord]) async throws -> (SyncIndex, [SyncRecord]) {
    let index = SyncIndex(zone: Self.zonePrefix + UUID().uuidString)
    let zone = CKRecordZone.ID(zoneName: index.zone)
    leftovers += [index.zone]
    staging.insert(index.zone)
    defer { staging.remove(index.zone) }
    do {
      _ = try await database.modifyRecordZones(
        saving: [CKRecordZone(zoneID: Self.indexZone), CKRecordZone(zoneID: zone)], deleting: [])
      var saved: [SyncRecord] = []
      for start in stride(from: 0, to: records.count, by: Self.batchSize) {
        let batch = records[start..<min(start + Self.batchSize, records.count)]
        // New to this zone, whatever tag each had in another.
        let new = batch.map { Self.record(from: SyncRecord(record: $0.record, icon: $0.icon), in: zone) }
        for result in try await database.modifyRecords(saving: new, deleting: [], atomically: true).saveResults.values {
          if let record = Self.item(from: try result.get()) { saved.append(record) }
        }
      }
      // Takes effect with this one save, unless another Mac's did meanwhile.
      let current = try await indexRecord()
      guard current.flatMap(Self.index(from:)) == old else { throw SyncIndexChanged() }
      let record = current ?? CKRecord(recordType: Self.indexType, recordID: Self.indexID)
      record["zone"] = index.zone
      record["version"] = index.version
      do {
        _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
          .saveResults[Self.indexID]?.get()
      } catch let error as CKError where error.code == .serverRecordChanged {
        throw SyncIndexChanged()
      }
      if let old { leftovers += [old.zone] }
      staging.remove(index.zone)
      await deleteLeftovers()
      return (index, saved)
    } catch {
      staging.remove(index.zone)
      await deleteLeftovers()
      throw error is SyncIndexChanged ? error : Self.problem(error)
    }
  }

  func deleteEverything() async throws {
    do {
      // The index first: without it, the other Macs turn sync off, and don't
      // take an emptied zone for a sidebar.
      try await deleteZones { $0 == Self.indexZone }
      try await deleteZones { _ in true }
    } catch {
      throw Self.problem(error)
    }
  }

  /// Deletes the leftovers, except the zone in use: an answer that got lost may
  /// have been that a replacement took effect. What can't be deleted now is
  /// tried again with the next replacement.
  private func deleteLeftovers() async {
    do {
      let current = try await index()?.zone
      let unused = Self.unused(leftovers, current: current, staging: staging)
      if !unused.isEmpty { try await deleteZones { unused.contains($0.zoneName) } }
      leftovers.removeAll { unused.contains($0) || $0 == current }
    } catch {
      NativeLayer.logger.error("iCloud sync: an unused zone wasn't deleted: \(error, privacy: .public)")
    }
  }

  /// The leftovers that can go: neither in use nor being filled.
  nonisolated static func unused(_ leftovers: [String], current: String?, staging: Set<String>) -> Set<String> {
    Set(leftovers).subtracting(staging).filter { $0 != current }
  }

  /// Deletes Clair's zones that `matches` names.
  private func deleteZones(where matches: (CKRecordZone.ID) -> Bool) async throws {
    let zones = try await database.allRecordZones().map(\.zoneID).filter {
      ($0 == Self.indexZone || $0.zoneName.hasPrefix(Self.zonePrefix)) && matches($0)
    }
    guard !zones.isEmpty else { return }
    for result in try await database.modifyRecordZones(saving: [], deleting: zones).deleteResults.values {
      try result.get()
    }
  }

  // MARK: Going on

  func start(zone: String, state: Data?) {
    stop()
    self.zone = CKRecordZone.ID(zoneName: zone)
    let bridge = Bridge(self)
    self.bridge = bridge
    saved = state.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    engine = CKSyncEngine(.init(database: database, stateSerialization: saved.engine, delegate: bridge))
  }

  func stop() {
    bridge?.transport = nil
    bridge = nil
    let engine = engine
    self.engine = nil
    zone = nil
    if let engine { Task { await engine.cancelOperations() } }
  }

  func enqueue(save: [String], remove: [String]) {
    guard let engine, let zone, !(save.isEmpty && remove.isEmpty) else { return }
    let id = { CKRecord.ID(recordName: $0, zoneID: zone) }
    engine.state.add(pendingRecordZoneChanges: save.map { .saveRecord(id($0)) } + remove.map { .deleteRecord(id($0)) })
  }

  func syncNow() async {
    guard let engine else { return }
    let waiting = engine.state.pendingRecordZoneChanges.count
    NativeLayer.logger.info("iCloud sync: asking, with \(waiting) changes waiting")
    do {
      // Each time: another Mac may have replaced the sidebar and not been able to
      // delete this zone, which then looks as if nothing changed.
      try await checkIndex()
      guard engine === self.engine else { return }
      try await fetchZone()
      guard engine === self.engine else { return }
      // With an item that can't be fetched, not everything has come. What is here
      // goes up all the same.
      if saved.failed == nil { delegate?.didFinishFetching() }
      try await engine.sendChanges()
      if engine === self.engine { delegate?.didMeet(nil) }
    } catch {
      if engine === self.engine { await meet(error) }
    }
  }

  private func isCurrent(_ record: CKRecord) -> Bool {
    (record.modificationDate ?? .distantFuture) >= savedAt[record.recordID.recordName] ?? .distantPast
  }

  private func saveState() {
    if let state = try? JSONEncoder().encode(saved) { delegate?.stateDidChange(state) }
  }

  /// Everything in the zone since the last time.
  private func fetchZone() async throws {
    guard let zone else { return }
    var token = saved.token.flatMap {
      try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
    }
    while true {
      let page: (
        modificationResultsByID: [CKRecord.ID: Result<CKDatabase.RecordZoneChange.Modification, any Error>],
        deletions: [CKDatabase.RecordZoneChange.Deletion], changeToken: CKServerChangeToken, moreComing: Bool
      )
      do {
        page = try await database.recordZoneChanges(inZoneWith: zone, since: token)
      } catch let error as CKError where error.code == .changeTokenExpired && token != nil {
        token = nil
        continue
      } catch let error as CKError where [.zoneNotFound, .userDeletedZone].contains(error.code) {
        try await checkIndex()
        // Still the one in use: nothing was fetched.
        if zone == self.zone { throw error }
        return
      }
      guard zone == self.zone else { return }
      var failed = saved.failed ?? []
      var records: [CKRecord] = []
      for (id, result) in page.modificationResultsByID {
        switch result {
        case .success(let modification):
          records.append(modification.record)
          failed.remove(id.recordName)
        case .failure: failed.insert(id.recordName)
        }
      }
      failed.subtract(page.deletions.map(\.recordID.recordName))
      let changed = records.filter(isCurrent).compactMap(Self.item(from:))
      let removed = page.deletions.map(\.recordID.recordName)
      NativeLayer.logger.info("iCloud sync: found \(changed.count) records, \(removed.count) deleted")
      if !changed.isEmpty || !removed.isEmpty { delegate?.didFetch(changed: changed, removed: removed) }
      token = page.changeToken
      // Only once the delegate has them.
      saved.token = try? NSKeyedArchiver.archivedData(withRootObject: page.changeToken, requiringSecureCoding: true)
      saved.failed = failed.isEmpty ? nil : failed
      saveState()
      if !page.moreComing { break }
    }
    try await fetchFailed(in: zone)
  }

  /// Asks again for everything that came with an error before. One that goes on
  /// failing holds up no other change.
  private func fetchFailed(in zone: CKRecordZone.ID) async throws {
    let failed = (saved.failed ?? []).sorted()
    for start in stride(from: 0, to: failed.count, by: Self.batchSize) {
      let ids = failed[start..<min(start + Self.batchSize, failed.count)].map { CKRecord.ID(recordName: $0, zoneID: zone) }
      let results = try await database.records(for: ids)
      guard zone == self.zone else { return }
      var left = saved.failed ?? []
      var records: [CKRecord] = []
      for (id, result) in results {
        switch result {
        case .success(let record):
          records.append(record)
          left.remove(id.recordName)
        case .failure(let error as CKError) where error.code == .unknownItem: left.remove(id.recordName)
        case .failure(let error):
          NativeLayer.logger.error("iCloud sync: an item can't be fetched: \(error, privacy: .public)")
        }
      }
      let changed = records.filter(isCurrent).compactMap(Self.item(from:))
      if !changed.isEmpty { delegate?.didFetch(changed: changed, removed: []) }
      saved.failed = left.isEmpty ? nil : left
      saveState()
    }
  }

  /// Tells whether another sidebar is in use now, or none. A change to the index
  /// comes as any other does, but one that came while this Mac didn't listen, or
  /// with its zone gone, may not.
  private func checkIndex() async throws {
    let engine = engine
    let index = try await index()
    if engine === self.engine { delegate?.indexDidChange(index) }
  }

  /// Says what is wrong, unless it's only some of the records, whose errors
  /// come with the event that sent them.
  private func meet(_ error: any Error) async {
    if let error = error as? CKError, error.code == .partialFailure || error.code == .operationCancelled { return }
    delegate?.didMeet(Self.problem(error))
  }

  // MARK: CKSyncEngine's events

  fileprivate func handle(_ event: CKSyncEngine.Event) async {
    log(event)
    switch event {
    case .stateUpdate(let update):
      saved.engine = update.stateSerialization
      saveState()
    case .accountChange(let change):
      if case .signIn = change.changeType { return }
      delegate?.accountDidChange()
    case .fetchedDatabaseChanges(let changes):
      for deletion in changes.deletions {
        if deletion.zoneID == zone, deletion.reason == .encryptedDataReset {
          delegate?.encryptedDataWasReset()
          return
        }
        if deletion.zoneID == Self.indexZone { delegate?.indexDidChange(nil) }
      }
    case .fetchedRecordZoneChanges(let changes):
      let index = changes.modifications.map(\.record).first { $0.recordID == Self.indexID }
      if let index = index.flatMap(Self.index(from:)) { delegate?.indexDidChange(index) }
      if changes.deletions.contains(where: { $0.recordID == Self.indexID }) { delegate?.indexDidChange(nil) }
      let changed = changes.modifications.map(\.record).filter { $0.recordID.zoneID == zone && isCurrent($0) }
      let removed = changes.deletions.map(\.recordID).filter { $0.zoneID == zone }.map(\.recordName)
      if !changed.isEmpty || !removed.isEmpty {
        delegate?.didFetch(changed: changed.compactMap(Self.item(from:)), removed: removed)
      }
    case .sentRecordZoneChanges(let sent):
      await handle(sent)
    // A fetch that failed ends too, so what says that everything came is
    // `syncNow`'s.
    case .sentDatabaseChanges, .didFetchChanges, .willFetchChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges,
      .willSendChanges, .didSendChanges:
      break
    @unknown default:
      break
    }
  }

  /// What goes and comes, by number: names and addresses are the user's own.
  private func log(_ event: CKSyncEngine.Event) {
    let text: String
    switch event {
    case .fetchedDatabaseChanges(let changes):
      text = "fetched \(changes.modifications.count) zones, \(changes.deletions.count) deleted"
    case .fetchedRecordZoneChanges(let changes):
      text = "fetched \(changes.modifications.count) records, \(changes.deletions.count) deleted"
    case .sentRecordZoneChanges(let sent):
      let errors = sent.failedRecordSaves.map(\.error.code.rawValue) + sent.failedRecordDeletes.values.map(\.code.rawValue)
      text = "sent \(sent.savedRecords.count) records, \(sent.deletedRecordIDs.count) deletions, errors \(errors)"
    default: return
    }
    NativeLayer.logger.info("iCloud sync: \(text, privacy: .public)")
  }

  private func handle(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) async {
    for record in sent.savedRecords { savedAt[record.recordID.recordName] = record.modificationDate }
    let saved = sent.savedRecords.compactMap(Self.item(from:))
    if !saved.isEmpty { delegate?.didSave(saved) }
    let removed = sent.deletedRecordIDs.map(\.recordName)
    if !removed.isEmpty { delegate?.didRemove(removed) }
    var conflicts: [SyncRecord] = []
    var gone: [String] = []
    for failure in sent.failedRecordSaves {
      switch failure.error.code {
      case .serverRecordChanged:
        if let record = failure.error.serverRecord.flatMap(Self.item(from:)) { conflicts.append(record) }
      case .unknownItem:
        gone.append(failure.record.recordID.recordName)
      case .zoneNotFound, .userDeletedZone:
        // Replaced or deleted, which the index tells apart.
        do { try await checkIndex() } catch { await meet(error) }
        return
      default:
        delegate?.didMeet(Self.problem(failure.error))
      }
    }
    // One deleted already is as good as deleted.
    let missing = sent.failedRecordDeletes.filter { $0.value.code == .unknownItem }.map(\.key.recordName)
    if !missing.isEmpty { delegate?.didRemove(missing) }
    if !conflicts.isEmpty { delegate?.didConflict(conflicts) }
    if !gone.isEmpty { delegate?.didFetch(changed: [], removed: gone) }
  }

  fileprivate func nextBatch(_ context: CKSyncEngine.SendChangesContext) async -> CKSyncEngine.RecordZoneChangeBatch? {
    guard let engine, let zone else { return nil }
    let pending = engine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
    var records: [CKRecord.ID: CKRecord] = [:]
    var stale: [CKSyncEngine.PendingRecordZoneChange] = []
    for change in pending.prefix(Self.batchSize) {
      guard case .saveRecord(let id) = change else { continue }
      if id.zoneID == zone, let record = delegate?.recordToSave(id.recordName) {
        records[id] = Self.record(from: record, in: zone)
      } else {
        stale.append(change)
      }
    }
    // Sent already, or another zone's.
    engine.state.remove(pendingRecordZoneChanges: stale)
    NativeLayer.logger.info("iCloud sync: sending \(records.count) of \(pending.count) changes, \(stale.count) are stale")
    let changes = pending.prefix(Self.batchSize).filter { !stale.contains($0) }
    return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: Array(changes)) { [records] in records[$0] }
  }

  // MARK: Records

  nonisolated static func index(from record: CKRecord) -> SyncIndex? {
    guard let zone = record["zone"] as? String else { return nil }
    return SyncIndex(zone: zone, version: record["version"] as? Int ?? 1)
  }

  nonisolated static func item(from record: CKRecord) -> SyncRecord? {
    guard record.recordType == itemType, let payload = record.encryptedValues["payload"] as? Data,
      let item = try? JSONDecoder().decode(SidebarRecord.self, from: payload), item.id == record.recordID.recordName
    else { return nil }
    let coder = NSKeyedArchiver(requiringSecureCoding: true)
    record.encodeSystemFields(with: coder)
    coder.finishEncoding()
    return SyncRecord(record: item, icon: record.encryptedValues["icon"] as? Data, tag: coder.encodedData)
  }

  nonisolated static func record(from item: SyncRecord, in zone: CKRecordZone.ID) -> CKRecord {
    let id = CKRecord.ID(recordName: item.record.id, zoneID: zone)
    let known = item.tag.flatMap { tag -> CKRecord? in
      guard let coder = try? NSKeyedUnarchiver(forReadingFrom: tag) else { return nil }
      coder.requiresSecureCoding = true
      defer { coder.finishDecoding() }
      return CKRecord(coder: coder)
    }
    let record = known?.recordID == id ? known! : CKRecord(recordType: itemType, recordID: id)
    record["kind"] = item.record.kind.rawValue
    record.encryptedValues["payload"] = try? JSONEncoder().encode(item.record)
    // Without one, the icon iCloud has stays.
    if let icon = item.icon { record.encryptedValues["icon"] = icon }
    return record
  }

  nonisolated static func problem(_ error: any Error) -> SyncProblem {
    if let problem = error as? SyncProblem { return problem }
    guard let error = error as? CKError else { return .failed }
    switch error.code {
    case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy: return .offline
    case .notAuthenticated, .accountTemporarilyUnavailable: return .signedOut
    case .managedAccountRestricted, .permissionFailure: return .restricted
    case .quotaExceeded: return .storageFull
    case .partialFailure:
      let problems = (error.partialErrorsByItemID ?? [:]).values.map(problem)
      return problems.first { $0 != .failed } ?? .failed
    default: return .failed
    }
  }
}

/// What CKSyncEngine holds on to: it calls from its own tasks.
private final class Bridge: CKSyncEngineDelegate {
  @MainActor weak var transport: CloudKitTransport?

  @MainActor init(_ transport: CloudKitTransport) { self.transport = transport }

  nonisolated func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
    await transport?.handle(event)
  }

  nonisolated func nextRecordZoneChangeBatch(
    _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
  ) async -> CKSyncEngine.RecordZoneChangeBatch? {
    await transport?.nextBatch(context)
  }
}
