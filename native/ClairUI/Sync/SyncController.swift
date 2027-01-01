// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation

/// Keeps the sidebar the same on every Mac (`icloud-sync`): turns sync on and
/// off, gives what changes here to the transport and what comes from it to the
/// engine. What each change means is `SyncState`'s.
@MainActor
@Observable
final class SyncController: NSObject {
  enum Status: Equatable {
    case off
    /// Looking in iCloud, or waiting for the user's answer.
    case turningOn
    case syncing
    case upToDate
    case problem(SyncProblem)
  }

  /// What the card says while sync is off, when something turned it off or kept
  /// it from being turned on.
  enum Notice: Equatable {
    case problem(SyncProblem)
    case accountChanged
    case deletedElsewhere
    case noBackup
  }

  /// The user's answer when iCloud has a sidebar already.
  enum Choice: Equatable {
    case useCloud
    case replaceCloud
    case cancel
  }

  static let preferenceKey = "ClairSyncsWithICloud"
  /// How often iCloud is asked for changes while Clair is the active app, and
  /// while it isn't.
  static let activeInterval: Duration = .seconds(60)
  static let backgroundInterval: Duration = .seconds(300)
  /// How long the sidebar is left to change before it's read.
  static let pause: Duration = .seconds(1)
  /// How lately iCloud must have been heard for idle tabs to close.
  static let freshness: TimeInterval = 3600

  private(set) var isOn = false
  private(set) var status: Status = .off
  private(set) var notice: Notice?
  /// Whether iCloud can be used at all by this copy of Clair.
  let isSupported: Bool

  @ObservationIgnored private let host: any ClairHost
  @ObservationIgnored private let transport: any SyncTransport
  @ObservationIgnored private let backups: SidebarBackups
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let store: SyncStateStore
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private(set) var state = SyncState()
  /// Asks the user which sidebar to use.
  @ObservationIgnored var ask: () async -> Choice = { .cancel }
  /// Makes sure a regular window is open, which bringing tabs back needs.
  @ObservationIgnored var openWindow: () async -> Bool = { true }
  @ObservationIgnored var hasWindow: () -> Bool = { true }
  /// Another sidebar is in use in iCloud, and waits for a window here.
  @ObservationIgnored private var nextIndex: SyncIndex?

  @ObservationIgnored private var lookTask: Task<Void, Never>?
  @ObservationIgnored private var timer: Task<Void, Never>?
  /// Runs one after another: taking a sidebar whole, which waits in between.
  @ObservationIgnored private var replacing: Task<Void, Never>?
  /// Set while a whole sidebar takes another's place, here or in iCloud: what is
  /// missing meanwhile isn't to come back.
  @ObservationIgnored private var isReplacing = false
  @ObservationIgnored private var lastHeard: Date?
  /// Whether everything in iCloud has come at least once since the launch.
  @ObservationIgnored private var hasHeard = false
  @ObservationIgnored private var observers: [any NSObjectProtocol] = []

  init(
    host: any ClairHost, transport: any SyncTransport, backups: SidebarBackups, isSupported: Bool = true,
    defaults: UserDefaults = .standard, store: SyncStateStore = SyncStateStore(), now: @escaping () -> Date = Date.init
  ) {
    self.host = host
    self.transport = transport
    self.backups = backups
    self.isSupported = isSupported
    self.defaults = defaults
    self.store = store
    self.now = now
    super.init()
    transport.delegate = self
    backups.isSyncing = { [weak self] in self?.isOn ?? false }
    backups.willRestore = { [weak self] in self?.pauseForRestore() }
    backups.onRestore = { [weak self] in self?.replaceCloudAfterRestore() }
  }

  // MARK: Launch

  /// Goes on with sync where the last launch left it.
  func start() async {
    host.addObserver(self)
    guard isSupported, defaults.bool(forKey: Self.preferenceKey) else { return }
    // Before the engine's first sweep: another Mac may have used the tabs.
    host.holdsAutomaticClosing = true
    guard let saved = await store.load(), let zone = saved.zone else {
      // Without it, what this Mac changed can't be told from what others did.
      // The sidebar in iCloud is the whole one.
      await resumeWithoutState()
      return
    }
    state = saved
    isOn = true
    status = .syncing
    // With a restored sidebar still to go up, the zone isn't this one's.
    run(zone: zone, listens: !saved.replacesCloud)
    await checkAccount()
  }

