// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// What an import brings over, in the neutral form the engine writes. It
/// crosses `ClairHost.h` as UTF-8 JSON with `"version": 1`. Every reader
/// builds one, and `ImportShape` makes its trees fit Clair before it leaves
/// `ClairUI`, so the engine sees only what Clair can show.
nonisolated struct ImportPlan: Codable, Equatable, Sendable {
  static let currentVersion = 1

  var version = ImportPlan.currentVersion
  /// The source's ID, such as "arc".
  var source: String
  /// The source's name, such as "Arc".
  var sourceName: String
  /// The import's private folder, which holds the copies the plan names; the
  /// engine removes it when the import ends. Nil when nothing was copied.
  var folder: String?
  var profiles: [Profile]
  /// Arc's and Dia's link rules, app-wide and in the source's order, each
  /// opening links in a Space of `profiles`. Nil when the source has none.
  var linkRules: [LinkRule]?

  /// A link rule, by the profile and name of the Space it opens links in.
  struct LinkRule: Codable, Equatable, Sendable {
    /// `ClairLinkRuleStore`'s stored names for the match options.
    enum Match: String, Codable, Sendable {
      case contains, prefix, domain
    }

    var match: Match
    var text: String
    /// A `Profile.sourceKey` of this plan.
    var profile: String
    /// The name its Space came over with.
    var space: String
  }

  /// One profile of the source, and where it goes.
  struct Profile: Codable, Equatable, Sendable {
    /// The source's key for it, such as its profile folder "Profile 6".
    var sourceKey: String
    /// The name the source gives it, which labels its row.
    var sourceName: String
    var destination: Destination
    var spaces: [Space] = []
    var favorites: [ImportItem] = []
    /// The bookmarks bar's contents, then the other bookmarks, with no
    /// folder added around them. Nil when the profile has none.
    var bookmarks: [ImportBookmark]?
    var history: History?
    var favicons: Favicons?
    /// Chrome's last session, which the engine reads.
    var session: Session?
    var extensions: [Extension] = []
    /// What the reader left out, and why; the summary lists these with the
    /// engine's own.
    var skipped: [ImportSkip] = []
  }

  /// The Clair profile a source profile goes to (browser-import "Where
  /// profiles go").
  enum Destination: Codable, Equatable, Sendable {
    /// An existing profile, by ID, as Clair's only profile for Safari.
    case profile(String)
    /// The profile of this name, which the engine creates when Clair has
    /// none.
    case named(String)
  }

  struct Space: Codable, Equatable, Sendable {
    var name: String
    var icon: String?
    var pinned: [ImportItem] = []
    var today: [ImportItem] = []
    /// Its place in the source's order of Spaces, whichever profiles they
    /// use, when that isn't the plan's order: a Clair export's.
    var position: Int?
  }

  enum History: Codable, Equatable, Sendable {
    /// A private copy of a Chromium `History` database.
    case chromiumDB(String)
    /// Safari's exported `History.json`.
    case safariJSON(String)
  }

  enum Favicons: Codable, Equatable, Sendable {
    /// A private copy of a Chromium `Favicons` database.
    case chromiumDB(String)
    /// The private folder holding a Clair export's `icons.json` and `icons/`.
    case iconFiles(String)
  }

  struct Session: Codable, Equatable, Sendable {
    /// A private copy of the profile's `Sessions` folder.
    var chromiumSessions: String
    /// The Space its tabs go to, named after the source profile.
    var space: String
  }

  struct Extension: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var enabled: Bool
    var pinned: Bool
    /// The installed version's manifest, as JSON text: the engine installs
    /// without a prompt only while the store's version asks for no more
    /// than it.
    var manifest: String?
    /// True to install it only when the store's extension of that ID has this
    /// name, which the user was shown. Nil for one read from a browser on this
    /// Mac, whose name can be in another language than the store gives.
    var checksName: Bool?

    init(id: String, name: String, enabled: Bool, pinned: Bool, manifest: String? = nil) {
      self.id = id
      self.name = name
      self.enabled = enabled
      self.pinned = pinned
      self.manifest = manifest
    }
  }

  // MARK: Names Clair gives

  /// The name a profile or Space gets when the source gave it none.
  static let unnamedName = String(
    localized: "Imported", bundle: #bundle,
    comment: "The name an import gives a profile or Space that had none in the old browser. It's kept as its name.")
  /// The name a folder gets when the source gave it none.
  static let unnamedFolderName = String(
    localized: "Folder", bundle: #bundle,
    comment: "The name an import gives a folder that had none in the old browser. It's kept as the folder's name.")
  /// The name a Space read from Arc or Dia gets when it had none.
  static let unnamedSpaceName = String(
    localized: "Space", bundle: #bundle,
    comment: "The name an import from Arc or Dia gives a Space that had none there. It's kept as the Space's name.")

  /// The plan with a name, in the language shown, for every profile, Space
  /// and folder the source left unnamed, so the engine's English fallbacks
  /// are never reached.
  func namingTheUnnamed() -> ImportPlan {
    var plan = self
    for index in plan.profiles.indices {
      if case .named(let name) = plan.profiles[index].destination, name.isEmpty {
        plan.profiles[index].destination = .named(Self.unnamedName)
      }
      for space in plan.profiles[index].spaces.indices {
        var named = plan.profiles[index].spaces[space]
        if named.name.isEmpty {
          named.name = Self.unnamedName
        }
        named.pinned = named.pinned.map(Self.namingFolders)
        named.today = named.today.map(Self.namingFolders)
        plan.profiles[index].spaces[space] = named
      }
      plan.profiles[index].favorites = plan.profiles[index].favorites.map(Self.namingFolders)
    }
    return plan
  }

  private static func namingFolders(_ item: ImportItem) -> ImportItem {
    guard case .folder(let name, let children) = item else { return item }
    // A name of spaces alone is none: the store keeps names trimmed.
    let isUnnamed = name.allSatisfy(\.isWhitespace)
    return .folder(name: isUnnamed ? unnamedFolderName : name, children: children.map(namingFolders))
  }

  /// The plan as the engine reads it.
  func json() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(self)
  }
}

