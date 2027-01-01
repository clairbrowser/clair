// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

extension SidebarRecord {
  /// The properties that change as one. An item's place is its Space or
  /// profile, its folder, its split and its key together, or a pinned tab could
  /// end with one Mac's folder in the other's Space. What an item is goes with
  /// its place: pinning a tab changes both.
  nonisolated static let placeKeys: Set<String> = ["space", "profile", "folder", "order", "pane"]

  nonisolated func group(of key: String) -> String {
    switch kind {
    // A Space's profile and its place among the Spaces are two things.
    case .space, .profile, .settings: key
    case .folder, .split, .pin: Self.placeKeys.contains(key) || key == "split" ? "place" : key
    // A Today tab's split is a property of its own, held by its leading pane.
    case .tab: Self.placeKeys.contains(key) ? "place" : key
    }
  }

  /// The properties by group, with the kind in the place's.
  nonisolated var groups: [String: [String: JSONValue]] {
    var groups = Dictionary(grouping: fields, by: { group(of: $0.key) })
      .mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.key, $0.value) }) }
    if kind != .space, kind != .profile, kind != .settings {
      groups["place", default: [:]]["kind"] = .string(kind.rawValue)
    }
    return groups
  }

  /// The groups in which the two differ.
  nonisolated func differences(from other: SidebarRecord?) -> Set<String> {
    let (mine, theirs) = (groups, other?.groups ?? [:])
    return Set(mine.keys).union(theirs.keys).filter { mine[$0] != theirs[$0] }
  }

  /// This record with `names`, groups of properties, as `other` has them.
  nonisolated func taking(_ names: Set<String>, from other: SidebarRecord) -> SidebarRecord {
    var result = self
    if names.contains("place") { result.kind = other.kind }
    for key in fields.keys where names.contains(group(of: key)) { result.fields[key] = nil }
    for (key, value) in other.fields where names.contains(other.group(of: key)) { result.fields[key] = value }
    return result
  }
}

