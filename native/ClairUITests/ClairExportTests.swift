// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// The export's files, and reading them back (data-export, browser-import
/// "Clair's export file").
struct ClairExportTests {
  /// A folder of the test's own, removed with it.
  final class Scratch {
    let url: URL
    init() throws {
      url = FileManager.default.temporaryDirectory.appending(path: "ClairExportTests-\(UUID().uuidString)")
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func folder(_ name: String) throws -> URL {
      let folder = url.appending(path: name, directoryHint: .isDirectory)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return folder
    }
  }

  /// The export version 1 wrote. Never edited: users have files like it.
  static let version1 = ImportFixture.directory.appending(path: "Clair Export 1")

  let scratch: Scratch

  init() throws { scratch = try Scratch() }

  private func source(_ url: URL) throws -> ClairExportSource {
    let source = ClairExportSource(temporaryDirectory: try scratch.folder("tmp"))
    return try #require(try source.taking(url) as? ClairExportSource)
  }

  private func plan(_ source: ClairExportSource, profiles: Set<String>? = nil) throws -> ImportPlan {
    let work = try ImportWorkFolder.create(in: scratch.url)
    return try source.makePlan(
      ImportContext(destinations: [:], folder: work, keychain: FixedKeychain(secret: Data()), profiles: profiles))
  }

  private func refusal(_ url: URL) -> String? {
    do {
      _ = try source(url)
      return nil
    } catch {
      return (error as? ImportFileError)?.message
    }
  }

  private func tab(_ name: String, icon: String? = nil, named: String? = nil) -> ImportTab {
    ImportTab(url: "https://\(name.lowercased()).example/", title: name, name: named, icon: icon)
  }

  // MARK: Reading

