// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// Reads Dia's link rules (import-link-rules design D2) from
/// `User Data/external_link_rules.db`, a SQLCipher 4 database like `tabs.db`,
/// decrypted in memory by `DiaSidebarReader` with the "Dia Safe Storage" key
/// and this database's label. Rules come in the order Dia lists them, each
/// with the `spaces.id` of the Space it opens links in.
nonisolated enum DiaLinkRulesReader {
  struct Rule: Equatable, Sendable {
    var match: ImportPlan.LinkRule.Match
    var text: String
    var spaceID: String
  }

  static let file = "external_link_rules.db"
  static let label = "global/external_link_rules"

  /// No rules without a secret, or when the database doesn't decrypt or
  /// isn't Dia's.
  static func read(userData: URL, secret: Data?) -> [Rule] {
    guard var secret, !secret.isEmpty else { return [] }
    var root = DiaSidebarReader.rootKey(secret: secret)
    secret.resetBytes(in: 0..<secret.count)
    var key = DiaSidebarReader.databaseKey(rootKey: root, label: label)
    root.resetBytes(in: 0..<root.count)
    defer { key.resetBytes(in: 0..<key.count) }
    guard var plain = DiaSidebarReader.decrypt(database: userData.appending(path: file), key: key) else { return [] }
    defer { plain.resetBytes(in: 0..<plain.count) }
    // It runs PRAGMA quick_check first.
    guard let database = MemoryDatabase(plain) else { return [] }
    defer { database.close() }
    let table = "external_link_destination_rules"
    guard database.columns(table).isSuperset(of: ["host", "match_scope", "space_id"]),
      let rows = database.query("SELECT host, match_scope, space_id FROM \(table) ORDER BY rowid")
    else { return [] }
    return rows.compactMap { row in
      guard let text = row[0], !text.isEmpty, let match = match(row[1]), let space = row[2], !space.isEmpty else {
        return nil
      }
      return Rule(match: match, text: text, spaceID: space)
    }
  }

  /// Dia's `match_scope`. `exact_host` is the older name its
  /// `mergeExactHostRules` migration turned into `host_and_subdomains`.
  static func match(_ scope: String?) -> ImportPlan.LinkRule.Match? {
    switch scope {
    case "url_contains": .contains
    case "url_starts_with": .prefix
    case "host_and_subdomains", "exact_host": .domain
    default: nil
    }
  }
}
