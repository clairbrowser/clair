// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Observation

/// Whether a source browser runs, and asking it to quit (design D14); a fake
/// in tests.
@MainActor
protocol ImportAppWatcher: AnyObject {
  func isRunning(_ bundleID: String) -> Bool
  /// Asks the app to quit, as its own Quit command does.
  func terminate(_ bundleID: String)
  /// Called whenever an app launches or quits.
  var onChange: (() -> Void)? { get set }
}

/// `NSWorkspace`'s running apps and their launch and quit notifications.
@MainActor
final class WorkspaceAppWatcher: ImportAppWatcher {
  var onChange: (() -> Void)?
  nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

  init() {
    let center = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
      observers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { self?.onChange?() }
        })
    }
  }

  deinit {
    for observer in observers {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
  }

  func isRunning(_ bundleID: String) -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
  }

  func terminate(_ bundleID: String) {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
      app.terminate()
    }
  }
}

/// Runs an import: makes the plan off the main thread, hands it to the engine
/// and reports its progress and summary (design D1). The import dialog and a
/// later onboarding dialog share it.
@MainActor
final class ImportCoordinator {
  let host: any ClairHost
  let environment: ImportEnvironment

  init(host: any ClairHost, environment: ImportEnvironment) {
    self.host = host
    self.environment = environment
  }

  /// Reads `source` into a plan for `destinations` and applies it. `progress`
  /// gets the fraction done and the phase; the summary includes what the
  /// reader skipped.
  func run(
    _ source: any ImportSource, destinations: [String: ImportPlan.Destination], profiles: Set<String>? = nil,
    extensions: Set<String>? = nil, progress: @escaping @MainActor (Double, String) -> Void
  ) async -> ImportSummary {
    progress(0, ImportFlow.readingPhase)
    let environment = environment
    let made = await Task.detached { () -> Result<ImportPlan, any Error> in
      let folder: ImportWorkFolder
      do {
        folder = try ImportWorkFolder.create(in: environment.temporaryDirectory)
      } catch {
        return .failure(error)
      }
      do {
        let context = ImportContext(
          destinations: destinations, folder: folder, keychain: environment.keychain, profiles: profiles,
          extensions: extensions)
        return .success(try source.makePlan(context))
      } catch {
        folder.remove()
        return .failure(error)
      }
    }.value
    guard case .success(let plan) = made, let json = try? plan.json() else {
      return ImportSummary(skipped: [ImportSkip(reason: .importFailed, name: source.name)])
    }
    let readerSkips = plan.profiles.flatMap(\.skipped)
    return await withCheckedContinuation { continuation in
      host.applyImportPlan(json) { fraction, phase in
        MainActor.assumeIsolated { progress(fraction, phase) }
      } completion: { data in
        MainActor.assumeIsolated {
          var summary = (try? ImportSummary(json: data)) ?? ImportSummary(skipped: [ImportSkip(reason: .importFailed, name: source.name)])
          summary.skipped = readerSkips + summary.skipped
          continuation.resume(returning: summary)
        }
      }
    }
  }
}

/// The import's steps and state (design D9, D14, D15): choose a source, allow
/// access to it when macOS protects its data, tick its profiles, tick its
/// store extensions, then the import's progress and its summary. It knows
/// nothing of the window, so the import dialog and a later onboarding dialog
/// can both present it.
@MainActor
@Observable
final class ImportFlow {
  enum Step: Equatable {
    case choose
    case details
    case extensions
    case importing
    case summary
  }

  /// A profile of the source, ticked or not.
  struct Row: Equatable {
    var profile: ImportSourceProfile
    var isTicked = true
  }

  /// A store extension, ticked or not.
  struct ExtensionRow: Equatable {
    var extensionInfo: ImportPlan.Extension
    var isTicked = false
  }

