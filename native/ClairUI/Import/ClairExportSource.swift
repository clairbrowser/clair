// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation

/// A Clair export as a source of the import: the .zip Clair › Export Clair
/// Data… saves, or the folder it unpacks to (browser-import "Clair's export
/// file"). The file may come from someone else, so nothing in it is trusted:
/// only the files an export has are read, never through a link, and what they
/// say goes through the checks every plan does.
nonisolated struct ClairExportSource: ImportSource {
  static let intro = String(
    localized: "Follow these steps to bring your data from another Mac, or from a file you saved earlier.", bundle: #bundle,
    comment: "Import from Clair: the text above the numbered steps for exporting Clair's data and adding the file.")
  static let steps = [
    String(
      localized: "On the Mac with your data, open Clair.", bundle: #bundle,
      comment: "Import from Clair: step 1 of exporting Clair's data. The Mac may be this one or another."),
    String(
      localized: "Choose Clair › Export Clair Data… and save the file.", bundle: #bundle,
      comment: """
        Import from Clair: step 2 of exporting Clair's data. Clair is the app's menu, and Export Clair Data… the menu \
        item's title: use its translation.
        """),
    String(
      localized: "Move the .zip file to this Mac and add it below.", bundle: #bundle,
      comment: "Import from Clair: step 3, using the drop area below the steps."),
  ]
  static let panelMessage = String(
    localized: "Choose the .zip Clair saved, or the folder it unpacks to.", bundle: #bundle,
    comment: "Import from Clair: the message of the file panel that picks the file another copy of Clair exported.")
  static let wrongFile = String(
    localized: "This file isn't a Clair export. Choose the .zip Clair saved, or the folder it unpacks to.",
    bundle: #bundle, comment: "Error in the import dialog when the file chosen for Clair isn't Clair's export.")
  static let newerFile = String(
    localized: "A newer version of Clair made this file. Update Clair, then try again.", bundle: #bundle,
    comment: "Error in the import dialog when the file chosen was exported by a Clair newer than this one.")

  /// Where the chosen file is unpacked.
  let temporaryDirectory: URL
  var file: ClairExportFile?

  init(temporaryDirectory: URL, file: ClairExportFile? = nil) {
    self.temporaryDirectory = temporaryDirectory
    self.file = file
  }

  var id: String { "clair" }
  var name: String { "Clair" }
  var bundleID: String { DefaultBrowser.bundleIdentifier }
  var requirement: ImportRequirement { .exportFile }
  /// Always: its data comes from a file.
  var isPresent: Bool { true }
  var accessFolder: URL? { nil }
  var settings: ClairSettings? { file?.settings }

  var fileWords: ImportFileWords? { ImportFileWords(intro: Self.intro, steps: Self.steps, panelMessage: Self.panelMessage) }

  func taking(_ url: URL) throws -> any ImportSource {
    ClairExportSource(
      temporaryDirectory: temporaryDirectory, file: try ClairExportFile(url, temporaryDirectory: temporaryDirectory))
  }

  /// What the file holds.
  var items: [ImportItemKind] {
    guard let file else { return [] }
    let spaces = file.export.profiles.flatMap(\.spaces)
    let holds: [ImportItemKind: Bool] = [
      .spaces: !spaces.isEmpty,
      .favorites: file.export.profiles.contains { !$0.favorites.isEmpty },
      .pinnedTabs: spaces.contains { !$0.pinned.isEmpty },
      .todayTabs: spaces.contains { !$0.today.isEmpty },
      .bookmarks: file.contents.contains { !$0.bookmarks.isEmpty },
      .history: file.contents.contains { $0.history != nil },
      .extensions: file.contents.contains { !$0.extensions.isEmpty },
      .linkRules: file.export.linkRules?.isEmpty == false,
      .settings: file.settings != nil,
    ]
    return ImportItemKind.allCases.filter { holds[$0] == true }
  }

  func profiles() -> [ImportSourceProfile] {
    (file?.export.profiles ?? []).map {
      ImportSourceProfile(key: $0.folder, name: $0.name, profileName: $0.name)
    }
  }

  func storeExtensions(profileKeys: [String]) -> [ImportPlan.Extension] {
    guard let file else { return [] }
    var seen: Set<String> = []
    return zip(file.export.profiles, file.contents).filter { profileKeys.contains($0.0.folder) }
      .flatMap(\.1.extensions).filter { seen.insert($0.id).inserted }
  }

  func makePlan(_ context: ImportContext) throws -> ImportPlan {
    guard let file else { throw ImportFileError(message: Self.wrongFile) }
    var profiles: [ImportPlan.Profile] = []
    // The names the extensions step showed, one for each ID: a file could give
    // an extension another name in each profile.
    let shown = Dictionary(
      storeExtensions(profileKeys: self.profiles().map(\.key).filter { context.profiles?.contains($0) ?? true })
        .map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    for (index, (profile, contents)) in zip(file.export.profiles, file.contents).enumerated()
    where context.profiles?.contains(profile.folder) ?? true {
      let copies = try context.folder.subfolder("\(index)")
      var planned = ImportPlan.Profile(
        sourceKey: profile.folder, sourceName: profile.name,
        destination: context.destinations[profile.folder] ?? .named(profile.name))
      planned.spaces = profile.spaces.enumerated().map { place, space in
        ImportPlan.Space(
          name: space.name, icon: Self.emoji(space.icon), pinned: ImportShape.pinned(Self.cleaned(space.pinned)),
          today: ImportShape.flat(Self.cleaned(space.today)), position: space.position ?? place)
      }
      planned.favorites = ImportShape.flat(Self.cleaned(profile.favorites))
      planned.bookmarks = contents.bookmarks.isEmpty ? nil : contents.bookmarks
      planned.skipped = contents.unreadable.map { .unreadable($0, profile: profile.name) }
      // What can't be copied is missing by itself, and the rest comes over.
      do {
        if let history = contents.history {
          planned.history = try ImportWorkFolder.copy(history, into: copies).map { .safariJSON($0.path) }
        }
      } catch {
        planned.skipped.append(.unreadable(.history, profile: profile.name))
      }
      do {
        if let list = contents.iconList, try ImportWorkFolder.copy(list, into: copies) != nil {
          let icons = try context.folder.subfolder("\(index)/\(ClairExport.iconFolderName)")
          for icon in contents.icons {
            try ImportWorkFolder.copy(icon, into: icons)
          }
          planned.favicons = .iconFiles(copies.path)
        }
      } catch {
        planned.skipped.append(
          ImportSkip(reason: .unreadableData, name: "Icons", kind: ImportSkip.icons, profile: profile.name))
      }
      planned.extensions = contents.extensions.filter { context.extensions?.contains($0.id) ?? true }.map {
        var checked = $0
        checked.name = shown[$0.id] ?? $0.name
        checked.checksName = true
        return checked
      }
      profiles.append(planned)
    }
    if file.hasUnreadableSettings, !profiles.isEmpty {
      profiles[0].skipped.append(.unreadable(.settings))
    }
    var plan = ImportPlan(source: id, sourceName: name, folder: context.folder.url.path, profiles: profiles)
    let rules = (file.export.linkRules ?? []).compactMap { rule -> ImportPlan.LinkRule? in
      guard let profile = profiles.first(where: { $0.sourceKey == rule.profile }),
        profile.spaces.indices.contains(rule.space)
      else { return nil }
      return ImportPlan.LinkRule(
        match: rule.match, text: rule.text, profile: rule.profile, space: profile.spaces[rule.space].name)
    }
    plan.linkRules = rules.isEmpty ? nil : rules
    return plan
  }

  /// An icon when it's one emoji, as the user can choose.
  private static func emoji(_ icon: String?) -> String? {
    guard let icon, icon.count == 1, let character = icon.first, EmojiIcon.isEmoji(character) else { return nil }
    return icon
  }

  private static func cleaned(_ items: [ImportItem]) -> [ImportItem] {
    items.map { item in
      switch item {
      case .tab(let tab): .tab(cleaned(tab))
      case .split(let panes, let ratio, let name): .split(panes: panes.map(cleaned), ratio: ratio, name: name)
      case .folder(let name, let children): .folder(name: name, children: cleaned(children))
      }
    }
  }

  private static func cleaned(_ tab: ImportTab) -> ImportTab {
    ImportTab(url: tab.url, title: tab.title, name: tab.name, icon: emoji(tab.icon))
  }
}

/// A chosen export, read and checked. It holds the private folder a .zip was
/// unpacked to, and removes it when nothing uses it any more.
nonisolated final class ClairExportFile: Sendable {
  /// What a profile's folder has, in `export.profiles`' order.
  struct Contents: Sendable {
    var bookmarks: [ImportBookmark] = []
    var extensions: [ImportPlan.Extension] = []
    var history: URL?
    var iconList: URL?
    var icons: [URL] = []
    /// The kinds whose file is there and doesn't read.
    var unreadable: [ImportItemKind] = []
  }

  let export: ClairExport
  let settings: ClairSettings?
  /// Whether the export has settings that don't read.
  let hasUnreadableSettings: Bool
  let contents: [Contents]
  private let unpacked: ImportWorkFolder?

  /// Throws an `ImportFileError` for a file that isn't an export this Clair
  /// reads.
  init(_ url: URL, temporaryDirectory: URL) throws {
    let wrong = ImportFileError(message: ClairExportSource.wrongFile)
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { throw wrong }
    var folder = url
    var work: ImportWorkFolder?
    if !isDirectory.boolValue {
      // Its list first, so that a large .zip of something else isn't unpacked.
      guard
        SafariExport.zipEntries(url).contains(where: { ($0 as NSString).lastPathComponent == ClairExport.fileName }),
        let made = try? ImportWorkFolder.create(in: temporaryDirectory)
      else { throw wrong }
      work = made
      do {
        try SafariExport.unzip(url, into: made.url)
      } catch {
        made.remove()
        throw wrong
      }
      folder = made.url
    }
    do {
      let read = try Self.read(folder)
      export = read.export
      settings = read.settings
      hasUnreadableSettings = read.hasUnreadableSettings
      contents = read.contents
      unpacked = work
    } catch {
      work?.remove()
      throw error as? ImportFileError ?? wrong
    }
  }

  deinit { unpacked?.remove() }

  private static func read(_ folder: URL) throws -> (
    export: ClairExport, settings: ClairSettings?, hasUnreadableSettings: Bool, contents: [Contents]
  ) {
    guard let root = root(in: folder), let list = file([ClairExport.fileName], in: root) else {
      throw ImportFileError(message: ClairExportSource.wrongFile)
    }
    let decoder = JSONDecoder()
    let data = try Data(contentsOf: list)
    let header = try decoder.decode(ClairExport.Header.self, from: data)
    guard header.format == ClairExport.format, header.version >= 1 else {
      throw ImportFileError(message: ClairExportSource.wrongFile)
    }
    guard header.version <= ClairExport.currentVersion else {
      throw ImportFileError(message: ClairExportSource.newerFile)
    }
    let export = try decoder.decode(ClairExport.self, from: data)
    let folders = export.profiles.map(\.folder)
    guard !folders.isEmpty, Set(folders).count == folders.count, folders.allSatisfy(isName) else {
      throw ImportFileError(message: ClairExportSource.wrongFile)
    }
    let settingsFile = file([ClairExport.settingsName], in: root)
    let settings = settingsFile.flatMap { try? decoder.decode(ClairSettings.self, from: Data(contentsOf: $0)) }
    let contents = folders.map { folder -> Contents in
      var contents = Contents()
      if let bookmarks = file([folder, ClairExport.bookmarksName], in: root) {
        if let html = try? String(contentsOf: bookmarks, encoding: .utf8) {
          contents.bookmarks = BookmarksHTML.parse(html, isSafaris: false)
        } else {
          contents.unreadable.append(.bookmarks)
        }
      }
      if let extensions = file([folder, ClairExport.extensionsName], in: root) {
        if let list = try? decoder.decode(ClairExport.Extensions.self, from: Data(contentsOf: extensions)) {
          contents.extensions = list.extensions
        } else {
          contents.unreadable.append(.extensions)
        }
      }
      contents.history = file([folder, ClairExport.historyName], in: root)
      contents.iconList = file([folder, ClairExport.iconListName], in: root)
      let icons = root.appending(path: folder).appending(path: ClairExport.iconFolderName)
      contents.icons = ((try? FileManager.default.contentsOfDirectory(atPath: icons.path)) ?? []).sorted()
        .compactMap { file([folder, ClairExport.iconFolderName, $0], in: root) }
      return contents
    }
    return (export, settings, settingsFile != nil && settings == nil, contents)
  }

  /// The folder with `clair.json`: `folder`, or the one folder in it, as when
  /// the user zipped an unpacked export again.
  private static func root(in folder: URL) -> URL? {
    if file([ClairExport.fileName], in: folder) != nil { return folder }
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    return names.first { file([$0, ClairExport.fileName], in: folder) != nil }.map { folder.appending(path: $0) }
  }

  /// Whether `name` is one folder's or file's own name.
  private static func isName(_ name: String) -> Bool {
    !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\0")
  }

  /// The file at `path` in `folder`, when it's a regular one and no part of
  /// the path is a link, which could lead out of the export.
  private static func file(_ path: [String], in folder: URL) -> URL? {
    var url = folder
    for (index, name) in path.enumerated() {
      guard isName(name) else { return nil }
      url.append(path: name)
      let type = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
      guard type == (index == path.count - 1 ? .typeRegular : .typeDirectory) else { return nil }
    }
    return url
  }
}