  @Test func version1StillReads() throws {
    let source = try source(Self.version1)
    #expect(source.items == ImportItemKind.allCases)
    #expect(source.profiles().map(\.name) == ["Personal", "Work"])
    let plan = try plan(source)
    let personal = plan.profiles[0]
    #expect(plan.profiles.map(\.destination) == [.named("Personal"), .named("Work")])
    #expect(personal.favorites == [.tab(tab("Mail", icon: "📮"))])
    #expect(personal.spaces.map(\.position) == [0, 2])
    #expect(plan.profiles[1].spaces.map(\.position) == [1])
    #expect(personal.spaces[0].icon == "🏠")
    #expect(
      personal.spaces[0].pinned == [
        .folder(
          name: "Trip",
          children: [.folder(name: "Flights", children: [.tab(tab("Flights", icon: "✈️", named: "Seats"))])]),
        .split(panes: [tab("Map"), tab("Notes")], ratio: 0.6, name: "Plan"),
      ])
    #expect(personal.spaces[0].today == [.tab(tab("Pie", icon: "🍎", named: "Recipe"))])
    // Safari's special folders are a Clair user's own.
    #expect(
      personal.bookmarks == [
        .folder(name: "Favorites", children: [.bookmark(title: "Q & A <1>", url: "https://a.example/?x=1&y=2")]),
        .folder(name: "Reading List", children: [.bookmark(title: "Later", url: "https://later.example/")]),
      ])
    #expect(personal.extensions.map(\.name) == ["Dark Reader"])
    #expect(
      plan.linkRules == [
        ImportPlan.LinkRule(match: .domain, text: "work.example", profile: "Work", space: "Office"),
        ImportPlan.LinkRule(match: .contains, text: "travel.example", profile: "Personal", space: "Travel"),
      ])
    guard case .safariJSON(let history) = personal.history, case .iconFiles(let icons) = personal.favicons else {
      Issue.record("no history or icons")
      return
    }
    #expect(FileManager.default.fileExists(atPath: history))
    #expect(FileManager.default.fileExists(atPath: icons + "/icons.json"))
    #expect(FileManager.default.fileExists(atPath: icons + "/icons/1.png"))
  }

  @Test func anUntickedProfileStaysOutWithItsRules() throws {
    let plan = try plan(source(Self.version1), profiles: ["Personal"])
    #expect(plan.profiles.map(\.sourceKey) == ["Personal"])
    #expect(plan.linkRules?.map(\.text) == ["travel.example"])
  }

  /// A copy of the version 1 export with `clair.json` changed.
  private func changed(_ change: (inout [String: Any]) -> Void) throws -> URL {
    let copy = scratch.url.appending(path: UUID().uuidString)
    try FileManager.default.copyItem(at: Self.version1, to: copy)
    let file = copy.appending(path: "clair.json")
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    change(&json)
    try JSONSerialization.data(withJSONObject: json).write(to: file)
    return copy
  }

  @Test func anotherFileIsRefused() throws {
    #expect(refusal(ImportFixture.safariFolder) == ClairExportSource.wrongFile)
    let text = scratch.url.appending(path: "notes.zip")
    try Data("hi".utf8).write(to: text)
    #expect(refusal(text) == ClairExportSource.wrongFile)
    #expect(refusal(try changed { $0["profiles"] = "damaged" }) == ClairExportSource.wrongFile)
    #expect(refusal(try changed { $0["format"] = "other" }) == ClairExportSource.wrongFile)
  }

  /// Whatever else a newer version changed, it's the version that's said.
  @Test func aNewerExportAsksForAnUpdate() throws {
    let newer = try changed {
      $0["version"] = 2
      $0["profiles"] = "changed"
    }
    #expect(refusal(newer) == ClairExportSource.newerFile)
  }

  /// The rest still comes over, and the summary says what didn't.
  @Test func aDamagedPartIsReported() throws {
    let copy = try changed { _ in }
    for file in ["settings.json", "Personal/extensions.json"] {
      try Data("damaged".utf8).write(to: copy.appending(path: file))
    }
    try Data([0xFF, 0xFE, 0xFF]).write(to: copy.appending(path: "Personal/Bookmarks.html"))
    let source = try source(copy)
    #expect(!source.items.contains(.settings))
    let skipped = try plan(source).profiles[0].skipped
    #expect(skipped.flatMap(\.kinds) == [.bookmarks, .extensions, .settings])
    #expect(skipped.map(\.profile) == ["Personal", "Personal", nil])
  }

  @Test func aHistoryThatCantBeCopiedLeavesTheRest() throws {
    let copy = try changed { _ in }
    let history = copy.appending(path: "Personal/History.json")
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: history.path)
    let personal = try plan(source(copy)).profiles[0]
    #expect(personal.history == nil)
    #expect(personal.skipped.flatMap(\.kinds) == [.history])
    #expect(personal.spaces.count == 2 && personal.bookmarks?.isEmpty == false && personal.favicons != nil)
  }

  @Test func aFieldFromLaterIsIgnored() throws {
    #expect(refusal(try changed { $0["later"] = ["a": 1] }) == nil)
  }

  /// A file from someone else can't bring in one from outside itself.
  @Test func linksAndPathsOutOfTheExportAreLeftOut() throws {
    let secret = scratch.url.appending(path: "secret.json")
    try Data(#"{"history":[]}"#.utf8).write(to: secret)
    let copy = try changed { _ in }
    let history = copy.appending(path: "Personal/History.json")
    try FileManager.default.removeItem(at: history)
    try FileManager.default.createSymbolicLink(at: history, withDestinationURL: secret)
    #expect(try plan(source(copy)).profiles[0].history == nil)

    for folder in ["..", "Personal/../Work", ""] {
      let outside = try changed { json in
        var profiles = json["profiles"] as! [[String: Any]]
        profiles[0]["folder"] = folder
        json["profiles"] = profiles
      }
      #expect(refusal(outside) == ClairExportSource.wrongFile, "\(folder)")
    }
  }

  /// The extensions step lists an extension once, by the first name the file
  /// gives it, so that's the one the store's has to have in every profile: a
  /// file can't show one name and install by another.
  @Test func anExtensionIsCheckedAgainstTheNameShown() throws {
    let copy = try changed { _ in }
    for (folder, name) in [("Personal", "Dark Reader"), ("Work", "What It Really Is")] {
      let list = ClairExport.Extensions(
        extensions: [.init(id: "abc", name: name, enabled: true, pinned: false, manifest: "{}")])
      try JSONEncoder().encode(list).write(to: copy.appending(path: "\(folder)/extensions.json"))
    }
    let source = try source(copy)
    #expect(source.storeExtensions(profileKeys: ["Personal", "Work"]).map(\.name) == ["Dark Reader"])
    let both = try plan(source).profiles.flatMap(\.extensions)
    #expect(both.map(\.name) == ["Dark Reader", "Dark Reader"])
    #expect(both.allSatisfy { $0.checksName == true })
    // Alone, the other's own name is what was shown.
    #expect(try plan(source, profiles: ["Work"]).profiles[0].extensions.map(\.name) == ["What It Really Is"])
  }

  @Test func anIconThatIsntOneEmojiIsDropped() throws {
    let copy = try changed { json in
      var profiles = json["profiles"] as! [[String: Any]]
      profiles[0]["favorites"] = [["tab": ["url": "https://mail.example/", "title": "Mail", "icon": "text"]]]
      json["profiles"] = profiles
    }
    #expect(try plan(source(copy)).profiles[0].favorites == [.tab(tab("Mail"))])
  }

  // MARK: Writing

  /// A snapshot as the engine gives it, its files in `folder`.
  private func snapshot(in folder: URL) throws -> ExportSnapshot {
    for index in 0..<2 {
      let icons = folder.appending(path: "\(index)/icons")
      try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
      try Data(#"{"icons":[]}"#.utf8).write(to: folder.appending(path: "\(index)/icons.json"))
    }
    let history = folder.appending(path: "0/History.json")
    try Data(#"{"history":[]}"#.utf8).write(to: history)
    return ExportSnapshot(
      version: 1,
      profiles: [
        .init(
          id: "Default", name: "Me / Myself",
          spaces: [
            ImportPlan.Space(
              name: "Home", icon: "🏠",
              pinned: [
                .folder(name: "Trip", children: [.tab(tab("Hotel", icon: "🏨", named: "Stay"))]),
                .split(panes: [tab("Map"), tab("Notes")], ratio: 0.4, name: "Plan"),
              ], today: [.tab(tab("News"))], position: 0),
            ImportPlan.Space(name: "Home", position: 2),
          ],
          favorites: [.tab(tab("Mail"))],
          bookmarks: [
            .folder(name: "Read \"this\" & <that>", children: [.bookmark(title: "é", url: "https://x.example/?a=1&b=2")]),
            .bookmark(title: "", url: "https://y.example/"),
          ],
          extensions: [ImportPlan.Extension(id: "abc", name: "Dark Reader", enabled: false, pinned: true, manifest: "{}")],
          history: history.path, iconFiles: folder.appending(path: "0").path),
        .init(
          id: "Profile 1", name: "Work", spaces: [ImportPlan.Space(name: "Office", position: 1)], favorites: [],
          bookmarks: [], extensions: [], iconFiles: folder.appending(path: "1").path),
      ],
      linkRules: [.init(match: .prefix, text: "https://a.example/", profile: "Default", space: 1)])
  }

  @Test func aZipReadsBackAsItWasWritten() throws {
    let contents = try scratch.folder("contents")
    let snapshot = try snapshot(in: scratch.folder("snapshot"))
    var settings = ClairSettings()
    settings.locationBar = .sidebar
    try ClairExportWriter.write(snapshot, settings: settings, clairVersion: "1.2.3", into: contents)
    let zip = scratch.url.appending(path: "Clair Export.zip")
    try ClairExportWriter.archive(contents, to: zip, in: scratch.folder("work"))

    let mode = try FileManager.default.attributesOfItem(atPath: zip.path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
    let entries = SafariExport.zipEntries(zip)
    #expect(entries.contains("Me - Myself/Bookmarks.html"))
    #expect(!entries.contains { $0.contains("__MACOSX") || $0.hasPrefix("/") })

    let read = try source(zip)
    #expect(read.settings == settings)
    let plan = try plan(read)
    for (planned, exported) in zip2(plan.profiles, snapshot.profiles) {
      #expect(planned.destination == .named(exported.name))
      #expect(planned.spaces == exported.spaces)
      #expect(planned.favorites == exported.favorites)
      #expect(planned.bookmarks ?? [] == exported.bookmarks)
      #expect(planned.extensions.map(\.name) == exported.extensions.map(\.name))
      #expect(planned.extensions.map(\.manifest) == exported.extensions.map(\.manifest))
      #expect(planned.extensions.map(\.pinned) == exported.extensions.map(\.pinned))
      #expect(planned.extensions.map(\.enabled) == exported.extensions.map(\.enabled))
      #expect((planned.history != nil) == (exported.history != nil))
    }
    #expect(
      plan.linkRules == [
        ImportPlan.LinkRule(match: .prefix, text: "https://a.example/", profile: "Me - Myself", space: "Home")
      ])
  }

  private func zip2<A, B>(_ a: [A], _ b: [B]) -> [(A, B)] {
    #expect(a.count == b.count)
    return Array(Swift.zip(a, b))
  }

  /// The unpacked .zip goes with the last use of the file.
  @Test func nothingUnpackedIsLeft() throws {
    let contents = try scratch.folder("contents")
    try ClairExportWriter.write(
      snapshot(in: scratch.folder("snapshot")), settings: ClairSettings(), clairVersion: nil, into: contents)
    let zip = scratch.url.appending(path: "a.zip")
    try ClairExportWriter.archive(contents, to: zip, in: scratch.folder("work"))
    let temporary = try scratch.folder("tmp")
    do {
      let source = try source(zip)
      #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path).count == 1)
      _ = source.items
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path).isEmpty)
  }

  @Test func aFailureLeavesTheEarlierFile() throws {
    let zip = scratch.url.appending(path: "a.zip")
    try Data("earlier".utf8).write(to: zip)
    #expect(throws: (any Error).self) {
      try ClairExportWriter.archive(
        scratch.url.appending(path: "missing"), to: zip, in: scratch.folder("work"))
    }
    #expect(try Data(contentsOf: zip) == Data("earlier".utf8))
  }

  @Test func anEarlierFileIsReplaced() throws {
    let zip = scratch.url.appending(path: "a.zip")
    try Data("earlier".utf8).write(to: zip)
    let contents = try scratch.folder("contents")
    try Data("{}".utf8).write(to: contents.appending(path: "clair.json"))
    try ClairExportWriter.archive(contents, to: zip, in: scratch.folder("work"))
    #expect(SafariExport.zipEntries(zip) == ["clair.json"])
    #expect(try FileManager.default.attributesOfItem(atPath: zip.path)[.posixPermissions] as? Int == 0o600)
  }

  @Test func eachProfileGetsAFolderOfItsOwn() {
    #expect(
      ClairExport.folderNames(for: ["Work", "work", "a/b:c", "..", " ", "clair.json", "Work 2", "仕事"])
        == ["Work", "work 2", "a-b-c", "-.", "Profile", "clair.json 2", "Work 2 2", "仕事"])
    // One name to a volume that ignores case, though not in lowercase.
    #expect(ClairExport.folderNames(for: ["Σ", "ς", "ß", "SS"]) == ["Σ", "ς 2", "ß", "SS 2"])
    let long = ClairExport.folderNames(for: [String(repeating: "👨‍👩‍👧‍👦", count: 90)])[0]
    #expect(long.utf8.count <= 200 && !long.isEmpty)
  }
}

