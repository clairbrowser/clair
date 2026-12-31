// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// `clair.json`, the file that makes a .zip or a folder a Clair export
/// (data-export). Users keep these files, so its format has rules of its own:
///
/// - Every version stays readable, and `ClairExportTests` keeps a file of each.
/// - A new optional field keeps the version. A reader ignores a field it
///   doesn't know and takes a missing one as absent.
/// - The version goes up only when an older Clair would import the file
///   wrongly.
///
/// It holds what refers to each other: a link rule names a Space, a Space is in
/// its profile. It nests instead of naming IDs, which mean nothing on another
/// Mac. Beside it are `settings.json` (`ClairSettings`) and a folder for each
/// profile, with `Bookmarks.html`, `History.json` in the form of Safari's,
/// `extensions.json`, and `icons.json` with the files in `icons/`.
nonisolated struct ClairExport: Codable, Equatable, Sendable {
  static let format = "clair-export"
  static let currentVersion = 1

  static let fileName = "clair.json"
  static let settingsName = "settings.json"
  static let bookmarksName = "Bookmarks.html"
  static let historyName = "History.json"
  static let extensionsName = "extensions.json"
  static let iconListName = "icons.json"
  static let iconFolderName = "icons"

  var format = ClairExport.format
  var version = ClairExport.currentVersion
  /// The version of Clair that wrote it, for support: nothing reads it.
  var clairVersion: String?
  var profiles: [Profile]
  /// In Clair's order.
  var linkRules: [LinkRule]?

  struct Profile: Codable, Equatable, Sendable {
    var name: String
    /// Its folder beside `clair.json`.
    var folder: String
    var spaces: [Space]
    var favorites: [ImportItem]
  }

  struct Space: Codable, Equatable, Sendable {
    var name: String
    /// One emoji.
    var icon: String?
    /// Its place among every profile's Spaces.
    var position: Int?
    var pinned: [ImportItem]
    var today: [ImportItem]
  }

  struct LinkRule: Codable, Equatable, Sendable {
    var match: ImportPlan.LinkRule.Match
    var text: String
    /// A `Profile.folder`.
    var profile: String
    /// The index of a Space in that profile's `spaces`, since two may have one
    /// name.
    var space: Int
  }

  /// `extensions.json`.
  struct Extensions: Codable, Equatable, Sendable {
    var extensions: [ImportPlan.Extension]
  }

  /// `clair.json`'s first two fields, read before the rest, which a newer
  /// version may have changed.
  struct Header: Codable, Sendable {
    var format: String
    var version: Int
  }

  /// Folder names for profiles of these names, in order: each its profile's,
  /// without what a file's name can't have, and numbered when it would meet
  /// another's, whatever its case, or one of the export's own files.
  static func folderNames(for names: [String]) -> [String] {
    // Uppercase tells apart no more than a volume that ignores case does:
    // lowercase would keep "ς" and "Σ" apart, or "ß" and "SS".
    func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.uppercased() }
    var taken = Set([fileName, settingsName, "__MACOSX"].map(key))
    return names.map { name in
      let base = folderName(for: name)
      var folder = base
      var number = 2
      while !taken.insert(key(folder)).inserted {
        folder = "\(base) \(number)"
        number += 1
      }
      return folder
    }
  }

  private static func folderName(for name: String) -> String {
    let forbidden = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
    var folder = String(String.UnicodeScalarView(name.unicodeScalars.map { forbidden.contains($0) ? "-" : $0 }))
      .trimmingCharacters(in: .whitespaces)
    if folder.hasPrefix(".") {
      folder = "-" + folder.dropFirst()
    }
    folder = String(folder.prefix(100))
    // A file's name holds 255 bytes, and a number may follow.
    while folder.utf8.count > 200 { folder.removeLast() }
    folder = folder.trimmingCharacters(in: .whitespaces)
    return folder.isEmpty ? "Profile" : folder
  }
}

/// What the engine reads for an export (`-makeExportSnapshotOfProfiles:…`), in
/// an import plan's shapes.
nonisolated struct ExportSnapshot: Codable, Equatable, Sendable {
  struct Profile: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var spaces: [ImportPlan.Space]
    var favorites: [ImportItem]
    var bookmarks: [ImportBookmark]
    var extensions: [ImportPlan.Extension]
    /// The file the engine wrote its history to; nil without history.
    var history: String?
    /// The folder the engine wrote `icons.json` and `icons/` in.
    var iconFiles: String?
  }

  struct LinkRule: Codable, Equatable, Sendable {
    var match: ImportPlan.LinkRule.Match
    var text: String
    /// A `Profile.id`.
    var profile: String
    var space: Int
  }

  var version: Int
  var profiles: [Profile]
  var linkRules: [LinkRule]
}
