// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Observation

/// Onboarding's screens and how it goes from one to the next (add-onboarding
/// design D7). It only goes forward: no call returns to an earlier screen,
/// and the import's own Back stays within the import.
@MainActor
@Observable
final class OnboardingModel {
  enum Screen {
    case welcome
    /// The import's steps, of the one flow made when Next showed them.
    case importing(ImportFlow)
    case locationBar

    /// For tests and the runtime suite's identifiers.
    var name: String {
      switch self {
      case .welcome: "welcome"
      case .importing: "import"
      case .locationBar: "locationBar"
      }
    }
  }

  private(set) var screen: Screen = .welcome
  /// Whether Get Started was clicked; the window closes, and nothing more
  /// happens.
  private(set) var isFinished = false

  @ObservationIgnored private let host: any ClairHost
  @ObservationIgnored private let makeFlow: @MainActor () -> ImportFlow
  @ObservationIgnored private let toolbar: ToolbarPreference
  /// Runs once, when Get Started finishes onboarding, before the host opens
  /// the first browser window: the window closes.
  @ObservationIgnored var onFinish: (@MainActor () -> Void)?

  init(
    host: any ClairHost, toolbar: ToolbarPreference = ToolbarPreference(),
    makeFlow: @escaping @MainActor () -> ImportFlow
  ) {
    self.host = host
    self.toolbar = toolbar
    self.makeFlow = makeFlow
    showsToolbar = toolbar.isOn
  }

  /// The import's flow, while the import screen shows.
  var flow: ImportFlow? {
    if case .importing(let flow) = screen { flow } else { nil }
  }

  /// The welcome screen's Next: the import screen, with a new flow.
  func next() {
    guard case .welcome = screen else { return }
    screen = .importing(makeFlow())
  }

  /// Skip, on each import step before the import runs: nothing is imported,
  /// and the location bar screen shows. The flow is let go.
  func skip() {
    guard let flow, flow.step != .importing, flow.step != .summary else { return }
    screen = .locationBar
  }

  /// The summary's Continue, after an import that completed or failed.
  func continueAfterImport() {
    guard let flow, flow.step == .summary else { return }
    screen = .locationBar
  }

  /// The location bar screen's choice, the setting itself: Settings ›
  /// General shows the same.
  var showsToolbar: Bool {
    didSet { toolbar.isOn = showsToolbar }
  }

  /// Get Started: finishes onboarding once. The window closes first, then the
  /// host marks onboarding finished and opens the first browser window, which
  /// reads the toolbar setting as it's made.
  func getStarted() {
    guard case .locationBar = screen, !isFinished else { return }
    isFinished = true
    onFinish?()
    host.finishOnboarding()
  }
}