  /// The file with the state is gone: everything in iCloud is taken, and what
  /// only this Mac has is new.
  private func resumeWithoutState() async {
    do {
      let account = try await transport.account()
      guard let index = try await transport.index() else {
        turnOff(.deletedElsewhere)
        return
      }
      guard let snapshot = read() else { return }
      state = SyncState()
      state.account = account
      state.zone = index.zone
      state.look(at: snapshot, now: now())
      isOn = true
      run(zone: index.zone)
    } catch {
      meet(error)
    }
  }

  private func run(zone: String, listens: Bool = true) {
    host.keepsSidebarRemovals = true
    hasHeard = false
    if listens {
      transport.start(zone: zone, state: state.engine)
      transport.enqueue(save: state.unsaved, remove: state.unremoved)
    }
    observeTheMac()
    timer?.cancel()
    timer = Task { [weak self] in
      while !Task.isCancelled {
        await self?.syncNow()
        try? await Task.sleep(for: NSApp?.isActive == true ? Self.activeInterval : Self.backgroundInterval)
      }
    }
    scheduleLook()
  }

  private func observeTheMac() {
    guard observers.isEmpty else { return }
    let sync: @Sendable (Notification) -> Void = { [weak self] _ in
      Task { @MainActor in await self?.syncNow() }
    }
    observers = [
      NotificationCenter.default.addObserver(
        forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: sync),
      NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: sync),
    ]
  }

  /// Asks iCloud for what is new, and sends what waits.
  func syncNow() async {
    guard isOn, !isReplacing else { return }
    if state.replacesCloud {
      replaceCloudAfterRestore()
      return
    }
    if let nextIndex, hasWindow() {
      self.nextIndex = nil
      indexDidChange(nextIndex)
      return
    }
    updateHold()
    look()
    // All of it again, whatever became of what was handed over before.
    transport.enqueue(save: state.unsaved, remove: state.unremoved)
    await transport.syncNow()
  }

  // MARK: Turning it on and off

  func turnOn() async {
    guard !isOn, status != .turningOn else { return }
    guard isSupported else {
      notice = .problem(.unsupported)
      return
    }
    status = .turningOn
    notice = nil
    defer { if !isOn { status = .off } }
    do {
      let account = try await transport.account()
      if let index = try await transport.index() {
        guard index.version <= SidebarRecord.version else { throw SyncProblem.needsUpdate }
        switch await ask() {
        case .cancel: return
        case .useCloud:
          guard await openWindow() else { throw SidebarBackups.RestoreError.noBackup }
          try await takeCloud(index, account: account)
        case .replaceCloud:
          guard await openWindow() else { throw SyncProblem.failed }
          try await upload(replacing: index, account: account)
        }
      } else {
        guard await openWindow() else { throw SyncProblem.failed }
        try await upload(replacing: nil, account: account)
      }
    } catch is SyncIndexChanged {
      // Another Mac turned it on meanwhile, and there is a question now.
      status = .off
      await turnOn()
    } catch {
      meet(error)
    }
  }

  /// Stops here. iCloud and the other Macs stay as they are.
  func turnOff() { turnOff(nil) }

  private func turnOff(_ notice: Notice?) {
    isOn = false
    status = .off
    self.notice = notice
    defaults.set(false, forKey: Self.preferenceKey)
    timer?.cancel()
    timer = nil
    lookTask?.cancel()
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    observers = []
    nextIndex = nil
    transport.stop()
    host.keepsSidebarRemovals = false
    host.holdsAutomaticClosing = false
    state = SyncState()
    store.delete()
  }

  /// Deletes what is in iCloud. Every Mac keeps its sidebar.
  func deleteFromCloud() async {
    guard isOn else { return }
    do {
      try await transport.deleteEverything()
      turnOff(nil)
    } catch {
      meet(error)
    }
  }

  // MARK: A whole sidebar

  /// Uploads this Mac's sidebar, in place of `index`'s if there is one.
  private func upload(replacing index: SyncIndex?, account: String) async throws {
    guard await host.bringBackTabs(), let snapshot = read(), snapshot.unread.isEmpty else { throw SyncProblem.failed }
    var uploaded = SyncState()
    uploaded.startUploading(snapshot, now: now())
    // From now on, so that nothing closed during the upload is missed.
    host.keepsSidebarRemovals = true
    let records = uploaded.unsaved.compactMap { id in
      uploaded.items[id]?.wanted.map { SyncRecord(record: $0, icon: icon(of: $0)) }
    }
    do {
      let (new, saved) = try await transport.replace(index, with: records)
      for record in saved {
        uploaded.saved(record.record, tag: record.tag, iconKey: snapshot.local[record.record.id]?.iconKey)
      }
      uploaded.account = account
      uploaded.zone = new.zone
    } catch {
      if !isOn { host.keepsSidebarRemovals = false }
      throw error
    }
    begin(uploaded)
  }

  /// Puts iCloud's sidebar in the place of this Mac's, backed up first.
  private func takeCloud(_ index: SyncIndex, account: String) async throws {
    guard index.version <= SidebarRecord.version else { throw SyncProblem.needsUpdate }
    let records = try await transport.records(in: index.zone)
    try await backups.backUp(because: .beforeSync)
    var taken = SyncState()
    taken.account = account
    taken.zone = index.zone
    for record in records { taken.receive(record.record, tag: record.tag) }
    taken.finishReceiving()
    await prepareProfiles(taken.live(.profile))
    guard let before = read() else { throw SyncProblem.failed }
    let (put, _) = taken.change(isComplete: true)
    let icons = Dictionary(records.map { ($0.record.id, $0.icon) }, uniquingKeysWith: { $1 })
    var change = SidebarChange(force: true)
    change.put = put.filter(\.isInSidebar).map { .init(record: $0, icon: icons[$0.id] ?? nil) }
    let kept = Set(change.put.map(\.record.id))
    change.remove = before.records.values.filter { $0.isInSidebar && !kept.contains($0.id) }.map(\.id).sorted()
    host.keepsSidebarRemovals = true
    applySettings(put)
    var result = host.apply(change)
    if !result.waiting.isEmpty, await host.bringBackTabs() {
      let waiting = Set(result.waiting)
      result = host.apply(SidebarChange(put: change.put.filter { waiting.contains($0.record.id) }, force: true))
    }
    guard let after = read() else { throw SyncProblem.failed }
    taken.applied(put: put.map(\.id), removed: [], result: result, snapshot: after)
    begin(taken)
  }

  private func begin(_ new: SyncState) {
    state = new
    store.save(new)
    isOn = true
    notice = nil
    status = .syncing
    defaults.set(true, forKey: Self.preferenceKey)
    heard()
    isReplacing = false
    run(zone: new.zone!)
  }

  /// A backup is about to take the sidebar's place.
  private func pauseForRestore() {
    guard isOn else { return }
    lookTask?.cancel()
    transport.stop()
    state.replacesCloud = true
    store.save(state)
  }

  /// A backup was restored here, so it's every Mac's sidebar now: once iCloud
  /// can be reached, after a relaunch too.
  private func replaceCloudAfterRestore() {
    guard isOn, let account = state.account else { return }
    queue { [self] in
      guard isOn, state.replacesCloud else { return }
      isReplacing = true
      defer { isReplacing = false }
      do {
        try await upload(replacing: try await transport.index(), account: account)
      } catch {
        meet(error)
      }
    }
  }

  private func queue(_ work: @escaping @MainActor () async -> Void) {
    let previous = replacing
    replacing = Task {
      await previous?.value
      await work()
    }
  }

  /// Waits for what is queued, for the tests.
  func settle() async { await replacing?.value }

  // MARK: Profiles and settings

  /// Gives each profile in iCloud one here, with its ID and its name.
  private func prepareProfiles(_ records: [SidebarRecord]) async {
    guard let snapshot = read() else { return }
    let locals = SyncProfiles.locals(in: snapshot)
    let matches = SyncProfiles.match(records, to: locals)
    for record in records {
      var directory = matches[record.id]
      if directory == nil { directory = await host.createProfile(named: record.name) }
      guard let directory else { continue }
      _ = host.setRecordID(record.id, forProfile: directory)
      if locals.first(where: { $0.directory == directory })?.name != record.name {
        host.renameProfile(directory, to: record.name)
      }
    }
  }

  private func applySettings(_ records: [SidebarRecord]) {
    guard let hours = records.first(where: { $0.kind == .settings })?["closesUnpinnedTabsAfterHours"]?.number else {
      return
    }
    defaults.set(TabAutoClosePreference.choice(for: Int(hours)), forKey: TabAutoClosePreference.key)
  }

  /// The sidebar now, with Clair's own synced settings.
  private func read() -> SidebarSnapshot? {
    guard var snapshot = host.sidebarSnapshot else { return nil }
    snapshot.records[SyncState.settingsID] = SidebarRecord(
      id: SyncState.settingsID, kind: .settings,
      fields: ["closesUnpinnedTabsAfterHours": .number(Double(TabAutoClosePreference.hours(in: defaults)))])
    return snapshot
  }

  private func icon(of record: SidebarRecord) -> Data? {
    record.kind == .pin || record.kind == .tab ? host.pageIcon(ofSidebarItem: record.id) : nil
  }

  // MARK: Changes

  /// Reads the sidebar after a pause, or at `date`.
  private func scheduleLook(after delay: Duration = SyncController.pause) {
    lookTask?.cancel()
    lookTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled else { return }
      self?.look()
    }
  }

  /// Takes in what changed here, and gives the engine what changed elsewhere.
  func look() {
    guard isOn, !isReplacing, !state.replacesCloud, status != .turningOn, let snapshot = read() else { return }
    let removals = host.sidebarRemovals
    let before = state
    let next = state.look(at: snapshot, removals: removals, now: now())
    applyIncoming()
    if state != before {
      // Before the engine forgets what the user removed.
      store.save(state)
      transport.enqueue(save: state.unsaved, remove: state.unremoved)
    }
    if !removals.isEmpty { host.forgetSidebarRemovals(removals) }
    if state.items.values.contains(where: \.isLeaving) {
      // Until the user is done with it.
      scheduleLook(after: .seconds(2))
    } else if let next {
      scheduleLook(after: .seconds(max(next.timeIntervalSince(now()), 0.1)))
    }
    updateStatus()
  }

  private func applyIncoming() {
    let (put, remove) = state.change(isComplete: hasHeard)
    guard !put.isEmpty || !remove.isEmpty else { return }
    applySettings(put)
    let profiles = put.filter { $0.kind == .profile }
    if let snapshot = read(), profiles.contains(where: { snapshot.records[$0.id]?.name != $0.name }) {
      // It takes a moment, and the sidebar is looked at again then.
      queue { [self] in
        await prepareProfiles(profiles)
        look()
      }
    }
    var change = SidebarChange()
    change.put = put.filter(\.isInSidebar).map { .init(record: $0, icon: incomingIcons.removeValue(forKey: $0.id)) }
    change.remove = remove
    let result = change.isEmpty ? SidebarChange.Result() : host.apply(change)
    NativeLayer.logger.info(
      "iCloud sync: put \(put.count) items and removed \(remove.count); \(result.kept.count) are in use and \(result.waiting.count) wait")
    guard let snapshot = read() else { return }
    let done = put.filter { $0.kind != .profile || snapshot.records[$0.id]?.name == $0.name }
    state.applied(put: done.map(\.id), removed: remove, result: result, snapshot: snapshot)
  }

  /// The icons of items that have come and not been applied.
  @ObservationIgnored private var incomingIcons: [String: Data] = [:]

  // MARK: Status

  private func heard() {
    lastHeard = now()
    hasHeard = true
    updateHold()
  }

  /// Idle tabs close only while it's known whether another Mac used them.
  private func updateHold() {
    host.holdsAutomaticClosing = isOn && now().timeIntervalSince(lastHeard ?? .distantPast) > Self.freshness
  }

  private func updateStatus() {
    guard isOn else { return }
    if case .problem = status { return }
    status = state.hasUnsent || !hasHeard ? .syncing : .upToDate
  }

  private func meet(_ error: any Error) {
    let notice: Notice =
      switch error {
      case let problem as SyncProblem: .problem(problem)
      case is SidebarBackups.RestoreError: .noBackup
      default: .problem(.failed)
      }
    NativeLayer.logger.error("iCloud sync: \(error, privacy: .public)")
    if isOn, case .problem(let problem) = notice {
      status = .problem(problem)
    } else {
      self.notice = notice
    }
  }

  private func checkAccount() async {
    do {
      let account = try await transport.account()
      guard isOn else { return }
      if let known = state.account, known != account {
        turnOff(.accountChanged)
      } else if status == .problem(.signedOut) {
        status = .syncing
        await syncNow()
      }
    } catch {
      meet(error)
    }
  }
}