// The enums encode as one-key objects, `{"profile": "…"}`, as the engine
// reads them, rather than Swift's default `{"profile": {"_0": "…"}}`.
nonisolated extension ImportPlan.Destination {
  private enum CodingKeys: String, CodingKey { case profile, named }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let id = try container.decodeIfPresent(String.self, forKey: .profile) {
      self = .profile(id)
    } else {
      self = .named(try container.decode(String.self, forKey: .named))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .profile(let id): try container.encode(id, forKey: .profile)
    case .named(let name): try container.encode(name, forKey: .named)
    }
  }
}

nonisolated extension ImportPlan.History {
  private enum CodingKeys: String, CodingKey { case chromiumDB, safariJSON }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let path = try container.decodeIfPresent(String.self, forKey: .chromiumDB) {
      self = .chromiumDB(path)
    } else {
      self = .safariJSON(try container.decode(String.self, forKey: .safariJSON))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .chromiumDB(let path): try container.encode(path, forKey: .chromiumDB)
    case .safariJSON(let path): try container.encode(path, forKey: .safariJSON)
    }
  }
}

nonisolated extension ImportPlan.Favicons {
  private enum CodingKeys: String, CodingKey { case chromiumDB, iconFiles }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let path = try container.decodeIfPresent(String.self, forKey: .chromiumDB) {
      self = .chromiumDB(path)
    } else {
      self = .iconFiles(try container.decode(String.self, forKey: .iconFiles))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .chromiumDB(let path): try container.encode(path, forKey: .chromiumDB)
    case .iconFiles(let path): try container.encode(path, forKey: .iconFiles)
    }
  }
}

/// A tab as an import brings it: its URL, its page's title and the custom
/// name and icon the user gave it, if any.
nonisolated struct ImportTab: Codable, Equatable, Sendable {
  var url: String
  var title: String
  var name: String?
  /// One emoji, from a Clair export.
  var icon: String?

  init(url: String, title: String, name: String? = nil, icon: String? = nil) {
    self.url = url
    self.title = title
    self.name = name.flatMap { $0.isEmpty ? nil : $0 }
    self.icon = icon
  }
}

