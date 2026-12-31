// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Observation

/// Whether a source browser runs, and asking it to quit; a fake in tests.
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
/// and reports its progress and summary. The import dialog and a later
/// onboarding dialog share it.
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
    guard case .success(let plan) = made, let json = try? plan.namingTheUnnamed().json() else {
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

/// The import's steps and state: choose a source, allow access to it when
/// macOS protects its data, tick its profiles, tick its store extensions,
/// then the import's progress and its summary. It knows nothing of the
/// window, so the import dialog and a later onboarding dialog can both
/// present it.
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
    var isTicked = true
    /// Whether it blocks ads, as Clair does by itself.
    var isAdBlocker: Bool { AdBlockingExtensions.ids.contains(extensionInfo.id) }
  }

  static let readingPhase = "reading"
  static let chooseTitle = String(
    localized: "Import from your old browser", bundle: #bundle,
    comment: "Title of the import dialog's first step, which lists the browsers to import from.")
  static let chooseMessage = String(
    localized: "Import everything you need from your old browser to hit the ground running with Clair.",
    bundle: #bundle, comment: "Message of the import dialog's first step.")
  static let profilesMessage = String(
    localized: "Select the profiles you want to import.", bundle: #bundle,
    comment: "The import dialog, above the list of the old browser's profiles.")
  static let extensionsTitle = String(
    localized: "Import your extensions", bundle: #bundle, comment: "Title of the import dialog's extensions step.")
  static let extensionsMessage = String(
    localized: "Pick the extensions to install. You can add more later from the Chrome Web Store.", bundle: #bundle,
    comment: "Message of the import dialog's extensions step. Keep Chrome Web Store as it is.")
  static let diaNote = String(
    localized: "Choose Allow when your Mac asks to let Clair use “Dia Safe Storage” from your keychain.",
    bundle: #bundle,
    comment:
      """
        Note in the import dialog when importing from Dia. “Dia Safe Storage” is the keychain item's name and Allow \
        the button macOS shows: keep them as macOS shows them.
        """
  )
  nonisolated static let wrongFile = String(
    localized: "This file isn't a Safari export. Choose the .zip Safari saved, or the folder it unpacks to.",
    bundle: #bundle, comment: "Error in the import dialog when the file chosen for Safari isn't Safari's export.")
  static let summaryTitle = String(
    localized: "Import Complete", bundle: #bundle,
    comment: "Title of the import dialog's last step, above what was imported.")
  static let failedTitle = String(
    localized: "Import Failed", bundle: #bundle,
    comment: "Title of the import dialog's last step when nothing could be imported.")
  private static let continueTitle = String(
    localized: "Continue", bundle: #bundle, comment: "Button in the import dialog. Goes to the next step.")
  /// Where Safari's export goes when Clair has several profiles.
  static let safariProfileName = "Safari"

  /// The sources on this Mac, in the first step's order.
  let sources: [any ImportSource]
  private(set) var step: Step = .choose
  /// The selected card.
  var selectedIndex = 0
  private(set) var rows: [Row] = []
  private(set) var extensionRows: [ExtensionRow] = []
  /// The user's ticks, by extension ID, for this source's details: kept while
  /// an extension leaves the step because its profile was unticked.
  private var extensionChoices: [String: Bool] = [:]
  /// The source with the file the user chose, once it checked out.
  private var chosen: (any ImportSource)?
  /// Why the chosen file was refused.
  private(set) var fileError: String?
  /// The check of the file last chosen, for tests to wait on.
  @ObservationIgnored private(set) var fileTask: Task<Void, Never>?
  /// Whether Clair's settings come over, from a source that has them.
  var importsSettings = true
  /// Whether the step says that they replace the user's, as they don't in
  /// onboarding, where the user has chosen none.
  @ObservationIgnored var saysSettingsAreReplaced = false
  /// Gives Clair the settings that came over.
  @ObservationIgnored var applySettings: @MainActor (ClairSettings) -> Void
  /// Whether this import has.
  private(set) var appliedSettings = false
  /// Whether the selected source is running, so the step asks to quit it.
  private(set) var isSourceRunning = false
  private(set) var progress: Double = 0
  private(set) var phase = ImportFlow.readingPhase
  private(set) var summary: ImportSummary?
  /// The import running, for tests to wait on.
  @ObservationIgnored private(set) var importTask: Task<Void, Never>?
  /// Asks the user to allow access to a protected source's folder, with an
  /// open panel, and answers whether they did. Without it, access is
  /// taken as allowed, as in tests.
  @ObservationIgnored var requestAccess: (@MainActor (_ folder: URL, _ source: any ImportSource, _ done: @escaping @MainActor (Bool) -> Void) -> Void)?

  /// Asks whether an ad blocker the user ticked comes over. Without it, each
  /// does, as in tests.
  @ObservationIgnored var confirmAdBlocker: (@MainActor (_ answer: @escaping @MainActor (Bool) -> Void) -> Void)?
  /// Whether the user answered to import one all the same: this import asks no
  /// more.
  @ObservationIgnored private var importsAdBlockers = false
  /// The ad blocker last asked about, for the list to come back to: on the
  /// import dialog's card, the question takes the list's place.
  @ObservationIgnored private(set) var askedExtensionID: String?

  @ObservationIgnored private let host: any ClairHost
  @ObservationIgnored private let coordinator: ImportCoordinator
  @ObservationIgnored private let apps: any ImportAppWatcher
  /// Each profile's store extensions, read when the second step shows.
  @ObservationIgnored private var extensionsByProfile: [String: [ImportPlan.Extension]] = [:]

  init(
    host: any ClairHost, environment: ImportEnvironment,
    apps: any ImportAppWatcher = WorkspaceAppWatcher(), sources: [any ImportSource]? = nil,
    applySettings: @escaping @MainActor (ClairSettings) -> Void = { _ in }
  ) {
    self.host = host
    self.applySettings = applySettings
    self.sources = sources ?? ImportSources.present(environment)
    coordinator = ImportCoordinator(host: host, environment: environment)
    self.apps = apps
    apps.onChange = { [weak self] in self?.refreshRunning() }
  }

  var source: any ImportSource { chosen ?? sources[min(selectedIndex, sources.count - 1)] }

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
    chosen = nil
    fileError = nil
    importsSettings = true
    listProfiles()
    step = .details
    refreshRunning()
  }

  /// The source's profiles and their extensions, all ticked.
  private func listProfiles() {
    let sourceProfiles = source.profiles()
    rows = sourceProfiles.map { Row(profile: $0) }
    extensionsByProfile = Dictionary(
      uniqueKeysWithValues: sourceProfiles.map { ($0.key, source.storeExtensions(profileKeys: [$0.key])) })
    extensionRows = []
    extensionChoices = [:]
  }

  /// Back: the extensions step goes to the profiles, the profiles to the
  /// first step, the source still selected.
  func back() {
    switch step {
    case .details:
      fileTask?.cancel()
      chosen = nil
      step = .choose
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
    if ticked, extensionRows[index].isAdBlocker, !importsAdBlockers, let confirmAdBlocker {
      // Written although it's unticked already, so that its checkbox, which the
      // click has ticked, is drawn again.
      extensionRows[index].isTicked = false
      askedExtensionID = extensionRows[index].extensionInfo.id
      confirmAdBlocker { [weak self] imports in
        guard let self, imports else { return }
        importsAdBlockers = true
        setTicked(true, extensionAt: index)
      }
      return
    }
    extensionRows[index].isTicked = ticked
    extensionChoices[extensionRows[index].extensionInfo.id] = ticked
  }

  private var tickedKeys: [String] { rows.filter(\.isTicked).map(\.profile.key) }

  /// The ticked profiles' store extensions, each once.
  private var offeredExtensions: [ImportPlan.Extension] {
    var seen: Set<String> = []
    return tickedKeys.flatMap { extensionsByProfile[$0] ?? [] }.filter { seen.insert($0.id).inserted }
  }

  /// Checks the file the user dropped or chose, off the main thread, since it
  /// may have to be unpacked, then lists what it holds.
  func chooseFile(_ url: URL) {
    guard step == .details, needsFile else { return }
    let source = self.source
    fileTask?.cancel()
    fileTask = Task { [weak self] in
      let checked = await Task.detached { Result { try source.taking(url) } }.value
      guard let self, !Task.isCancelled, step == .details, needsFile, self.source.id == source.id else { return }
      switch checked {
      case .success(let source):
        chosen = source
        fileError = nil
        listProfiles()
      case .failure(let error):
        fileError = (error as? ImportFileError)?.message
      }
    }
  }

  /// Whether the step needs the exported file before it can import.
  var needsFile: Bool { source.requirement == .exportFile && chosen == nil }

  /// What the default button does on the second and extensions steps.
  enum DetailsAction: Equatable {
    case chooseFile
    case quitSource
    case continueToExtensions
    case importNow
  }

  var detailsAction: DetailsAction {
    if step == .details, needsFile { return .chooseFile }
    if isSourceRunning { return .quitSource }
    if step == .details, !offeredExtensions.isEmpty { return .continueToExtensions }
    return .importNow
  }

  /// Whether the default button can be pressed: a profile must be ticked.
  var canProceed: Bool {
    step != .details || needsFile || !tickedKeys.isEmpty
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
    // Each starts ticked but for the ad blockers; what the user chose for one
    // stays so, even if it left the step for a while because its profile was
    // unticked.
    extensionRows = offeredExtensions.map {
      var row = ExtensionRow(extensionInfo: $0)
      row.isTicked = extensionChoices[$0.id] ?? !row.isAdBlocker
      return row
    }
    askedExtensionID = nil
    step = .extensions
  }

  /// Asks the running source to quit. Its own confirmations still apply, so
  /// the step changes only once it has quit.
  func quitSource() {
    apps.terminate(source.bundleID)
  }

  private func refreshRunning() {
    // An exported file's data comes from the file, so the app may keep
    // running, as Clair itself does.
    isSourceRunning = source.requirement != .exportFile && apps.isRunning(source.bundleID)
  }

  /// Where each ticked profile goes (browser-import "Where profiles go"):
  /// the Clair profile of its name; Safari's into Clair's only profile when
  /// there's one, else "Safari".
  private var destinations: [String: ImportPlan.Destination] {
    let clairProfiles = host.profiles
    return Dictionary(
      uniqueKeysWithValues: rows.filter(\.isTicked).map { row -> (String, ImportPlan.Destination) in
        if source.fillsOnlyProfile {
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
    let importing = source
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
      guard let self else { return }
      self.summary = summary
      if importsSettings, !failed, let settings = importing.settings {
        applySettings(settings)
        appliedSettings = true
      }
      step = .summary
    }
  }

  // MARK: Words

  var title: String {
    switch step {
    case .choose: Self.chooseTitle
    case .details:
      String(
        localized: "Import from \(source.name)", bundle: #bundle,
        comment:
          "Title of the import dialog's second step. The placeholder is the old browser's name, such as Arc or Safari.")
    case .extensions: Self.extensionsTitle
    case .importing:
      String(
        localized: "Importing your data from \(source.name)…", bundle: #bundle,
        comment:
          """
            Title of the import dialog while importing. The placeholder is the old browser's name, such as Arc or \
            Safari.
            """
      )
    case .summary: failed ? Self.failedTitle : Self.summaryTitle
    }
  }

  var defaultButtonTitle: String? {
    switch step {
    case .choose: Self.continueTitle
    case .details, .extensions:
      switch detailsAction {
      case .chooseFile:
        String(
          localized: "Choose File…", bundle: #bundle,
          comment: "Button in the import dialog. Opens a panel to choose the file Safari or Clair exported.")
      case .quitSource:
        String(
          localized: "Quit \(source.name)", bundle: #bundle,
          comment:
            """
              Button in the import dialog. Quits the old browser, which must be closed to import from it. The \
              placeholder is its name, such as Arc.
              """
        )
      case .continueToExtensions: Self.continueTitle
      case .importNow:
        String(localized: "Import", bundle: #bundle, comment: "Button in the import dialog. Starts importing.")
      }
    case .importing: nil
    case .summary:
      String(localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes.")
    }
  }

  /// Said while the source runs.
  var quitNotice: String? {
    (step == .details || step == .extensions) && isSourceRunning && !needsFile
      ? String(
        localized: "Quit \(source.name) to import from it.", bundle: #bundle,
        comment: "Note in the import dialog while the old browser runs. The placeholder is its name, such as Arc.")
      : nil
  }

  /// Dia's keychain note, above the columns.
  var privacyNote: String? {
    if case .keychain = source.requirement { return Self.diaNote }
    return nil
  }

  /// What the progress line says.
  var phaseText: String {
    switch phase {
    case Self.readingPhase:
      String(
        localized: "Reading \(source.name)…", bundle: #bundle,
        comment:
          """
            The import dialog's progress line while reading the old browser's data. The placeholder is its name, such \
            as Arc.
            """
      )
    case "profiles":
      String(localized: "Creating profiles…", bundle: #bundle, comment: "The import dialog's progress line.")
    case "sidebar":
      String(localized: "Adding Spaces and tabs…", bundle: #bundle, comment: "The import dialog's progress line.")
    case "bookmarks":
      String(localized: "Adding bookmarks…", bundle: #bundle, comment: "The import dialog's progress line.")
    case "history":
      String(localized: "Adding history…", bundle: #bundle, comment: "The import dialog's progress line.")
    case "favicons":
      String(
        localized: "Adding icons…", bundle: #bundle,
        comment: "The import dialog's progress line, while adding websites' icons.")
    case "extensions":
      String(localized: "Installing extensions…", bundle: #bundle, comment: "The import dialog's progress line.")
    default:
      String(localized: "Importing…", bundle: #bundle, comment: "The import dialog's progress line.")
    }
  }

  /// Whether nothing came over because the import, or each of its profiles,
  /// couldn't run (browser-import "Importing and its summary").
  var failed: Bool {
    guard let summary else { return false }
    return summary.imported.isEmpty && summary.alreadyInClair.isEmpty
      && summary.skipped.contains { $0.reason == .importFailed && $0.kind == nil }
  }

  /// The summary's lines, each with its symbol: a count per kind imported,
  /// in the second step's order and with its icon, or a dash for a kind that
  /// failed whole, then what was already in Clair, with a checkmark; or, when
  /// the import failed, a line saying so.
  var summaryRows: [(symbol: String, text: String)] {
    guard let summary else { return [] }
    if failed {
      return [
        (
          "exclamationmark.triangle",
          String(
            localized: "Clair couldn't import your data from \(source.name). Try again.", bundle: #bundle,
            comment:
              "The import dialog's summary when nothing could be imported. The placeholder is the old browser's name.")
        )
      ]
    }
    var rows: [(symbol: String, text: String)] = []
    let failed = failedKinds
    for kind in Self.summaryKinds where source.items.contains(kind) || failed.contains(kind) {
      rows.append((kind.symbol, failed.contains(kind) ? Self.dash(kind) : Self.count(summary.imported, of: kind)))
    }
    if appliedSettings {
      rows.append((ImportItemKind.settings.symbol, ImportItemKind.settings.title))
    } else if failed.contains(.settings) {
      rows.append((ImportItemKind.settings.symbol, Self.dash(.settings)))
    }
    let already = Self.summaryKinds.compactMap { kind -> String? in
      summary.alreadyInClair[keyPath: Self.countPath(of: kind)] == 0
        ? nil : Self.count(summary.alreadyInClair, of: kind)
    }
    if !already.isEmpty {
      // Each language's own list separators.
      let list = already.formatted(.list(type: .and, width: .narrow))
      rows.append(
        (
          "checkmark",
          String(
            localized: "Already in Clair: \(list)", bundle: #bundle,
            comment: """
              The import dialog's summary, after what was imported. The placeholder is a list of counts of what \
              Clair had already, such as “2 Spaces, 14 bookmarks”.
              """)
        ))
    }
    return rows
  }

  /// The kinds something of failed and nothing of came over or was in Clair
  /// already.
  private var failedKinds: Set<ImportItemKind> {
    guard let summary else { return [] }
    let kinds = Set(summary.skipped.filter(\.reason.isFailure).flatMap(\.kinds))
    return kinds.filter { kind in
      guard kind != .settings else { return true }
      let path = Self.countPath(of: kind)
      let hasInstalled = kind == .extensions && summary.skipped.contains { $0.reason == .alreadyInstalled }
      return summary.imported[keyPath: path] == 0 && summary.alreadyInClair[keyPath: path] == 0 && !hasInstalled
    }
  }

  private static func dash(_ kind: ImportItemKind) -> String {
    String(
      localized: "– \(kind.title)", bundle: #bundle,
      comment: """
        The import dialog's summary: a kind of item that failed to come over, with a dash where the others have their \
        count, such as “– History”. The placeholder is the kind.
        """)
  }

  static let failuresTitle = String(
    localized: "Couldn't be imported", bundle: #bundle,
    comment: "The import dialog's summary: above the list of what failed to come over.")

  /// What failed to come over, each once, for the list under the counts. None
  /// when the whole import failed, which says so itself.
  var failureRows: [(symbol: String, text: String)] {
    guard let summary, !failed else { return [] }
    var seen: Set<String> = []
    return summary.skipped.filter(\.reason.isFailure).map(Self.failure).filter { seen.insert($0.text).inserted }
  }

  private static func failure(_ skip: ImportSkip) -> (symbol: String, text: String) {
    let kind = skip.kind.flatMap(ImportItemKind.init(rawValue:))
    switch skip.reason {
    case .storeFailed, .invalidURL:
      // An extension's name or a page's address, as it is.
      return (kind?.symbol ?? "globe", skip.name)
    case .sidebarUnreadable:
      return (
        ImportItemKind.spaces.symbol,
        String(
          localized: "Spaces and tabs", bundle: #bundle,
          comment: "The import dialog's summary, in the list of what failed: everything in the old browser's sidebar.")
      )
    default:
      break
    }
    let what: String
    let symbol: String
    if let kind {
      (what, symbol) = (kind.title, kind.symbol)
    } else if skip.kind == ImportSkip.icons {
      what = String(
        localized: "Website icons", bundle: #bundle,
        comment: "The import dialog's summary, in the list of what failed: the icons of the imported tabs' websites.")
      symbol = "photo"
    } else {
      return (
        "person.crop.circle",
        String(
          localized: "Everything from “\(skip.profile ?? skip.name)”", bundle: #bundle,
          comment: "The import dialog's summary, in the list of what failed. The placeholder is a profile's name.")
      )
    }
    guard let profile = skip.profile else { return (symbol, what) }
    return (
      symbol,
      String(
        localized: "\(what) from “\(profile)”", bundle: #bundle,
        comment: """
          The import dialog's summary, in the list of what failed, such as “History from “Work””. The placeholders are \
          a kind of item and a profile's name.
          """)
    )
  }

  /// The kinds the summary counts, in the second step's order.
  private static let summaryKinds: [ImportItemKind] = [
    .spaces, .favorites, .pinnedTabs, .todayTabs, .bookmarks, .history, .extensions, .linkRules,
  ]

  private static func countPath(of kind: ImportItemKind) -> KeyPath<ImportSummary.Counts, Int> {
    switch kind {
    case .spaces: \.spaces
    case .favorites: \.favorites
    case .pinnedTabs: \.pinnedTabs
    case .todayTabs: \.todayTabs
    case .bookmarks: \.bookmarks
    case .history: \.history
    case .extensions: \.extensions
    case .linkRules: \.linkRules
    case .settings: preconditionFailure("Settings aren't counted")
    }
  }

  /// One kind's count as a phrase, "1 bookmark" or "1,234 bookmarks": each
  /// is one lookup, whose plural forms are in the catalog.
  private static func count(_ counts: ImportSummary.Counts, of kind: ImportItemKind) -> String {
    let count = counts[keyPath: countPath(of: kind)]
    return switch kind {
    case .spaces:
      String(
        localized: "\(count) Spaces", bundle: #bundle,
        comment:
          """
            How many Spaces, beside a profile in Settings › Profiles and in the import dialog's summary. The \
            placeholder is that number.
            """
      )
    case .favorites:
      String(
        localized: "\(count) favorites", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many favorites it brought, or Clair had already. The placeholder is that \
            number.
            """
      )
    case .pinnedTabs:
      String(
        localized: "\(count) pinned tabs", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many pinned tabs it brought, or Clair had already. The placeholder is \
            that number.
            """
      )
    case .todayTabs:
      String(
        localized: "\(count) Today tabs", bundle: #bundle,
        comment: """
          The import dialog's summary: how many unpinned tabs it brought, or Clair had already. Today is the \
          sidebar's section of unpinned tabs. The placeholder is that number.
          """)
    case .bookmarks:
      String(
        localized: "\(count) bookmarks", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many bookmarks it brought, or Clair had already. The placeholder is that \
            number.
            """
      )
    case .history:
      String(
        localized: "\(count) history entries", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many history entries it brought, or Clair had already. The placeholder is \
            that number.
            """
      )
    case .extensions:
      String(
        localized: "\(count) extensions", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many extensions it brought, or Clair had already. The placeholder is that \
            number.
            """
      )
    case .linkRules:
      String(
        localized: "\(count) link rules", bundle: #bundle,
        comment:
          """
            The import dialog's summary: how many link rules it brought, or Clair had already. The placeholder is that \
            number.
            """
      )
    case .settings: ImportItemKind.settings.title
    }
  }

  /// The summary's lines' text.
  var summaryLines: [String] { summaryRows.map(\.text) }
}