extension SidebarRecord {
  /// Whether the engine's sidebar calls take it, unlike a profile or settings.
  nonisolated var isInSidebar: Bool { kind != .profile && kind != .settings }
}

// MARK: - The engine

extension SyncController: ClairSpacesObserver {
  func sidebarRecordsDidChange() {
    if isOn { scheduleLook() }
  }

  func spacesDidChange(_ spaces: [any ClairSpace]) {}
  func tabsDidChange(_ tabs: [any ClairTab], inSpace spaceID: SpaceID) {}
  func tabDidChange(_ tab: any ClairTab) {}
  func tabDidRequestProtectedMedia(_ tab: any ClairTab) {}
  func profilesDidChange(_ profiles: [any ClairProfile]) {}
  func contentBlockingDidChange() {}
  func pinnedItemsDidChange(_ items: [any ClairPinnedItem], inSpace spaceID: SpaceID) {}
  func favoritesDidChange(_ favorites: [any ClairPinnedItem], ofProfile profileID: ProfileID) {}
}

// MARK: - The transport

extension SyncController: SyncTransportDelegate {
  func recordToSave(_ id: String) -> SyncRecord? {
    guard let item = state.items[id], let record = item.wanted else { return nil }
    return SyncRecord(record: record, icon: icon(of: record), tag: item.tag)
  }