  static let readingPhase = "reading"
  static let chooseTitle = "Import from your old browser"
  static let chooseMessage = "Import everything you need from your old browser to hit the ground running with Clair."
  static let profilesMessage = "Select the profiles you want to import."
  static let extensionsTitle = "Import your extensions"
  static let extensionsMessage = "Pick the extensions to install. You can add more later from the Chrome Web Store."
  static let diaNote = "Choose Allow when your Mac asks to let Clair use “Dia Safe Storage” from your keychain."
  static let wrongFile = "This file isn't a Safari export. Choose the .zip Safari saved, or the folder it unpacks to."
  static let summaryTitle = "Import Complete"
  /// Where Safari's export goes when Clair has several profiles.
  static let safariProfileName = "Safari"

  /// The sources on this Mac, in the first step's order.
  let sources: [any ImportSource]
  private(set) var step: Step = .choose
  /// The selected card.
  var selectedIndex = 0
  private(set) var rows: [Row] = []
  private(set) var extensionRows: [ExtensionRow] = []
  /// The chosen Safari export, once it checked out.
  private(set) var safariExport: SafariExport?
  /// Why the chosen Safari file was refused.
  private(set) var safariError: String?
  /// Whether the selected source is running, so the step asks to quit it.
  private(set) var isSourceRunning = false
  private(set) var progress: Double = 0
  private(set) var phase = ImportFlow.readingPhase
  private(set) var summary: ImportSummary?
  /// The import running, for tests to wait on.
  @ObservationIgnored private(set) var importTask: Task<Void, Never>?
  /// Asks the user to allow access to a protected source's folder, with an
  /// open panel (D15), and answers whether they did. Without it, access is
  /// taken as allowed, as in tests.
  @ObservationIgnored var requestAccess: (@MainActor (_ folder: URL, _ source: any ImportSource, _ done: @escaping @MainActor (Bool) -> Void) -> Void)?

  @ObservationIgnored private let host: any ClairHost
  @ObservationIgnored private let coordinator: ImportCoordinator
  @ObservationIgnored private let apps: any ImportAppWatcher
  /// Each profile's store extensions, read when the second step shows.
  @ObservationIgnored private var extensionsByProfile: [String: [ImportPlan.Extension]] = [:]

  init(
    host: any ClairHost, environment: ImportEnvironment,
    apps: any ImportAppWatcher = WorkspaceAppWatcher(), sources: [any ImportSource]? = nil
  ) {
    self.host = host
    self.sources = sources ?? ImportSources.present(environment)
    coordinator = ImportCoordinator(host: host, environment: environment)
    self.apps = apps
    apps.onChange = { [weak self] in self?.refreshRunning() }
  }

  var source: any ImportSource { sources[min(selectedIndex, sources.count - 1)] }

  // MARK: Steps

  /// Continue on the first step: a protected source asks for access first.
  func continueToDetails() {
    guard step == .choose, !sources.isEmpty else { return }
    let source = self.source
    guard let folder = source.accessFolder, let requestAccess else {
      showDetails()
      return
    }
    requestAccess(folder, source) { [weak self] allowed in
      guard let self, allowed, self.step == .choose, self.source.id == source.id else { return }
      self.showDetails()
    }
  }

  private func showDetails() {
    let sourceProfiles = source.profiles()
    rows = sourceProfiles.map { Row(profile: $0) }
    extensionsByProfile = Dictionary(
      uniqueKeysWithValues: sourceProfiles.map { ($0.key, source.storeExtensions(profileKeys: [$0.key])) })
    extensionRows = []
    safariExport = nil
    safariError = nil
    step = .details
    refreshRunning()
  }

  /// Back: the extensions step goes to the profiles, the profiles to the
  /// first step, the source still selected.
  func back() {
    switch step {
    case .details: step = .choose
    case .extensions: step = .details
    default: break
    }
  }

  func setTicked(_ ticked: Bool, profileAt index: Int) {
    guard rows.indices.contains(index) else { return }
    rows[index].isTicked = ticked
  }

  func setTicked(_ ticked: Bool, extensionAt index: Int) {
    guard extensionRows.indices.contains(index) else { return }
    extensionRows[index].isTicked = ticked
  }

