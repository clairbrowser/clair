// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import Security

/// A kind of item an import brings, as the second step lists it
/// (browser-import "What will come over").
nonisolated enum ImportItemKind: String, CaseIterable, Sendable {
  case spaces, favorites, pinnedTabs, todayTabs, bookmarks, history, extensions, linkRules
  /// Clair's own settings, which only a Clair export has.
  case settings

  /// What a browser with a sidebar like Clair's has: everything but Clair's
  /// settings.
  static let ofAnotherBrowser = allCases.filter { $0 != .settings }

  var title: String {
    switch self {
    case .spaces:
      String(
        localized: "Spaces", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .favorites:
      String(
        localized: "Favorites", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .pinnedTabs:
      String(
        localized: "Pinned Tabs", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .todayTabs:
      String(
        localized: "Today Tabs", bundle: #bundle,
        comment:
          """
            The import dialog's list of what the old browser has to import, beside a checkbox. Today is the sidebar's \
            section of unpinned tabs.
            """
      )
    case .bookmarks:
      String(
        localized: "Bookmarks", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .history:
      String(
        localized: "History", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .extensions:
      String(
        localized: "Extensions", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .linkRules:
      String(
        localized: "Link Rules", bundle: #bundle,
        comment: "The import dialog's list of what the old browser has to import, beside a checkbox.")
    case .settings:
      String(
        localized: "Settings", bundle: #bundle,
        comment: """
          The import dialog, importing a file Clair exported: the checkbox that brings Clair's settings, and the \
          summary's line saying that they came over.
          """)
    }
  }

  var symbol: String {
    switch self {
    case .spaces: "square.stack"
    case .favorites: "star"
    case .pinnedTabs: "pin"
    case .todayTabs: "sun.max"
    case .bookmarks: "book"
    case .history: "clock"
    case .extensions: "puzzlepiece.extension"
    case .linkRules: "arrow.triangle.branch"
    case .settings: "gearshape"
    }
  }
}

/// What a source needs before it can import.
nonisolated enum ImportRequirement: Equatable, Sendable {
  case none
  /// Safari and Clair: a file the user exported, which the second step asks
  /// for.
  case exportFile
  /// Dia: its storage key, read from the keychain after Import.
  case keychain(service: String)
}

/// One of the source's profiles: a row of the second step.
nonisolated struct ImportSourceProfile: Equatable, Sendable {
  /// The source's key for it, such as "Profile 6".
  var key: String
  /// What its row reads.
  var name: String
  /// The name of the Clair profile it imports into (for Dia, its first Dia
  /// profile's).
  var profileName: String
}

/// Reads a keychain item's password; a fake in tests.
nonisolated protocol ImportKeychain: Sendable {
  /// The password of the generic password item `service`, or nil when it's
  /// missing or the user denied access.
  func password(service: String) -> Data?
}

/// The login keychain, through `SecItemCopyMatching`, so macOS asks the user
/// and its prompt names Clair.
nonisolated struct SystemKeychain: ImportKeychain {
  func password(service: String) -> Data? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
    return result as? Data
  }
}

/// The keychain with a fixed secret, for the runtime suite's
/// `CLAIR_TEST_DIA_SECRET`.
nonisolated struct FixedKeychain: ImportKeychain {
  let secret: Data
  func password(service: String) -> Data? { secret }
}

/// Where sources look, and the test switches that move them:
/// `CLAIR_TEST_IMPORT_ROOT` stands for the home folder, whose fixtures stand
/// for installed browsers, and `CLAIR_TEST_DIA_SECRET` for the keychain,
/// honoured only in packages package.sh marks as non-official, as the
/// updater's test switches are.
nonisolated struct ImportEnvironment: Sendable {
  static let rootOverrideVariable = "CLAIR_TEST_IMPORT_ROOT"
  static let diaSecretOverrideVariable = "CLAIR_TEST_DIA_SECRET"

  /// The folder sources' paths start from: the home folder.
  var home: URL
  var keychain: any ImportKeychain
  /// Where the import's private folder goes.
  var temporaryDirectory: URL
  /// Whether sources whose data macOS protects ask for access through an
  /// open panel first. Off under `CLAIR_TEST_IMPORT_ROOT`, whose fixtures
  /// nothing protects.
  var asksForAccess: Bool
  /// Whether the app with this bundle ID is installed: a source shows only
  /// when it is, with its icon. Every app is under `CLAIR_TEST_IMPORT_ROOT`.
  var isInstalled: @Sendable (String) -> Bool

  init(
    home: URL, keychain: any ImportKeychain = SystemKeychain(),
    temporaryDirectory: URL = FileManager.default.temporaryDirectory, asksForAccess: Bool = true,
    isInstalled: @escaping @Sendable (String) -> Bool = Self.systemIsInstalled
  ) {
    self.home = home
    self.keychain = keychain
    self.temporaryDirectory = temporaryDirectory
    self.asksForAccess = asksForAccess
    self.isInstalled = isInstalled
  }

  init(infoDictionary: [String: Any], environment: [String: String]) {
    var home = FileManager.default.homeDirectoryForCurrentUser
    var keychain: any ImportKeychain = SystemKeychain()
    var asksForAccess = true
    var isInstalled: @Sendable (String) -> Bool = Self.systemIsInstalled
    if infoDictionary[UpdateConfiguration.nonOfficialPackageKey] as? Bool == true {
      if let root = environment[Self.rootOverrideVariable], !root.isEmpty {
        home = URL(fileURLWithPath: root, isDirectory: true)
        asksForAccess = false
        isInstalled = { _ in true }
      }
      if let secret = environment[Self.diaSecretOverrideVariable], !secret.isEmpty {
        keychain = FixedKeychain(secret: Data(secret.utf8))
      }
    }
    self.init(home: home, keychain: keychain, asksForAccess: asksForAccess, isInstalled: isInstalled)
  }

  /// Whether Launch Services knows an app with this bundle ID.
  static let systemIsInstalled: @Sendable (String) -> Bool = { bundleID in
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
  }

  static var current: ImportEnvironment {
    ImportEnvironment(infoDictionary: Bundle.main.infoDictionary ?? [:], environment: ProcessInfo.processInfo.environment)
  }

  var applicationSupport: URL { home.appending(path: "Library/Application Support", directoryHint: .isDirectory) }
}

/// What making a plan is given once the user clicks Import.
nonisolated struct ImportContext: Sendable {
  /// Each source profile's destination, by its key; a profile missing here
  /// goes to the Clair profile of its name.
  var destinations: [String: ImportPlan.Destination]
  var folder: ImportWorkFolder
  var keychain: any ImportKeychain
  /// The keys of the ticked profiles; nil for all.
  var profiles: Set<String>?
  /// The IDs of the ticked extensions; nil for all.
  var extensions: Set<String>?

  init(
    destinations: [String: ImportPlan.Destination], folder: ImportWorkFolder, keychain: any ImportKeychain,
    profiles: Set<String>? = nil, extensions: Set<String>? = nil
  ) {
    self.destinations = destinations
    self.folder = folder
    self.keychain = keychain
    self.profiles = profiles
    self.extensions = extensions
  }
}

/// A browser Clair imports from.
nonisolated protocol ImportSource: Sendable {
  /// A stable ID, such as "arc", which the plan names.
  var id: String { get }
  var name: String { get }
  /// The app's bundle ID, for its icon and whether it runs.
  var bundleID: String { get }
  /// What the second step lists.
  var items: [ImportItemKind] { get }
  var requirement: ImportRequirement { get }
  /// Whether its app is installed and it has something to import on this
  /// Mac. Reads only what finding it needs.
  var isPresent: Bool { get }
  /// The folder macOS protects, which the user allows Clair to read through
  /// an open panel before anything in it is read; nil when nothing needs
  /// allowing.
  var accessFolder: URL? { get }
  /// Its profiles, the second step's rows. Reads only their names.
  func profiles() -> [ImportSourceProfile]
  /// The store extensions of the profiles with these keys, each once, in
  /// order, for the extensions step (browser-import "Choosing extensions").
  func storeExtensions(profileKeys: [String]) -> [ImportPlan.Extension]
  /// Reads the source and makes the plan. Runs off the main thread; it may
  /// read the keychain.
  func makePlan(_ context: ImportContext) throws -> ImportPlan

  // For a source that takes an exported file.

  /// The source with `url`, the file or folder the user chose, once it has
  /// checked out; throws an `ImportFileError` for another. Runs off the main
  /// thread.
  func taking(_ url: URL) throws -> any ImportSource
  /// The words that ask for the file.
  var fileWords: ImportFileWords? { get }
  /// Whether the file's one profile goes into Clair's only profile, whatever
  /// its name, as Safari's.
  var fillsOnlyProfile: Bool { get }
  /// The Clair settings it has.
  var settings: ClairSettings? { get }
}

/// What the second step says while it asks for an exported file.
nonisolated struct ImportFileWords: Equatable, Sendable {
  var intro: String
  /// The numbered steps under it.
  var steps: [String] = []
  /// The file panel's message.
  var panelMessage: String
}

/// Why a chosen file was refused, in the words the step shows.
nonisolated struct ImportFileError: Error, Equatable {
  var message: String
}

extension ImportSource {
  nonisolated func taking(_ url: URL) throws -> any ImportSource { self }
  nonisolated var fileWords: ImportFileWords? { nil }
  nonisolated var fillsOnlyProfile: Bool { false }
  nonisolated var settings: ClairSettings? { nil }

  /// The app's icon from its bundle ID, or a generic one when it isn't
  /// installed.
  @MainActor var icon: NSImage {
    // Clair's own is this copy's: Launch Services may know another.
    if bundleID == DefaultBrowser.bundleIdentifier { return NSApplication.shared.applicationIconImage }
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
      return NSWorkspace.shared.icon(forFile: url.path)
    }
    return NSImage(systemSymbolName: "globe", accessibilityDescription: nil) ?? NSImage()
  }
}

/// The import's private folder: mode 0700 in the user's temporary directory,
/// holding copies readable by the user alone. The engine removes it when the
/// import ends, and any left by a crash at launch, by its prefix.
nonisolated struct ImportWorkFolder: Sendable {
  static let prefix = "clair-import-"

  let url: URL

  /// Creates a new, empty one.
  static func create(in directory: URL) throws -> ImportWorkFolder {
    let url = directory.appending(path: prefix + UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return ImportWorkFolder(url: url)
  }

  /// A new subfolder, mode 0700.
  func subfolder(_ name: String) throws -> URL {
    let url = self.url.appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    return url
  }

  /// Copies `source`'s contents into `directory` with its name, mode 0600,
  /// and returns the copy; nil when it isn't a file. A symbolic link's target
  /// is copied, not the link, which would still lead to the source's file.
  @discardableResult
  static func copy(_ source: URL, into directory: URL) throws -> URL? {
    let target = source.resolvingSymlinksInPath()
    guard (try? target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
    let copy = directory.appending(path: source.lastPathComponent)
    try FileManager.default.copyItem(at: target, to: copy)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
    return copy
  }

  /// Copies a SQLite database with its `-wal` and `-journal`, so nothing
  /// reads or locks the source's own files. Nil when it doesn't exist.
  static func copyDatabase(_ source: URL, into directory: URL) throws -> URL? {
    guard let copy = try copy(source, into: directory) else { return nil }
    for suffix in ["-wal", "-journal"] {
      try Self.copy(URL(fileURLWithPath: source.path + suffix), into: directory)
    }
    return copy
  }

  /// Copies a folder's files, not its subfolders, into a new 0700 folder of
  /// the same name in `directory`. Nil when it doesn't exist.
  static func copyFolder(_ source: URL, into directory: URL) throws -> URL? {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDirectory), isDirectory.boolValue else {
      return nil
    }
    let copy = directory.appending(path: source.lastPathComponent, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    for file in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isRegularFileKey]) {
      try Self.copy(file, into: copy)
    }
    return copy
  }

  func remove() {
    try? FileManager.default.removeItem(at: url)
  }
}

/// Every source Clair knows, in the first step's order (browser-import
/// "Choosing a browser").
nonisolated enum ImportSources {
  static func all(_ environment: ImportEnvironment) -> [any ImportSource] {
    [
      SafariExportSource(),
      ChromiumFamilySource(.arc, environment: environment),
      ChromiumFamilySource(.dia, environment: environment),
      ChromiumFamilySource(.chrome, environment: environment),
      ClairExportSource(temporaryDirectory: environment.temporaryDirectory),
    ]
  }

  /// The sources with something to import on this Mac.
  static func present(_ environment: ImportEnvironment) -> [any ImportSource] {
    all(environment).filter(\.isPresent)
  }
}