  func didSave(_ records: [SyncRecord]) {
    let local = host.sidebarSnapshot?.local ?? [:]
    for record in records {
      state.saved(record.record, tag: record.tag, iconKey: local[record.record.id]?.iconKey)
    }
    store.save(state)
    updateStatus()
  }

  func didConflict(_ records: [SyncRecord]) {
    didFetch(changed: records, removed: [])
  }

  func didRemove(_ ids: [String]) {
    for id in ids { state.removedInCloud(id) }
    store.save(state)
    updateStatus()
  }

  func didFetch(changed: [SyncRecord], removed: [String]) {
    guard isOn, !isReplacing, !state.replacesCloud else { return }
    // First what the user did meanwhile, so that it's merged and not lost.
    if let snapshot = read() { state.look(at: snapshot, removals: host.sidebarRemovals, now: now()) }
    for record in changed {
      state.receive(record.record, tag: record.tag)
      incomingIcons[record.record.id] = record.icon
    }
    for id in removed { state.receiveRemoval(of: id) }
    look()
    store.save(state)
  }

  func didFinishFetching() {
    guard isOn, !isReplacing, !state.replacesCloud else { return }
    heard()
    state.finishReceiving()
    look()
  }

  func indexDidChange(_ index: SyncIndex?) {
    guard isOn, !isReplacing, !state.replacesCloud, index?.zone != state.zone else { return }
    guard let index else {
      turnOff(.deletedElsewhere)
      return
    }
    guard index.version <= SidebarRecord.version else {
      transport.stop()
      status = .problem(.needsUpdate)
      return
    }
    guard let account = state.account else { return }
    // Its zone is gone, or goes soon.
    transport.stop()
    guard hasWindow() else {
      nextIndex = index
      return
    }
    queue { [self] in
      guard isOn, index.zone != state.zone else { return }
      isReplacing = true
      defer { isReplacing = false }
      do {
        try await takeCloud(index, account: account)
      } catch {
        meet(error)
        // Tried again with the next look at iCloud.
        nextIndex = index
      }
    }
  }