/// Clair's settings in an export (data-export "Settings in an export",
/// browser-import "Settings from a Clair export").
@MainActor
struct ClairSettingsTests {
  let host = FakeHost()
  let defaults: UserDefaults
  let suite = "ClairSettingsTests-\(UUID().uuidString)"
  let store: ClairSettingsStore

  init() throws {
    defaults = try #require(UserDefaults(suiteName: suite))
    store = ClairSettingsStore(host: host, defaults: defaults, developerMode: .fake(defaults))
  }

  private func fixture() throws -> ClairSettings {
    try JSONDecoder().decode(
      ClairSettings.self, from: Data(contentsOf: ClairExportTests.version1.appending(path: "settings.json")))
  }

  /// Every setting of the version 1 file, none at its default, comes back
  /// from the Clair that took it.
  @Test func everySettingComesBack() throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    var settings = try fixture()
    settings.blockLists?.enabled = [try #require(host.blockLists.first).listID]
    #expect(store.current != settings)
    store.apply(settings)
    #expect(store.current == settings)
    #expect(host.blockListsWereChosen)
  }

  @Test func sitesAreAddedAndTheFilesChoiceWins() throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    host.setContentBlockingExcluded(true, forSite: "mine.example")
    store.developerMode.add(on: ["mine.example"], off: [])
    var settings = ClairSettings()
    settings.sites = ClairSettings.Sites(
      adBlockingOff: ["theirs.example", "not a site", "a.example/path"], developerModeOff: ["mine.example"])
    store.apply(settings)
    #expect(Set(host.contentBlockingExcludedSites) == ["mine.example", "theirs.example"])
    #expect(store.developerMode.sites.isEmpty)
    #expect(store.developerMode.offSites == ["mine.example"])
  }

  @Test func whatTheFileLacksOrCantBeStays() throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    let before = store.current
    let odd = #"{"locationBar":"bottom","closesUnpinnedTabsAfterHours":5,"spaceShortcut":"option","showsFullURL":"yes"}"#
    store.apply(try JSONDecoder().decode(ClairSettings.self, from: Data(odd.utf8)))
    #expect(store.current == before)
    let sites = #"{"sites":{"adBlockingOff":["a.example"],"developerModeOn":42}}"#
    store.apply(try JSONDecoder().decode(ClairSettings.self, from: Data(sites.utf8)))
    #expect(host.contentBlockingExcludedSites == ["a.example"])
  }

  /// So that onboarding still adds the regional lists of the new Mac's
  /// language.
  @Test func listsNobodyChoseStayDefaults() throws {
    defer { defaults.removePersistentDomain(forName: suite) }
    var settings = ClairSettings()
    settings.blockLists = .init(enabled: host.blockLists.prefix(1).map(\.listID), chosen: false)
    store.apply(settings)
    #expect(!host.blockListsWereChosen)
    #expect(host.enabledBlockListIDs == host.blockLists.prefix(1).map(\.listID))
  }

  /// A new preference has to be exported, or named here as left out, with the
  /// reason.
  @Test func everyPreferenceIsExportedOrLeftOut() throws {
    let leftOut: Set<String> = [
      // This Mac's windows.
      SidebarPreferences.widthKey, SidebarPreferences.hiddenKey, PinsPreferences.collapsedKey,
      // What was already shown to the user of this Mac.
      PinsPreferences.favoritesHintKey, DownloadsTipPreference.key, "ClairLastRunVersion",
      // Whether this Mac syncs. Another turns it on by itself.
      SyncController.preferenceKey,
      // What this Mac has still to delete from iCloud.
      CloudKitTransport.leftoversKey,
      // Info.plist's, not a preference.
      UpdateConfiguration.nonOfficialPackageKey,
    ]
    let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "ClairUI")
    var keys: Set<String> = []
    let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
    for case let file as URL in files where file.pathExtension == "swift" {
      for match in try String(contentsOf: file, encoding: .utf8).matches(of: /static let \w*[kK]ey = "(Clair\w+)"/) {
        keys.insert(String(match.1))
      }
    }
    #expect(keys.count > 15)
    #expect(keys == ClairSettings.exportedKeys.union(leftOut))
  }
}
