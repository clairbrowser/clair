// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// Reads Arc's Air Traffic Control routes from `StorableLinkRouting.json`:
/// those that open links containing a text in a specific Space, in the file's
/// order, each with Arc's Space ID. Routes to the most recent Space or to
/// Little Arc, other conditions and Arc's default destination are left out.
nonisolated enum ArcLinkRoutingReader {
  struct Route: Equatable, Sendable {
    /// What the URL contains.
    var text: String
    /// The `id` of a Space in `StorableSidebar.json`.
    var spaceID: String
  }

  /// No routes when the file is missing, and nil when it doesn't parse.
  static func read(_ file: URL) -> [Route]? {
    guard FileManager.default.fileExists(atPath: file.path) else { return [] }
    guard let data = try? Data(contentsOf: file),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    return read(json)
  }

  static func read(_ json: [String: Any]) -> [Route] {
    let rules = json["rules"] as? [Any] ?? []
    return rules.compactMap { value -> Route? in
      guard let rule = value as? [String: Any],
        let components = rule["sourceComponents"] as? [Any], components.count == 1,
        let text = containedText(components[0]),
        let spaceID = space(rule["destination"])
      else { return nil }
      return Route(text: text, spaceID: spaceID)
    }
  }

  /// `{"componentType": {"urlMatch": {"_0": {"contains": {}}, "_1": "<text>"}}}`'s
  /// text, when it isn't empty.
  private static func containedText(_ component: Any) -> String? {
    guard let type = (component as? [String: Any])?["componentType"] as? [String: Any],
      let match = type["urlMatch"] as? [String: Any],
      let kind = match["_0"] as? [String: Any], kind.count == 1, kind["contains"] != nil,
      let text = match["_1"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return text
  }

  /// `{"space": {"_0": {"space": {"_0": "<Space ID>"}}}}`'s Space ID.
  private static func space(_ destination: Any?) -> String? {
    guard let space = (destination as? [String: Any])?["space"] as? [String: Any],
      let target = (space["_0"] as? [String: Any])?["space"] as? [String: Any],
      let id = target["_0"] as? String, !id.isEmpty
    else { return nil }
    return id
  }
}