  func encryptedDataWasReset() {
    // As after a restore: what is here is the one sidebar that can be read.
    guard isOn, !isReplacing else { return }
    pauseForRestore()
    replaceCloudAfterRestore()
  }

  func stateDidChange(_ engine: Data) {
    guard isOn, !isReplacing, !state.replacesCloud else { return }
    state.engine = engine
    store.save(state)
  }

  func accountDidChange() {
    guard isOn else { return }
    Task { await checkAccount() }
  }

  func didMeet(_ problem: SyncProblem?) {
    guard isOn else { return }
    if let problem {
      status = .problem(problem)
    } else if case .problem = status {
      status = .syncing
      updateStatus()
    }
  }
}

/// Keeps `SyncState` in a file in Clair's data folder, which only the user can
/// read: it has the addresses of their tabs.
nonisolated final class SyncStateStore: Sendable {
  let file: URL
  /// One write after another, off the main thread.
  private let queue = DispatchQueue(label: "com.clairbrowser.clair.sync-state", qos: .utility)

  init(file: URL = ClairDataFolder.url().appending(path: "Sidebar Sync.json")) {
    self.file = file
  }

  /// Nil without a file, or with one that can't be read.
  func load() async -> SyncState? {
    await withCheckedContinuation { continuation in
      queue.async { [file] in
        let state = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(SyncState.self, from: $0) }
        continuation.resume(returning: state)
      }
    }
  }

  func save(_ state: SyncState) {
    queue.async { [file] in
      do {
        let data = try JSONEncoder().encode(state)
        try FileManager.default.createDirectory(
          at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
      } catch {
        Task { @MainActor in
          NativeLayer.logger.error("iCloud sync's state wasn't saved: \(error, privacy: .public)")
        }
      }
    }
  }

  func delete() {
    queue.async { [file] in try? FileManager.default.removeItem(at: file) }
  }

  /// Waits for what is being written.
  func flush() { queue.sync {} }
}
