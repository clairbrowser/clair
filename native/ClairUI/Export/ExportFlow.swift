// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// An export's steps and state (data-export): what to export, the save panel,
/// the progress, and its end. It knows nothing of the window, so the dialog
/// only draws it.
@MainActor
@Observable
final class ExportFlow {
  enum Step: Equatable {
    case options
    case exporting
    case complete
    case failed
  }

  /// What stopped an export, by the name of the profile it was about.
  enum Failure: Equatable, Error {
    case profile(String)
    case bookmarks(String)
    case history(String)
    /// The file, or one it's made from, couldn't be written.
    case disk
    case unknown
  }

  /// A profile, ticked or not.
  struct Row: Equatable {
    var id: String
    var name: String
    var isTicked = true
  }

  private(set) var step: Step = .options
  private(set) var rows: [Row]
  var includesHistory = true
  private(set) var progress: Double = 0
  private(set) var phase = ""
  /// Why the export failed.
  private(set) var failure: Failure?
  /// The file saved, or being saved.
  private(set) var file: URL?
  /// The export running, for tests to wait on.
  @ObservationIgnored private(set) var exportTask: Task<Void, Never>?

  /// Asks where to save, proposing a name; answers nil when the user cancels.
  @ObservationIgnored var chooseDestination: (@MainActor (_ name: String, _ done: @escaping @MainActor (URL?) -> Void) -> Void)?
  /// Answers whether a regular window is open, which the engine reads the
  /// Today tabs through, once one had to be opened. Without it, one is taken
  /// to be.
  @ObservationIgnored var prepareWindow: (@MainActor (_ ready: @escaping @MainActor (Bool) -> Void) -> Void)?

  /// Called as the export ends, whether or not it saved the file.
  @ObservationIgnored var onEnd: (@MainActor () -> Void)?

  @ObservationIgnored private let host: any ClairHost
  @ObservationIgnored private let settings: @MainActor () -> ClairSettings
  @ObservationIgnored private let temporaryDirectory: URL
  @ObservationIgnored private let clairVersion: String?
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let timeZone: TimeZone

  init(
    host: any ClairHost, settings: @escaping @MainActor () -> ClairSettings,
    temporaryDirectory: URL = FileManager.default.temporaryDirectory,
    clairVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
    now: @escaping () -> Date = { Date() }, timeZone: TimeZone = .current
  ) {
    self.host = host
    self.settings = settings
    self.temporaryDirectory = temporaryDirectory
    self.clairVersion = clairVersion
    self.now = now
    self.timeZone = timeZone
    rows = host.profiles.map { Row(id: $0.profileID, name: $0.name) }
  }

  func setTicked(_ ticked: Bool, at index: Int) {
    guard rows.indices.contains(index) else { return }
    rows[index].isTicked = ticked
  }

  var canExport: Bool { step == .options && rows.contains(where: \.isTicked) }

  /// The name the save panel proposes, with the Mac's date.
  var proposedName: String {
    let date = now().formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    return String(
      localized: "Clair Export \(date)", bundle: #bundle,
      comment: """
        The name the save panel proposes for the file Clair exports the user's data to, without its .zip. The \
        placeholder is the date, such as 2026-12-31. It's a file's name: no slash or colon.
        """) + ".zip"
  }

  /// Export…: asks where to save, then exports there.
  func chooseFile() {
    guard canExport, let chooseDestination else { return }
    chooseDestination(proposedName) { [weak self] file in
      guard let self, let file, canExport else { return }
      export(to: file)
    }
  }

  func export(to file: URL) {
    self.file = file
    step = .exporting
    progress = 0
    guard let prepareWindow else {
      run(to: file)
      return
    }
    // Strongly, as the export's task holds it: its dialog may close meanwhile,
    // and the export the user asked for still runs.
    prepareWindow { [self] isOpen in
      guard isOpen else {
        end(with: .unknown)
        return
      }
      run(to: file)
    }
  }

  private func run(to file: URL) {
    let profileIDs = rows.filter(\.isTicked).map(\.id)
    // Strongly, from the start, until it ends.
    exportTask = Task { [self] in
      end(with: await write(profileIDs, to: file))
    }
  }

  private func end(with failure: Failure?) {
    self.failure = failure
    step = failure == nil ? .complete : .failed
    onEnd?()
  }

  /// Reads the profiles into a private folder, which goes at the end, and
  /// writes the file from it. Returns why it couldn't, or nil.
  private func write(_ profileIDs: [String], to file: URL) async -> Failure? {
    guard let work = try? ImportWorkFolder.create(in: temporaryDirectory) else { return .disk }
    defer { work.remove() }
    guard let read = try? work.subfolder("snapshot"), let contents = try? work.subfolder("contents") else {
      return .disk
    }
    let snapshot: Data
    switch await self.snapshot(of: profileIDs, into: read) {
    case .success(let data): snapshot = data
    case .failure(let failure):
      NativeLayer.logger.error("The export couldn't read Clair's data")
      return failure
    }
    phase = Self.writingPhase
    let settings = settings()
    let clairVersion = clairVersion
    let written = await Task.detached {
      Result {
        guard let snapshot = try? JSONDecoder().decode(ExportSnapshot.self, from: snapshot) else {
          throw Failure.unknown
        }
        try ClairExportWriter.write(snapshot, settings: settings, clairVersion: clairVersion, into: contents)
        try ClairExportWriter.archive(contents, to: file, in: work.url)
      }
    }.value
    if case .failure(let error) = written {
      NativeLayer.logger.error("The export couldn't be written: \(error.localizedDescription, privacy: .public)")
      return error as? Failure ?? .disk
    }
    progress = 1
    return nil
  }

