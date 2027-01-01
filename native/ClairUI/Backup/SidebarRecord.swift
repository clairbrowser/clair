// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// A JSON value, kept as it came, so that what a newer Clair wrote survives an
/// older one's changes.
nonisolated enum JSONValue: Codable, Equatable, Sendable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case object([String: JSONValue])
  case array([JSONValue])
  case null

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }

  var string: String? { if case .string(let value) = self { value } else { nil } }
  var number: Double? { if case .number(let value) = self { value } else { nil } }
  var object: [String: JSONValue]? { if case .object(let value) = self { value } else { nil } }
}

/// One item of the sidebar: a profile, a Space, a folder, a pinned split, a
/// pinned tab or favorite, or a Today tab, as `-[ClairHost sidebarRecords]`
/// describes them, and for sync alone Clair's settings. Backups and sync both
/// keep these (`sidebar-backup`, `icloud-sync`).
nonisolated struct SidebarRecord: Codable, Equatable, Identifiable, Sendable {
  enum Kind: String, Codable, Sendable {
    case profile, space, folder, split, pin, tab, settings
  }

  /// The version of the records' form. It goes up only for a change that an
  /// older Clair would damage: a new property doesn't, since it's kept.
  static let version = 1

  var id: String
  var kind: Kind
  /// Its properties, those this Clair doesn't know included.
  var fields: [String: JSONValue]

  init(id: String, kind: Kind, fields: [String: JSONValue] = [:]) {
    self.id = id
    self.kind = kind
    self.fields = fields
  }

  subscript(key: String) -> JSONValue? {
    get { fields[key] }
    set { fields[key] = newValue }
  }

  var name: String { fields["name"]?.string ?? "" }
  var space: String? { fields["space"]?.string }
  var profile: String? { fields["profile"]?.string }
  var order: String { fields["order"]?.string ?? "" }

  /// Sorts as the engine does: by key, then by ID.
  static func inOrder(_ a: SidebarRecord, _ b: SidebarRecord) -> Bool {
    (a.order, a.id) < (b.order, b.id)
  }

  // MARK: Encoding

  init(from decoder: any Decoder) throws {
    var all = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard let id = all.removeValue(forKey: "id")?.string,
      let kind = all.removeValue(forKey: "kind")?.string.flatMap(Kind.init(rawValue:))
    else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "A record needs an ID and a kind it knows"))
    }
    self.init(id: id, kind: kind, fields: all)
  }

  func encode(to encoder: any Encoder) throws {
    var all = fields
    all["id"] = .string(id)
    all["kind"] = .string(kind.rawValue)
    var container = encoder.singleValueContainer()
    try container.encode(all)
  }
}

/// The sidebar as the engine has it now.
nonisolated struct SidebarSnapshot: Equatable, Sendable {
  /// What the engine says of an item that is no property of it.
  struct Local: Equatable, Sendable {
    /// Changes with the page's icon.
    var iconKey: String?
    /// Whether its address means nothing on another Mac.
    var stays = false
    /// A profile's directory on this Mac.
    var directory: String?
  }

  var records: [String: SidebarRecord] = [:]
  var local: [String: Local] = [:]
  /// The Spaces whose Today tabs haven't come back since the launch.
  var unread: Set<String> = []

  init(records: [String: SidebarRecord] = [:], local: [String: Local] = [:], unread: Set<String> = []) {
    self.records = records
    self.local = local
    self.unread = unread
  }

  /// Reads `-[ClairHost sidebarRecords]`. Nil for what isn't that.
  init?(_ data: Data) {
    struct Contents: Decodable {
      var records: [SidebarRecord]
      var unread: [String]
    }
    guard let contents = try? JSONDecoder().decode(Contents.self, from: data) else { return nil }
    unread = Set(contents.unread)
    for var record in contents.records {
      var local = Local()
      local.iconKey = record.fields.removeValue(forKey: "iconKey")?.string
      local.stays = record.fields.removeValue(forKey: "stays") == .bool(true)
      local.directory = record.fields.removeValue(forKey: "directory")?.string
      records[record.id] = record
      self.local[record.id] = local
    }
  }

  /// The records of one kind, in order.
  func all(_ kind: SidebarRecord.Kind) -> [SidebarRecord] {
    records.values.filter { $0.kind == kind }.sorted(by: SidebarRecord.inOrder)
  }

  /// The profiles a Space uses or that have favorites: the ones that matter to
  /// the sidebar.
  var usedProfiles: Set<String> {
    Set(records.values.compactMap { $0.kind == .profile ? nil : $0.profile })
  }
}

/// A change for the engine, and what it said (`-[ClairHost applySidebarChanges:]`).
nonisolated struct SidebarChange: Equatable, Sendable {
  struct Put: Equatable, Sendable {
    var record: SidebarRecord
    /// The page's icon, as PNG data.
    var icon: Data?
  }

  struct Result: Decodable, Equatable, Sendable {
    /// What wasn't removed, since it's in use.
    var kept: [String] = []
    /// What couldn't be put yet.
    var waiting: [String] = []
  }

  var put: [Put] = []
  var remove: [String] = []
  /// Whether what is in use goes too.
  var force = false

  var isEmpty: Bool { put.isEmpty && remove.isEmpty }

  var json: Data {
    let puts = put.map { put in
      var record = put.record
      record["iconData"] = (put.icon?.base64EncodedString()).map(JSONValue.string)
      return record
    }
    struct Contents: Encodable {
      var put: [SidebarRecord]
      var remove: [String]
      var force: Bool
    }
    return (try? JSONEncoder().encode(Contents(put: puts, remove: remove, force: force))) ?? Data()
  }
}

extension ClairHost {
  /// The sidebar now, or nil when the engine's answer can't be read.
  var sidebarSnapshot: SidebarSnapshot? { SidebarSnapshot(sidebarRecords) }

  @discardableResult
  func apply(_ change: SidebarChange) -> SidebarChange.Result {
    let answer = applySidebarChanges(change.json)
    return (try? JSONDecoder().decode(SidebarChange.Result.self, from: answer)) ?? SidebarChange.Result()
  }
}

/// Where Clair keeps its data: `--user-data-dir`, which local builds and tests
/// give, or its folder in Application Support.
nonisolated enum ClairDataFolder {
  static func url(arguments: [String] = ProcessInfo.processInfo.arguments) -> URL {
    let flag = "--user-data-dir="
    if let given = arguments.last(where: { $0.hasPrefix(flag) }) {
      return URL(filePath: String(given.dropFirst(flag.count)), directoryHint: .isDirectory)
    }
    return URL.applicationSupportDirectory.appending(path: "Clair", directoryHint: .isDirectory)
  }
}