/// A sidebar item: a tab, a split or a folder. Readers may nest folders to any
/// depth and give splits any number of panes; `ImportShape` reduces both to
/// Clair's.
nonisolated indirect enum ImportItem: Codable, Equatable, Sendable {
  case tab(ImportTab)
  /// Panes in order; `ratio` is the leading pane's share of the width. Only a
  /// Clair export's has a name.
  case split(panes: [ImportTab], ratio: Double, name: String? = nil)
  case folder(name: String, children: [ImportItem])

  private enum CodingKeys: String, CodingKey { case tab, split, folder }
  private struct Split: Codable { var panes: [ImportTab]; var ratio: Double; var name: String? }
  private struct Folder: Codable { var name: String; var children: [ImportItem] }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let tab = try container.decodeIfPresent(ImportTab.self, forKey: .tab) {
      self = .tab(tab)
    } else if let split = try container.decodeIfPresent(Split.self, forKey: .split) {
      self = .split(panes: split.panes, ratio: split.ratio, name: split.name)
    } else {
      let folder = try container.decode(Folder.self, forKey: .folder)
      self = .folder(name: folder.name, children: folder.children)
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .tab(let tab): try container.encode(tab, forKey: .tab)
    case .split(let panes, let ratio, let name):
      try container.encode(Split(panes: panes, ratio: ratio, name: name), forKey: .split)
    case .folder(let name, let children): try container.encode(Folder(name: name, children: children), forKey: .folder)
    }
  }

  /// Every tab in it, in order.
  var tabs: [ImportTab] {
    switch self {
    case .tab(let tab): [tab]
    case .split(let panes, _, _): panes
    case .folder(_, let children): children.flatMap(\.tabs)
    }
  }
}

/// A bookmark or a bookmark folder, kept as the source has them.
nonisolated indirect enum ImportBookmark: Codable, Equatable, Sendable {
  case bookmark(title: String, url: String)
  case folder(name: String, children: [ImportBookmark])

  private enum CodingKeys: String, CodingKey { case bookmark, folder }
  private struct Bookmark: Codable { var title: String; var url: String }
  private struct Folder: Codable { var name: String; var children: [ImportBookmark] }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let bookmark = try container.decodeIfPresent(Bookmark.self, forKey: .bookmark) {
      self = .bookmark(title: bookmark.title, url: bookmark.url)
    } else {
      let folder = try container.decode(Folder.self, forKey: .folder)
      self = .folder(name: folder.name, children: folder.children)
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .bookmark(let title, let url): try container.encode(Bookmark(title: title, url: url), forKey: .bookmark)
    case .folder(let name, let children): try container.encode(Folder(name: name, children: children), forKey: .folder)
    }
  }

  /// How many bookmarks it holds, folders not counted.
  var count: Int {
    switch self {
    case .bookmark: 1
    case .folder(_, let children): children.reduce(0) { $0 + $1.count }
    }
  }
}

/// Why something didn't come over. The raw values cross the contract.
nonisolated enum ImportSkipReason: String, Codable, Sendable, CaseIterable {
  /// An extension loaded unpacked or installed from outside the store.
  case notFromWebStore
  /// A theme or an app, which Clair doesn't install.
  case themeOrApp
  /// An extension the destination already has.
  case alreadyInstalled
  /// An extension the store couldn't provide.
  case storeFailed
  /// A sidebar item of a kind Clair has no place for, such as Arc's Easels.
  case unsupportedItem
  /// The source's sidebar couldn't be read: a denied keychain request, a
  /// wrong key or a changed format.
  case sidebarUnreadable
  /// A database copy that failed SQLite's `quick_check`.
  case unreadableData
  /// A page that couldn't be opened as a URL.
  case invalidURL
  /// The whole import: a plan the engine couldn't read, or one sent while
  /// another ran.
  case importFailed

  /// Whether something failed, which the summary lists, rather than was left
  /// out as every import does, or was there already.
  var isFailure: Bool {
    switch self {
    case .storeFailed, .sidebarUnreadable, .unreadableData, .invalidURL, .importFailed: true
    case .notFromWebStore, .themeOrApp, .alreadyInstalled, .unsupportedItem: false
    }
  }
}

nonisolated struct ImportSkip: Codable, Equatable, Sendable {
  var reason: ImportSkipReason
  /// The item's name or URL.
  var name: String
  /// What it is: an `ImportItemKind`'s raw value or `icons`. Nil for a whole
  /// profile or import.
  var kind: String?
  /// The source profile's name; nil for what is the whole source's.
  var profile: String?

  /// The kind of websites' icons, which the summary doesn't count.
  static let icons = "icons"

  init(reason: ImportSkipReason, name: String, kind: String? = nil, profile: String? = nil) {
    self.reason = reason
    self.name = name
    self.kind = kind
    self.profile = profile
  }

  /// A kind of item of a profile that couldn't be read at all.
  static func unreadable(_ kind: ImportItemKind, profile: String? = nil) -> ImportSkip {
    ImportSkip(reason: .unreadableData, name: kind.rawValue, kind: kind.rawValue, profile: profile)
  }

  /// The kinds of item it leaves missing.
  var kinds: [ImportItemKind] {
    if reason == .sidebarUnreadable { return [.spaces, .favorites, .pinnedTabs, .todayTabs] }
    return kind.flatMap(ImportItemKind.init(rawValue:)).map { [$0] } ?? []
  }
}

