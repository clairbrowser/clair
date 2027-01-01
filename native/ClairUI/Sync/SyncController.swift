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
    /// iCloud's sidebar became another one before this Mac's could replace it.
    case replacedElsewhere
    /// It shows while sync is on too, when another Mac's sidebar has to wait.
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
  static let activeInterval: TimeInterval = 60
  static let backgroundInterval: TimeInterval = 300
  /// How long the sidebar is left to change before it's read.
  static let pause: Duration = .seconds(1)
  /// How soon it's looked at whether a tab another Mac closed is still in use.
  /// Each look reads the whole sidebar, and a user may stay on the tab for hours,
  /// so each takes twice as long to come as the last while nothing changes here.
  static let leavingDelays: ClosedRange<TimeInterval> = 2...10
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
  @ObservationIgnored private(set) var leavingDelay = SyncController.leavingDelays.lowerBound
  @ObservationIgnored private var timer: Task<Void, Never>?
  /// Runs one after another: taking a sidebar whole, which waits in between.
  @ObservationIgnored private var replacing: Task<Void, Never>?
  /// Set while a whole sidebar takes another's place, here or in iCloud: what is
  /// missing meanwhile isn't to come back.
  @ObservationIgnored private var isReplacing = false
  /// Set while a backup takes the sidebar's place here.
  @ObservationIgnored private var isRestoring = false
  /// Whether the Mac's iCloud account is known to be the one of `state`, and the
  /// transport goes on with its zone. Nothing is sent or asked for before.
  @ObservationIgnored private var isReady = false
  /// Counts what ends whatever is under way, such as turning sync off: what
  /// waited for iCloud meanwhile compares it, and stops.
  @ObservationIgnored private var operation = 0
  @ObservationIgnored private var lastAsked: Date?
  @ObservationIgnored private var lastHeard: Date?
  /// Whether everything in iCloud has come at least once since the launch.
  @ObservationIgnored private var hasHeard = false
  /// Whether the last fetch came to its end: until then, what an item names may
  /// still be on its way.
  @ObservationIgnored private var hasAll = false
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
    backups.willRestore = { [weak self] in try await self?.pauseForRestore() }
    backups.didRestore = { [weak self] in self?.goOnAfterRestore(isWhole: $0) }
    // Now, before the engine looks for idle tabs for the first time: another Mac
    // may have used them.
    if isSupported, defaults.bool(forKey: Self.preferenceKey) { host.closesSyncedTabsUntil = .distantPast }
  }

  /// Nothing is compared or applied meanwhile.
  private var isPaused: Bool {
    isReplacing || isRestoring || state.replacesCloud || state.isHalfRestored || state.zone == nil
  }

  private func check(_ operation: Int) throws {
    guard operation == self.operation else { throw CancellationError() }
  }

  // MARK: Launch

  /// Goes on with sync where the last launch left it.
  func start() async {
    host.addObserver(self)
    guard isSupported, defaults.bool(forKey: Self.preferenceKey) else { return }
    isOn = true
    status = .syncing
    let saved = await store.load()
    // Turned off already, or a backup was restored, which goes on from there.
    guard isOn, state == SyncState() else { return }
    if let saved, saved.zone != nil || saved.replacesCloud { state = saved }
    run()
    await syncNow()
  }

  /// Makes sure that the Mac's account is the one this is for, and starts the
  /// transport. Tried again with each look at iCloud until it can.
  private func getReady() async -> Bool {
    if isReady { return true }
    let operation = operation
    do {
      let account = try await transport.account()
      try check(operation)
      if isReady { return true }
      if let known = state.account, known != account {
        turnOff(.accountChanged)
        return false
      }
      if state.zone == nil { try await recover(account: account) }
      guard let zone = state.zone, !isReady else { return isReady }
      isReady = true
      if case .problem = status { status = .syncing }
      transport.start(zone: zone, state: state.engine)
      return true
    } catch {
      meet(error)
      return false
    }
  }

  /// The file with the state is gone. Without it, what this Mac changed can't be
  /// told from what others did: everything in iCloud is taken, and what only
  /// this Mac has is new.
  private func recover(account: String) async throws {
    let operation = operation
    let index = try await transport.index()
    try check(operation)
    // Two looks at iCloud can come here at once.
    guard state.zone == nil else { return }
    guard let index else {
      turnOff(.deletedElsewhere)
      return
    }
    guard index.version <= SidebarRecord.version else { throw SyncProblem.needsUpdate }
    guard let snapshot = read() else { throw SyncProblem.failed }
    state = SyncState()
    state.account = account
    state.zone = index.zone
    state.isRecovering = true
    state.look(at: snapshot, now: now())
  }

  private func run() {
    host.keepsSidebarRemovals = true
    updateClosing()
    observeTheMac()
    timer?.cancel()
    timer = Task { [weak self] in
      while true {
        try? await Task.sleep(for: .seconds(Self.activeInterval))
        guard !Task.isCancelled, let self else { return }
        if asks(isActive: NSApp?.isActive == true) { await syncNow() }
      }
    }
    scheduleLook()
  }

  /// Whether it's time to ask iCloud again. Looked at each minute, also in the
  /// background: a wait chosen there would go on after the user comes back.
  func asks(isActive: Bool) -> Bool {
    guard !isActive, let lastAsked else { return true }
    // The minute's tick comes a moment early or late.
    return now().timeIntervalSince(lastAsked) > Self.backgroundInterval - Self.activeInterval / 2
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
    guard isOn, !isReplacing, !isRestoring else { return }
    lastAsked = now()
    if state.replacesCloud || state.isHalfRestored {
      settleSidebar()
      return
    }
    look()
    guard await getReady(), !isPaused else { return }
    if let nextIndex, hasWindow() {
      self.nextIndex = nil
      indexDidChange(nextIndex)
      return
    }
    hasAll = false
    // All of it again, whatever became of what was handed over before.
    transport.enqueue(save: state.unsaved, remove: state.unremoved)
    await transport.syncNow()
  }

  // MARK: Turning it on and off

  func turnOn() async {
    guard !isOn, !isRestoring, status != .turningOn else { return }
    guard isSupported else {
      notice = .problem(.unsupported)
      return
    }
    status = .turningOn
    notice = nil
    defer { if !isOn { status = .off } }
    let operation = operation
    do {
      let account = try await transport.account()
      let index = try await transport.index()
      try check(operation)
      guard let index else {
        guard await openWindow() else { throw SyncProblem.failed }
        try await upload(replacing: nil, account: account, operation: operation)
        return
      }
      guard index.version <= SidebarRecord.version else { throw SyncProblem.needsUpdate }
      let choice = await ask()
      try check(operation)
      switch choice {
      case .cancel: return
      case .useCloud:
        guard await openWindow() else { throw SidebarBackups.RestoreError.noBackup }
        try await takeCloud(index, account: account, operation: operation)
      case .replaceCloud:
        guard await openWindow() else { throw SyncProblem.failed }
        try await upload(replacing: index, account: account, operation: operation)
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
    operation += 1
    isOn = false
    isReady = false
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
    incomingIcons = [:]
    lastHeard = nil
    hasHeard = false
    transport.stop()
    host.keepsSidebarRemovals = false
    updateClosing()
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

  /// Uploads this Mac's sidebar, in place of `index`'s if there is one. When
  /// iCloud can't take it now, sync is on all the same and it goes up later: the
  /// user has chosen.
  private func upload(replacing index: SyncIndex?, account: String, operation: Int) async throws {
    guard await host.bringBackTabs(), let snapshot = read(), snapshot.unread.isEmpty else { throw SyncProblem.failed }
    try check(operation)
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
      try check(operation)
      if !isOn, let problem = error as? SyncProblem {
        postpone(replacing: index, account: account, because: problem)
        return
      }
      if !isOn { host.keepsSidebarRemovals = false }
      throw error
    }
    try check(operation)
    begin(uploaded)
  }

  /// Turns sync on with the upload still to come, in place of `index` alone.
  private func postpone(replacing index: SyncIndex?, account: String, because problem: SyncProblem) {
    state = SyncState()
    state.account = account
    state.replacement = .approved(index)
    store.save(state)
    isOn = true
    defaults.set(true, forKey: Self.preferenceKey)
    status = .problem(problem)
    run()
  }

  /// Puts iCloud's sidebar in the place of this Mac's, backed up first.
  private func takeCloud(_ index: SyncIndex, account: String, operation: Int) async throws {
    guard index.version <= SidebarRecord.version else { throw SyncProblem.needsUpdate }
    let records = try await transport.records(in: index.zone)
    try check(operation)
    try await backups.backUp(because: .beforeSync)
    try check(operation)
    var taken = SyncState()
    taken.account = account
    taken.zone = index.zone
    for record in records { taken.receive(record.record, tag: record.tag) }
    taken.finishReceiving()
    // Without one of them, its Spaces couldn't come, and what is here would go.
    let isPrepared = await prepareProfiles(taken.live(.profile))
    try check(operation)
    guard isPrepared else { throw SyncProblem.failed }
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
      try check(operation)
      let waiting = Set(result.waiting)
      result = host.apply(SidebarChange(put: change.put.filter { waiting.contains($0.record.id) }, force: true))
    }
    try check(operation)
    guard let after = read() else { throw SyncProblem.failed }
    taken.applied(put: put.map(\.id), removed: [], result: result, snapshot: after)
    for id in result.waiting { incomingIcons[id] = icons[id] ?? nil }
    begin(taken)
  }

  private func begin(_ new: SyncState) {
    state = new
    store.save(new)
    isOn = true
    isReplacing = false
    notice = nil
    nextIndex = nil
    status = .syncing
    defaults.set(true, forKey: Self.preferenceKey)
    isReady = true
    transport.start(zone: new.zone!, state: new.engine)
    heard()
    run()
    Task { await syncNow() }
  }

  /// A backup is about to take the sidebar's place. What was under way for a
  /// whole sidebar gives way to it. Throws when a quit halfway couldn't be told
  /// from changes of the user's.
  private func pauseForRestore() async throws {
    operation += 1
    isRestoring = true
    guard isOn else { return }
    lookTask?.cancel()
    transport.stop()
    isReady = false
    state.isHalfRestored = true
    do {
      // On the disk before anything changes, in case Clair quits halfway.
      try await store.saveNow(state)
    } catch {
      isRestoring = false
      state.isHalfRestored = false
      Task { await syncNow() }
      throw error
    }
  }

  /// A whole backup is every Mac's sidebar now: once iCloud can be reached, after
  /// a relaunch too. Nothing of one that came only in part is sent: this Mac takes
  /// iCloud's sidebar again.
  private func goOnAfterRestore(isWhole: Bool) {
    isRestoring = false
    guard isOn else { return }
    if timer == nil { run() }
    if isWhole {
      state.isHalfRestored = false
      state.replacement = .any
      store.save(state)
    }
    settleSidebar()
  }

  /// Makes this Mac's sidebar and iCloud's one again: uploads this Mac's, where
  /// that was decided before, or takes iCloud's after half a restore.
  private func settleSidebar() {
    queue { [self] in
      // Bringing tabs back needs a window.
      guard isOn, !isRestoring, state.replacesCloud || state.isHalfRestored, hasWindow() else { return }
      let replacement = state.replacement
      if replacement != nil, state.isHalfRestored {
        // What was to go up isn't here any more, and iCloud's wasn't wanted.
        turnOff(.problem(.failed))
        return
      }
      isReplacing = true
      defer { isReplacing = false }
      let operation = operation
      do {
        // Each time: nobody hears of another account while the transport is
        // stopped.
        let account = try await transport.account()
        try check(operation)
        guard account == state.account ?? account else {
          turnOff(.accountChanged)
          return
        }
        let index = try await transport.index()
        try check(operation)
        guard let replacement else {
          if let index {
            try await takeCloud(index, account: account, operation: operation)
          } else {
            turnOff(.deletedElsewhere)
          }
          return
        }
        if case .approved(let approved) = replacement, approved != index {
          turnOff(.replacedElsewhere)
          return
        }
        if let index, index.version > SidebarRecord.version { throw SyncProblem.needsUpdate }
        try await upload(replacing: index, account: account, operation: operation)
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

  /// Gives each profile in iCloud one here, with its ID and its name. Returns
  /// whether every one has. It stops where it is when what it's for has ended.
  private func prepareProfiles(_ records: [SidebarRecord]) async -> Bool {
    let operation = operation
    guard let snapshot = read() else { return false }
    let locals = SyncProfiles.locals(in: snapshot)
    let matches = SyncProfiles.match(records, to: locals)
    for record in records {
      var directory = matches[record.id]
      if directory == nil {
        directory = await host.createProfile(named: record.name)
        guard operation == self.operation else { return false }
      }
      guard let directory else { continue }
      _ = host.setRecordID(record.id, forProfile: directory)
      if locals.first(where: { $0.directory == directory })?.name != record.name {
        host.renameProfile(directory, to: record.name)
      }
    }
    let there = read()?.records ?? [:]
    return records.allSatisfy { there[$0.id]?.kind == .profile }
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
    guard isOn, !isPaused, let snapshot = read() else { return }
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
      scheduleLook(after: .seconds(leavingDelay))
      leavingDelay = min(leavingDelay * 2, Self.leavingDelays.upperBound)
    } else if let next {
      scheduleLook(after: .seconds(max(next.timeIntervalSince(now()), 0.1)))
    }
    updateStatus()
  }

  private func applyIncoming() {
    let (put, remove) = state.change(isComplete: hasAll)
    guard !put.isEmpty || !remove.isEmpty else { return }
    applySettings(put)
    let profiles = put.filter { $0.kind == .profile }
    if let snapshot = read(), profiles.contains(where: { snapshot.records[$0.id]?.name != $0.name }) {
      // It takes a moment, and the sidebar is looked at again then.
      queue { [self] in
        // One that can't be made is tried again with the next look at iCloud.
        if await prepareProfiles(profiles) { look() }
      }
    }
    var change = SidebarChange()
    change.put = put.filter(\.isInSidebar).map { .init(record: $0, icon: incomingIcons[$0.id]) }
    change.remove = remove
    let result = change.isEmpty ? SidebarChange.Result() : host.apply(change)
    // Nothing new while all that is to go is still in use.
    if !put.isEmpty || result.kept.count < remove.count {
      NativeLayer.logger.info(
        "iCloud sync: put \(put.count) items and removed \(remove.count); \(result.kept.count) are in use and \(result.waiting.count) wait")
    }
    // One that waits needs its icon the next time.
    for item in change.put where !result.waiting.contains(item.record.id) { incomingIcons[item.record.id] = nil }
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
    hasAll = true
    updateClosing()
  }

  /// Idle tabs close only while it's known whether another Mac used them.
  private func updateClosing() {
    host.closesSyncedTabsUntil = isOn ? lastHeard?.addingTimeInterval(Self.freshness) ?? .distantPast : nil
  }

  private func updateStatus() {
    guard isOn else { return }
    if case .problem = status { return }
    status = state.hasUnsent || !hasHeard ? .syncing : .upToDate
  }

  private func meet(_ error: any Error) {
    // What ended it has said so, if there is something to say.
    if error is CancellationError { return }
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
}

extension SidebarRecord {
  /// Whether the engine's sidebar calls take it, unlike a profile or settings.
  nonisolated var isInSidebar: Bool { kind != .profile && kind != .settings }
}

// MARK: - The engine

extension SyncController: ClairSpacesObserver {
  func sidebarRecordsDidChange() {
    leavingDelay = Self.leavingDelays.lowerBound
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
    guard isOn, !isPaused else { return }
    hasAll = false
    // First what the user did meanwhile, so that it's merged and not lost.
    if let snapshot = read() { state.look(at: snapshot, removals: host.sidebarRemovals, now: now()) }
    for record in changed {
      state.receive(record.record, tag: record.tag)
      incomingIcons[record.record.id] = record.icon
    }
    state.placeAgain(after: Set(changed.map(\.record.id)))
    for id in removed { state.receiveRemoval(of: id) }
    look()
    store.save(state)
  }

  func didFinishFetching() {
    guard isOn, !isPaused else { return }
    heard()
    state.finishReceiving()
    look()
  }

  func indexDidChange(_ index: SyncIndex?) {
    guard isOn, !isPaused, index?.zone != state.zone else { return }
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
      guard isOn, !isPaused, index.zone != state.zone else { return }
      isReplacing = true
      defer { isReplacing = false }
      let operation = operation
      do {
        try await takeCloud(index, account: account, operation: operation)
      } catch {
        meet(error)
        // Tried again with the next look at iCloud.
        if operation == self.operation { nextIndex = index }
      }
    }
  }

  func encryptedDataWasReset() {
    // As after a restore: what is here is the one sidebar that can be read.
    guard isOn, !isPaused else { return }
    lookTask?.cancel()
    transport.stop()
    state.replacement = .any
    store.save(state)
    settleSidebar()
  }

  func stateDidChange(_ engine: Data) {
    guard isOn, !isPaused else { return }
    state.engine = engine
    store.save(state)
  }

  func accountDidChange() {
    guard isOn else { return }
    operation += 1
    isReady = false
    transport.stop()
    Task { await syncNow() }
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

  /// Returns once it's written, and throws when it can't be.
  func saveNow(_ state: SyncState) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      queue.async { [file] in continuation.resume(with: Result { try Self.write(state, to: file) }) }
    }
  }

  private static func write(_ state: SyncState, to file: URL) throws {
    let data = try JSONEncoder().encode(state)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
  }

  func save(_ state: SyncState) {
    queue.async { [file] in
      do {
        try Self.write(state, to: file)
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