  private func snapshot(of profileIDs: [String], into folder: URL) async -> Result<Data, Failure> {
    await withCheckedContinuation { continuation in
      host.makeExportSnapshot(ofProfiles: profileIDs, includingHistory: includesHistory, intoFolder: folder) {
        [weak self] fraction, phase in
        MainActor.assumeIsolated {
          // The rest is the file's writing.
          self?.progress = fraction * 0.9
          self?.phase = phase
        }
      } completion: { [rows] data, problem, profileID in
        guard let data else {
          let name = rows.first { $0.id == profileID }?.name
          continuation.resume(returning: .failure(Self.failure(problem, of: name)))
          return
        }
        continuation.resume(returning: .success(data))
      }
    }
  }

  /// The engine's `problem`, as ClairHost.h lists them, of the profile named
  /// `name`.
  nonisolated private static func failure(_ problem: String?, of name: String?) -> Failure {
    switch (problem, name) {
    case ("profile", let name?): .profile(name)
    case ("bookmarks", let name?): .bookmarks(name)
    case ("history", let name?): .history(name)
    case ("disk", _): .disk
    default: .unknown
    }
  }

  // MARK: Words

  static let writingPhase = "writing"

  static let message = String(
    localized: "Save your Spaces, tabs, bookmarks and settings to a file you can import into Clair on any Mac.",
    bundle: #bundle, comment: "Message of the dialog that exports the user's data from Clair to a file.")
  static let privacyNote = String(
    localized: "The file isn't encrypted, so keep it somewhere safe. Passwords and sign-ins aren't included.",
    bundle: #bundle, comment: "The export dialog, under its options: what to know about the file.")

  var title: String {
    switch step {
    case .options:
      String(
        localized: "Export your Clair data", bundle: #bundle,
        comment: "Title of the dialog that exports the user's data from Clair to a file.")
    case .exporting:
      String(
        localized: "Exporting your data…", bundle: #bundle, comment: "Title of the export dialog while it exports.")
    case .complete:
      String(
        localized: "Export Complete", bundle: #bundle, comment: "Title of the export dialog once the file is saved.")
    case .failed:
      String(
        localized: "Export Failed", bundle: #bundle,
        comment: "Title of the export dialog when the data couldn't be exported.")
    }
  }

  var pageMessage: String? {
    switch step {
    case .options: Self.message
    case .exporting: nil
    case .complete: file?.lastPathComponent
    case .failed: failureMessage
    }
  }

  private var failureMessage: String {
    switch failure {
    case .profile(let name):
      String(
        localized: "Clair couldn't read the profile “\(name)”. Export again with it unticked.", bundle: #bundle,
        comment: """
          The export dialog, when a profile couldn't be read. No file was saved. The placeholder is the profile's \
          name. Unticked is about its checkbox in the dialog.
          """)
    case .bookmarks(let name):
      String(
        localized: "Clair couldn't read the bookmarks of “\(name)”. Export again with it unticked.", bundle: #bundle,
        comment: """
          The export dialog, when a profile's bookmarks couldn't be read. No file was saved. The placeholder is the \
          profile's name. Unticked is about the profile's checkbox in the dialog.
          """)
    case .history(let name):
      String(
        localized: "Clair couldn't read the history of “\(name)”. Export again with it or History unticked.",
        bundle: #bundle,
        comment: """
          The export dialog, when a profile's history couldn't be read. No file was saved. The placeholder is the \
          profile's name. History is the title of a checkbox in the dialog: use its translation.
          """)
    case .disk:
      String(
        localized: "Clair couldn't save the file. Make sure there's enough space, or choose another place.",
        bundle: #bundle, comment: "The export dialog, when the file couldn't be written.")
    case .unknown, nil:
      String(
        localized: "Clair couldn't export your data. Try again.", bundle: #bundle,
        comment: "The export dialog, when the data couldn't be exported. No file was saved.")
    }
  }

  var phaseText: String {
    switch phase {
    case "sidebar":
      String(localized: "Reading Spaces and tabs…", bundle: #bundle, comment: "The export dialog's progress line.")
    case "bookmarks":
      String(localized: "Reading bookmarks…", bundle: #bundle, comment: "The export dialog's progress line.")
    case "history":
      String(localized: "Reading history…", bundle: #bundle, comment: "The export dialog's progress line.")
    case "favicons":
      String(
        localized: "Reading icons…", bundle: #bundle,
        comment: "The export dialog's progress line, while reading websites' icons.")
    case Self.writingPhase:
      String(localized: "Saving the file…", bundle: #bundle, comment: "The export dialog's progress line.")
    default:
      String(localized: "Exporting…", bundle: #bundle, comment: "The export dialog's progress line.")
    }
  }
}