/// What an import did, as the engine reports it at the end.
nonisolated struct ImportSummary: Codable, Equatable, Sendable {
  /// A count for each kind of item.
  struct Counts: Codable, Equatable, Sendable {
    var spaces = 0
    var favorites = 0
    var pinnedTabs = 0
    var todayTabs = 0
    var bookmarks = 0
    var history = 0
    var extensions = 0
    var linkRules = 0

    var isEmpty: Bool { self == Counts() }
  }

  /// What came over.
  var imported = Counts()
  /// What was skipped because the destination already had it ("Importing
  /// again").
  var alreadyInClair = Counts()
  var skipped: [ImportSkip] = []

  init(imported: Counts = Counts(), alreadyInClair: Counts = Counts(), skipped: [ImportSkip] = []) {
    self.imported = imported
    self.alreadyInClair = alreadyInClair
    self.skipped = skipped
  }

  init(json: Data) throws {
    self = try JSONDecoder().decode(ImportSummary.self, from: json)
  }
}

/// The pass every reader's trees go through before they're in a plan, so they
/// fit what Clair shows: splits hold two panes side by side, pinned folders
/// nest `ClairMaxFolderDepth` deep, and Today tabs and favorites hold no
/// folders at all.
nonisolated enum ImportShape {
  /// A Space's pinned section, whose folders are `depth` deep: folders keep
  /// their nesting down to the deepest Clair allows. A deeper one comes right
  /// after that one, named with its path from there ("G / H"); if it holds
  /// only folders, it doesn't come over itself.
  static func pinned(_ items: [ImportItem], depth: Int = 1) -> [ImportItem] {
    items.flatMap { item -> [ImportItem] in
      guard case .folder(let name, let children) = item else { return tabsAndSplits(item) }
      guard depth < ClairMaxFolderDepth else {
        return [.folder(name: name, children: ownItems(children))] + deeper(children, path: [name])
      }
      return [.folder(name: name, children: pinned(children, depth: depth + 1))]
    }
  }

  /// Today tabs or favorites: a folder's contents take its place.
  static func flat(_ items: [ImportItem]) -> [ImportItem] {
    items.flatMap { item -> [ImportItem] in
      if case .folder(_, let children) = item {
        return flat(children)
      }
      return tabsAndSplits(item)
    }
  }

  /// The tabs and splits of a folder that can hold no folders.
  private static func ownItems(_ children: [ImportItem]) -> [ImportItem] {
    children.flatMap { child -> [ImportItem] in
      if case .folder = child { return [] }
      return tabsAndSplits(child)
    }
  }

  /// The folders in a folder that can hold none, at any depth, each named
  /// with its path after `path`.
  private static func deeper(_ children: [ImportItem], path: [String]) -> [ImportItem] {
    children.flatMap { child -> [ImportItem] in
      guard case .folder(let name, let grandchildren) = child else { return [] }
      let path = path + [name]
      let own = ownItems(grandchildren)
      let nested = deeper(grandchildren, path: path)
      let holdsOnlyFolders = own.isEmpty && !nested.isEmpty
      return (holdsOnlyFolders ? [] : [.folder(name: path.joined(separator: " / "), children: own)]) + nested
    }
  }

  /// A tab as it is; a split of two as a split, its ratio kept in (0, 1); a
  /// split of one or of three or more panes as its panes, in order.
  private static func tabsAndSplits(_ item: ImportItem) -> [ImportItem] {
    switch item {
    case .tab:
      return [item]
    case .split(let panes, let ratio, let name):
      guard panes.count == 2 else { return panes.map(ImportItem.tab) }
      let clamped = ratio.isFinite && ratio > 0 && ratio < 1 ? ratio : 0.5
      return [.split(panes: panes, ratio: clamped, name: name)]
    case .folder(_, let children):
      return flat(children)
    }
  }
}