/// What sync knows of the sidebar here and in iCloud, and what that means for
/// each: a value with no clock, no engine and no iCloud of its own
/// (`icloud-sync`). `SyncController` keeps one, and saves it.
nonisolated struct SyncState: Codable, Equatable, Sendable {
  struct Item: Codable, Equatable, Sendable {
    /// As iCloud last had it, or nil while it never has.
    var server: SidebarRecord?
    /// What iCloud needs to take a change to it, such as its change tag.
    var tag: Data?
    /// As the engine had it when it was last looked at. A change here is a
    /// difference from this, never from iCloud's: the engine may keep an item
    /// otherwise than it was told, as a loaded page its address.
    var seen: SidebarRecord?
    /// As it should be in iCloud, while a change here hasn't got there.
    var wanted: SidebarRecord?
    /// The user removed it, which hasn't got to iCloud.
    var isRemoved = false
    /// Another Mac removed it, and it stays here while it's in use.
    var isLeaving = false
    /// The page's icon iCloud has, by its key.
    var iconKey: String?
    /// The address the title was sent for. A page that goes on changing its
    /// title is sent once for each address.
    var titleSentFor: String?

    var target: SidebarRecord? { wanted ?? server }
  }

  /// What this Mac's sidebar has still to take the place of in iCloud.
  enum Replacement: Codable, Equatable, Sendable {
    /// Whatever is there, as after restoring a backup.
    case any
    /// What the user chose to replace when they turned sync on, or nothing.
    case approved(SyncIndex?)
  }

  /// The ID of the one record of Clair's own settings.
  static let settingsID = "settings"
  /// How long an address stays the same before it's sent, and how long after
  /// that the same tab's next one is.
  static let settleTime: TimeInterval = 10
  static let addressInterval: TimeInterval = 60
  /// How much newer a tab's last use is before it's sent alone.
  static let useInterval: TimeInterval = 3600

  /// The iCloud account this is of, by its user record's name.
  var account: String?
  /// The zone in use.
  var zone: String?
  /// CKSyncEngine's own state.
  var engine: Data?
  /// This Mac's sidebar has still to take the place of iCloud's. Until it has,
  /// nothing is compared: what a restored backup hasn't would come back.
  var replacement: Replacement?
  var replacesCloud: Bool { replacement != nil }
  /// A backup is taking the sidebar's place here. Left set by a restore that
  /// failed or a quit, it means that what is here is neither sidebar, and none of
  /// it is a change of the user's.
  var isHalfRestored = false
  /// This was lost and is made anew: until everything in iCloud has come, what
  /// differs here is older, and no change of the user's.
  var isRecovering = false
  var items: [String: Item] = [:]
  /// Items the engine has to be given, and those it has to remove.
  private(set) var incoming: Set<String> = []
  private(set) var removing: Set<String> = []
  /// Spaces the user removed lately, in case every Space goes at once.
  private(set) var removedSpaces: [SidebarRecord] = []

  /// When each tab's address last changed here, and when one was last sent. Not
  /// saved: a launch starts them again.
  private var settling: [String: (address: String, since: Date)] = [:]
  private var addressSent: [String: Date] = [:]
  /// How many fetches in a row have ended with each pinned split in parts.
  private var fetchesInParts: [String: Int] = [:]
  /// After how many it's taken to stay so, and repaired. Another Mac may send the
  /// two pages of a swap one after the other, with a fetch here between.
  static let partsLimit = 3

  private enum CodingKeys: String, CodingKey {
    case account, zone, engine, replacement, isHalfRestored, isRecovering, items, incoming, removing, removedSpaces
  }

  static func == (a: SyncState, b: SyncState) -> Bool {
    a.account == b.account && a.zone == b.zone && a.engine == b.engine && a.items == b.items
      && a.replacement == b.replacement && a.isHalfRestored == b.isHalfRestored && a.isRecovering == b.isRecovering
      && a.incoming == b.incoming && a.removing == b.removing && a.removedSpaces == b.removedSpaces
  }

  init() {}

  // MARK: What iCloud should have

  /// The changes that haven't got to iCloud.
  var unsaved: [String] { items.filter { $0.value.wanted != nil }.keys.sorted() }
  var unremoved: [String] { items.filter(\.value.isRemoved).keys.sorted() }
  var hasUnsent: Bool { items.values.contains { $0.wanted != nil || $0.isRemoved } }

  // MARK: Changes here

  /// Takes in the sidebar as it is now and what the user removed since.
  /// Returns when to look again, if something is waiting for its time.
  @discardableResult
  mutating func look(at snapshot: SidebarSnapshot, removals: [String] = [], now: Date) -> Date? {
    var next: Date?
    let used = snapshot.usedProfiles
    for (id, record) in snapshot.records {
      if record.kind == .profile, !used.contains(id), items[id] == nil { continue }
      var record = record
      if snapshot.local[id]?.stays == true {
        // One that went from a web page to a file keeps the web address on the
        // other Macs; one that never had any stays here.
        guard let seen = items[id]?.seen else { continue }
        record["url"] = seen["url"]
        record["title"] = seen["title"]
      }
      if let time = look(at: record, iconKey: snapshot.local[id]?.iconKey, now: now) {
        next = min(next ?? time, time)
      }
    }
    for id in removals where snapshot.records[id] == nil {
      guard var item = items[id] else { continue }
      if item.server == nil, item.wanted == nil {
        // Another Mac removed it before.
        items[id] = nil
      } else {
        // Also one iCloud hasn't confirmed: it may be on its way there.
        if let space = item.target, space.kind == .space {
          removedSpaces = Array(([space] + removedSpaces.filter { $0.id != id }).prefix(10))
        }
        item.wanted = nil
        item.isRemoved = true
        item.isLeaving = false
        items[id] = item
      }
      incoming.remove(id)
      removing.remove(id)
    }
    // What is missing without the user having removed it comes back.
    for (id, item) in items where snapshot.records[id] == nil && !item.isRemoved && !removing.contains(id) {
      guard let target = item.target, target.kind != .profile, target.kind != .settings else { continue }
      if target.kind == .tab, snapshot.unread.contains(target.space ?? "") { continue }
      incoming.insert(id)
    }
    return next
  }

  private mutating func look(at record: SidebarRecord, iconKey: String?, now: Date) -> Date? {
    let id = record.id
    guard var item = items[id] else {
      // With the title it has so far, which its page may not have set yet.
      items[id] = Item(seen: record, wanted: record)
      settling[id] = (record.name(of: "url"), now)
      return nil
    }
    var changed = record.differences(from: item.seen)
    if item.isLeaving {
      // Only what the user does to it keeps it, not what its page does.
      guard !changed.subtracting(["url", "title", "used"]).isEmpty else { return nil }
      items[id] = Item(seen: record, wanted: record)
      return nil
    }
    if item.isRemoved {
      // Brought back before iCloud heard that it went.
      item.isRemoved = false
      item.wanted = record
      item.seen = record
      items[id] = item
      return nil
    }
    var next: Date?
    let address = record.name(of: "url")
    if settling[id]?.address != address { settling[id] = (address, now) }
    let settled = settling[id]!.since + Self.settleTime
    if record.kind == .tab, changed.contains("url") {
      let due = max(settled, (addressSent[id] ?? .distantPast) + Self.addressInterval)
      if due > now {
        changed.subtract(["url", "title"])
        next = due
      } else {
        addressSent[id] = now
      }
    }
    if changed.contains("title") {
      if !changed.contains("url"), item.titleSentFor == address {
        changed.remove("title")
      } else if settled > now {
        // The page may still be setting it.
        changed.remove("title")
        next = settled
      }
    }
    if changed.contains("title") || changed.contains("url") {
      item.titleSentFor = record.name(of: "title").isEmpty ? nil : address
    }
    if changed == ["used"] {
      let (new, old) = (record["used"]?.number ?? 0, item.seen?["used"]?.number ?? 0)
      if new - old < Self.useInterval * 1000 { changed = [] }
    }
    let needsIcon = iconKey != nil && item.iconKey == nil && item.server != nil && item.wanted == nil
    guard !changed.isEmpty || needsIcon else {
      return next
    }
    if let seen = item.seen {
      item.wanted = (item.target ?? seen).taking(changed, from: record)
      item.seen = seen.taking(changed, from: record)
    } else {
      // The engine has it now, as it was given.
      item.seen = record
    }
    items[id] = item
    return next
  }

  // MARK: Changes from iCloud

  /// Another Mac changed an item, or iCloud refused a change to it since this
  /// is what it has.
  mutating func receive(_ record: SidebarRecord, tag: Data?) {
    var item = items[record.id] ?? Item()
    let base = item.server
    if base == record, item.seen != nil, !item.isRemoved, !item.isLeaving, !removing.contains(record.id) {
      // Nothing new, as when everything is fetched again.
      items[record.id]?.tag = tag
      return
    }
    item.server = record
    item.tag = tag
    removing.remove(record.id)
    if item.isRemoved {
      // Removed here and changed there: it goes.
      items[record.id] = item
      return
    }
    item.isLeaving = false
    if isRecovering, base == nil { item.wanted = nil }
    if let wanted = item.wanted {
      // What this Mac changed gets to iCloud after what the other did.
      let mine = base.map { wanted.differences(from: $0) } ?? wanted.differences(from: record)
      var merged = record.taking(mine, from: wanted)
      if let used = wanted["used"]?.number, used < record["used"]?.number ?? 0 { merged["used"] = record["used"] }
      item.wanted = merged == record ? nil : merged
    }
    items[record.id] = item
    incoming.insert(record.id)
  }

  /// `arrived` have been received: what was put before one of them came, and
  /// names it, gets its place now.
  mutating func placeAgain(after arrived: Set<String>) {
    for (id, item) in items {
      guard let seen = item.seen, let target = item.target else { continue }
      let missing = Set(Self.optionalNames(target)).subtracting(Self.optionalNames(seen))
      if !missing.isDisjoint(with: arrived) { incoming.insert(id) }
    }
  }

  /// What a record names that it can do without for now: its folder, and the
  /// other pane of a Today split.
  private static func optionalNames(_ record: SidebarRecord) -> [String] {
    [record["folder"]?.string, record["split"]?.object?["with"]?.string].compactMap { $0 }
  }

  /// Another Mac removed an item.
  mutating func receiveRemoval(of id: String) {
    guard var item = items[id] else { return }
    // A profile has more than its favorites, which go by themselves: removing
    // one elsewhere leaves this Mac's as it is.
    if item.isRemoved || item.target?.kind == .profile {
      items[id] = nil
      incoming.remove(id)
      return
    }
    incoming.remove(id)
    if let space = item.target, space.kind == .space, !live(.space).contains(where: { $0.id != id }) {
      // Each of two Macs removed the other's last Space. Both keep the one with
      // the lowest ID, which needs no word between them.
      let kept = ([space] + removedSpaces).min { $0.id < $1.id }!
      if kept.id == id {
        item.server = nil
        item.tag = nil
        item.wanted = space
        items[id] = item
        return
      }
      items[kept.id] = Item(wanted: kept)
      incoming.insert(kept.id)
    }
    item.server = nil
    item.tag = nil
    item.wanted = nil
    items[id] = item
    removing.insert(id)
  }

  /// Every change there was has arrived. What still names something that isn't
  /// there goes where every Mac puts it: to the first Space.
  mutating func finishReceiving() {
    isRecovering = false
    let profiles = live(.profile)
    let fallback = profiles.filter { $0["default"] == .bool(true) }.min { $0.id < $1.id } ?? profiles.min { $0.id < $1.id }
    for space in live(.space) where !profiles.contains(where: { $0.id == space.profile }) {
      guard let fallback else { continue }
      change(space.id) { $0["profile"] = .string(fallback.id) }
    }
    guard let first = live(.space).first else { return }
    let spaces = Set(live(.space).map(\.id))
    let splits = Set(live(.split).map(\.id))
    for item in items.values {
      guard let record = item.target, isLive(record.id) else { continue }
      switch record.kind {
      case .profile, .space, .settings: continue
      case .folder, .split, .pin, .tab: break
      }
      if let profile = record.profile {
        // A favorite goes with its profile.
        if !profiles.contains(where: { $0.id == profile }) {
          items[record.id]?.wanted = nil
          items[record.id]?.isRemoved = true
          removing.insert(record.id)
        }
      } else if record.kind == .pin, let split = record["split"]?.string {
        if !splits.contains(split) {
          change(record.id) { record in
            record["split"] = nil
            record["pane"] = nil
            record["space"] = .string(first.id)
            record["order"] = .string("a0")
          }
        }
      } else if !spaces.contains(record.space ?? "") {
        change(record.id) { $0["space"] = .string(first.id) }
      }
    }
    repairSplits()
  }

  /// Two Macs that changed a pinned split at once can leave it with one page, or
  /// with two in the same pane. Every Mac repairs it alike.
  private mutating func repairSplits() {
    let pins = Dictionary(grouping: live(.pin).filter { $0["split"] != nil }, by: { $0["split"]?.string ?? "" })
    var inParts: [String: Int] = [:]
    for split in live(.split) {
      let panes = (pins[split.id] ?? []).sorted {
        ($0["pane"]?.number ?? 0, $0.id) < ($1["pane"]?.number ?? 0, $1.id)
      }
      guard panes.map({ $0["pane"]?.number ?? 0 }) != [0, 1] else { continue }
      let count = (fetchesInParts[split.id] ?? 0) + 1
      guard count >= Self.partsLimit else {
        inParts[split.id] = count
        continue
      }
      // The first two are its panes. Any other takes its place in the list.
      let isSplit = panes.count >= 2
      for (index, pane) in panes.enumerated() {
        change(pane.id) { record in
          if isSplit, index < 2 {
            record["pane"] = .number(Double(index))
          } else {
            record["split"] = nil
            record["pane"] = nil
            for key in ["space", "profile", "folder", "order"] { record[key] = split[key] }
          }
        }
      }
      if !isSplit {
        items[split.id]?.wanted = nil
        items[split.id]?.isRemoved = true
        incoming.remove(split.id)
        removing.insert(split.id)
      }
    }
    fetchesInParts = inParts
  }

  private mutating func change(_ id: String, _ edit: (inout SidebarRecord) -> Void) {
    guard var record = items[id]?.target else { return }
    edit(&record)
    guard record != items[id]?.target else { return }
    items[id]?.wanted = record
    incoming.insert(id)
  }

  private func isLive(_ id: String) -> Bool {
    guard let item = items[id] else { return false }
    return item.target != nil && !item.isRemoved && !item.isLeaving && !removing.contains(id)
  }

  /// The items of a kind that are there or will be, in order.
  func live(_ kind: SidebarRecord.Kind) -> [SidebarRecord] {
    items.keys.filter(isLive).compactMap { items[$0]?.target }.filter { $0.kind == kind }
      .sorted(by: SidebarRecord.inOrder)
  }

  // MARK: The engine

  /// What to give the engine now. Until every change has arrived, an item whose
  /// folder, split or Space hasn't waits for it. A pinned split always waits for
  /// its two pages and their panes, as when half of a swap has come.
  func change(isComplete: Bool) -> (put: [SidebarRecord], remove: [String]) {
    let there = { (id: String?, kind: SidebarRecord.Kind) in
      guard let id else { return true }
      return isLive(id) && items[id]?.target?.kind == kind
    }
    let panes = Dictionary(grouping: live(.pin).filter { $0["split"] != nil }, by: { $0["split"]?.string ?? "" })
      .mapValues { $0.map { $0["pane"]?.number ?? 0 }.sorted() }
    let isWhole = { (split: String) in panes[split] == [0, 1] }
    let put = incoming.compactMap { id -> SidebarRecord? in
      guard isLive(id), let record = items[id]?.target else { return nil }
      if record.kind == .split, !isWhole(id) { return nil }
      if record.kind == .pin, let split = record["split"]?.string {
        return there(split, .split) && isWhole(split) ? record : nil
      }
      guard there(record.space, .space), there(record.profile, .profile) else { return nil }
      if !isComplete, !Self.optionalNames(record).allSatisfy(isLive) { return nil }
      return record
    }
    let leaving = items.filter(\.value.isLeaving).map(\.key)
    return (put.sorted { $0.id < $1.id }, removing.union(leaving).sorted())
  }

  /// The engine took `put` and `removed`, but for what `result` says, and has
  /// the sidebar as in `snapshot`.
  mutating func applied(
    put: [String], removed: [String], result: SidebarChange.Result, snapshot: SidebarSnapshot
  ) {
    for id in put where !result.waiting.contains(id) {
      incoming.remove(id)
      guard var item = items[id] else { continue }
      item.seen = snapshot.records[id] ?? item.target
      // The icon came with it, and needn't go back.
      item.iconKey = item.iconKey ?? snapshot.local[id]?.iconKey
      items[id] = item
    }
    for id in removed {
      if result.kept.contains(id), let record = snapshot.records[id] {
        // From now on, only a change to it here keeps it.
        if items[id]?.isLeaving != true {
          items[id]?.isLeaving = true
          items[id]?.seen = record
        }
      } else if items[id]?.isRemoved != true {
        items[id] = nil
      }
      removing.remove(id)
    }
  }

  // MARK: iCloud's answers

  /// iCloud has `record` now, with the icon whose key is `iconKey`.
  mutating func saved(_ record: SidebarRecord, tag: Data?, iconKey: String?) {
    guard var item = items[record.id] else { return }
    item.server = record
    item.tag = tag
    if let iconKey { item.iconKey = iconKey }
    if item.wanted == record { item.wanted = nil }
    items[record.id] = item
  }

  /// iCloud no longer has the item the user removed.
  mutating func removedInCloud(_ id: String) {
    guard items[id]?.isRemoved == true else { return }
    items[id] = nil
  }

  // MARK: Starting

  /// Everything here is new to iCloud, as for a first upload or a replacement.
  mutating func startUploading(_ snapshot: SidebarSnapshot, now: Date) {
    items = [:]
    incoming = []
    removing = []
    removedSpaces = []
    look(at: snapshot, now: now)
  }
}