  private var tickedKeys: [String] { rows.filter(\.isTicked).map(\.profile.key) }

  /// The ticked profiles' store extensions, each once.
  private var offeredExtensions: [ImportPlan.Extension] {
    var seen: Set<String> = []
    return tickedKeys.flatMap { extensionsByProfile[$0] ?? [] }.filter { seen.insert($0.id).inserted }
  }

  /// Checks the Safari file the user dropped or chose.
  func chooseSafariFile(_ url: URL) {
    do {
      safariExport = try SafariExport.check(url)
      safariError = nil
    } catch {
      safariExport = nil
      safariError = Self.wrongFile
    }
  }

  /// Whether the step needs Safari's file before it can import.
  var needsSafariFile: Bool { source.requirement == .exportFile && safariExport == nil }

  /// What the default button does on the second and extensions steps.
  enum DetailsAction: Equatable {
    case chooseFile
    case quitSource
    case continueToExtensions
    case importNow
  }

  var detailsAction: DetailsAction {
    if step == .details, needsSafariFile { return .chooseFile }
    if isSourceRunning { return .quitSource }
    if step == .details, !offeredExtensions.isEmpty { return .continueToExtensions }
    return .importNow
  }

  /// Whether the default button can be pressed: a profile must be ticked.
  var canProceed: Bool {
    step != .details || needsSafariFile || !tickedKeys.isEmpty
  }

  /// Runs the second or extensions step's default button.
  func proceed() {
    guard canProceed else { return }
    switch detailsAction {
    case .chooseFile: break
    case .quitSource: quitSource()
    case .continueToExtensions: showExtensions()
    case .importNow: startImport()
    }
  }

  private func showExtensions() {
    let ticked = Set(extensionRows.filter(\.isTicked).map(\.extensionInfo.id))
    extensionRows = offeredExtensions.map { ExtensionRow(extensionInfo: $0, isTicked: ticked.contains($0.id)) }
    step = .extensions
  }

  /// Asks the running source to quit. Its own confirmations still apply, so
  /// the step changes only once it has quit.
  func quitSource() {
    apps.terminate(source.bundleID)
  }

  private func refreshRunning() {
    // Safari's data comes from a file, so it may keep running.
    isSourceRunning = source.requirement != .exportFile && apps.isRunning(source.bundleID)
  }

  /// Where each ticked profile goes (browser-import "Where profiles go"):
  /// the Clair profile of its name; Safari's into Clair's only profile when
  /// there's one, else "Safari".
  private var destinations: [String: ImportPlan.Destination] {
    let clairProfiles = host.profiles
    return Dictionary(
      uniqueKeysWithValues: rows.filter(\.isTicked).map { row -> (String, ImportPlan.Destination) in
        if source.requirement == .exportFile {
          if clairProfiles.count == 1, let only = clairProfiles.first {
            return (row.profile.key, .profile(only.profileID))
          }
          return (row.profile.key, .named(Self.safariProfileName))
        }
        return (row.profile.key, .named(row.profile.profileName))
      })
  }

  /// Import: reads the source, now that the user asked, and applies the plan.
  func startImport() {
    guard step == .details || step == .extensions, detailsAction == .importNow, canProceed else { return }
    var importing = source
    if var safari = importing as? SafariExportSource {
      safari.export = safariExport
      importing = safari
    }
    let destinations = self.destinations
    let profiles = Set(tickedKeys)
    let extensions = Set(extensionRows.filter(\.isTicked).map(\.extensionInfo.id))
    step = .importing
    progress = 0
    phase = Self.readingPhase
    importTask = Task { [weak self, coordinator] in
      let summary = await coordinator.run(
        importing, destinations: destinations, profiles: profiles, extensions: extensions
      ) { fraction, phase in
        self?.progress = fraction
        self?.phase = phase
      }
      self?.summary = summary
      self?.step = .summary
    }
  }

  // MARK: Words

  var title: String {
    switch step {
    case .choose: Self.chooseTitle
    case .details: "Import from \(source.name)"
    case .extensions: Self.extensionsTitle
    case .importing: "Importing your data from \(source.name)…"
    case .summary: Self.summaryTitle
    }
  }

  var defaultButtonTitle: String? {
    switch step {
    case .choose: "Continue"
    case .details, .extensions:
      switch detailsAction {
      case .chooseFile: "Choose File…"
      case .quitSource: "Quit \(source.name)"
      case .continueToExtensions: "Continue"
      case .importNow: "Import"
      }
    case .importing: nil
    case .summary: "Done"
    }
  }

  /// Said while the source runs.
  var quitNotice: String? {
    (step == .details || step == .extensions) && isSourceRunning && !needsSafariFile
      ? "Quit \(source.name) to import from it." : nil
  }

  /// Dia's keychain note, above the columns.
  var privacyNote: String? {
    if case .keychain = source.requirement { return Self.diaNote }
    return nil
  }

  /// What the progress line says.
  var phaseText: String {
    switch phase {
    case Self.readingPhase: "Reading \(source.name)…"
    case "profiles": "Creating profiles…"
    case "sidebar": "Adding Spaces and tabs…"
    case "bookmarks": "Adding bookmarks…"
    case "history": "Adding history…"
    case "favicons": "Adding icons…"
    case "extensions": "Installing extensions…"
    default: "Importing…"
    }
  }

  /// The summary's lines, each with its symbol: a count per kind imported,
  /// in the second step's order and with its icon, then what was already in
  /// Clair, with a checkmark.
  var summaryRows: [(symbol: String, text: String)] {
    guard let summary else { return [] }
    let kinds: [(ImportItemKind, KeyPath<ImportSummary.Counts, Int>, String, String)] = [
      (.spaces, \.spaces, "Space", "Spaces"),
      (.favorites, \.favorites, "favorite", "favorites"),
      (.pinnedTabs, \.pinnedTabs, "pinned tab", "pinned tabs"),
      (.todayTabs, \.todayTabs, "Today tab", "Today tabs"),
      (.bookmarks, \.bookmarks, "bookmark", "bookmarks"),
      (.history, \.history, "history entry", "history entries"),
      (.extensions, \.extensions, "extension", "extensions"),
    ]
    var rows: [(symbol: String, text: String)] = []
    for (kind, path, one, many) in kinds where source.items.contains(kind) {
      let count = summary.imported[keyPath: path]
      rows.append((kind.symbol, "\(count.formatted()) \(count == 1 ? one : many)"))
    }
    let already = kinds.compactMap { _, path, one, many -> String? in
      let count = summary.alreadyInClair[keyPath: path]
      return count == 0 ? nil : "\(count.formatted()) \(count == 1 ? one : many)"
    }
    if !already.isEmpty {
      rows.append(("checkmark", "Already in Clair: " + already.joined(separator: ", ")))
    }
    return rows
  }

  /// The summary's lines' text.
  var summaryLines: [String] { summaryRows.map(\.text) }

  /// The summary's skipped items, each with why.
  var skippedLines: [String] {
    (summary?.skipped ?? []).map { skip in
      switch skip.reason {
      case .notFromWebStore: "\(skip.name): not from the Chrome Web Store"
      case .themeOrApp: "\(skip.name): a theme or an app"
      case .alreadyInstalled: "\(skip.name): already installed"
      case .storeFailed: "\(skip.name): the Chrome Web Store couldn't provide it"
      case .unsupportedItem: "\(skip.name): Clair has no place for it"
      case .sidebarUnreadable:
        source.requirement == .keychain(service: "Dia Safe Storage")
          ? "\(skip.name) couldn't be read without access to “Dia Safe Storage”, or in this version of \(source.name)"
          : "\(skip.name) couldn't be read"
      case .unreadableData: "\(skip.name): couldn't be read"
      case .invalidURL: "\(skip.name): not a web address"
      case .importFailed: "The import from \(skip.name) couldn't run"
      }
    }
  }
}