extension SidebarRecord {
  /// A text property, or empty.
  nonisolated func name(of key: String) -> String { fields[key]?.string ?? "" }
}

/// Which profile here each profile in iCloud is (`icloud-sync`, "Profiles are
/// matched between Macs").
nonisolated enum SyncProfiles {
  struct Local: Equatable, Sendable {
    var id: String
    var name: String
    var isDefault: Bool
    var directory: String
  }

  /// The directory of each record's profile here: the one with its ID, or its
  /// name, or else the default one for the other Mac's default. One left out
  /// needs a new profile.
  static func match(_ records: [SidebarRecord], to locals: [Local]) -> [String: String] {
    var free = locals
    var matches: [String: String] = [:]
    func take(where matching: (SidebarRecord, Local) -> Bool) {
      for record in records where matches[record.id] == nil {
        if let index = free.firstIndex(where: { matching(record, $0) }) {
          matches[record.id] = free.remove(at: index).directory
        }
      }
    }
    take { $0.id == $1.id }
    take { $0.name == $1.name }
    take { $0["default"] == .bool(true) && $1.isDefault }
    return matches
  }

  static func locals(in snapshot: SidebarSnapshot) -> [Local] {
    snapshot.all(.profile).compactMap { record in
      guard let directory = snapshot.local[record.id]?.directory else { return nil }
      return Local(
        id: record.id, name: record.name, isDefault: record["default"] == .bool(true), directory: directory)
    }
  }
}
