// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// A screen's button row: the buttons a stepped dialog's row has, drawn by
/// `ClairDialogButtonView`, with what each does in onboarding.
@MainActor
struct OnboardingButtons {
  struct Item {
    var button: ClairDialogButton
    var kind: ClairDialogRow.Kind
    /// For the runtime suite.
    var identifier: String
    var press: @MainActor () -> Void
  }

  /// At the bottom leading corner: Skip, or Customize….
  var leading: [Item] = []
  /// At the bottom trailing corner: the import's Back, then the default
  /// button.
  var trailing: [Item] = []
  /// What Esc does, if anything.
  var escape: (@MainActor () -> Void)?
  /// The row's one button stands in the middle, as the welcome's Next does,
  /// under the icon and the word.
  var isCentered = false

  static var nextTitle: String {
    String(
      localized: "Next", bundle: #bundle,
      comment: "Onboarding, welcome screen: the button that goes on to importing from another browser.")
  }
  static var skipTitle: String {
    String(
      localized: "Skip", bundle: #bundle,
      comment: "Onboarding, import screen: the button that goes on without importing anything.")
  }
  static var continueTitle: String {
    String(
      localized: "Continue", bundle: #bundle,
      comment: """
        Onboarding: the button under the import's summary, and on the privacy screen, that goes on to the next screen.
        """)
  }
  static var getStartedTitle: String {
    String(
      localized: "Get Started", bundle: #bundle,
      comment: "Onboarding, last screen: the button that finishes onboarding and opens Clair's first window.")
  }

  /// The row of `model`'s screen. `step` is the import's step, when the
  /// import screen shows.
  static func of(_ model: OnboardingModel, step: ImportStepContent?) -> OnboardingButtons {
    switch model.screen {
    case .welcome:
      return OnboardingButtons(
        trailing: [
          Item(
            button: ClairDialogButton(title: nextTitle, role: .default), kind: .keyed,
            identifier: "clair.onboarding.next", press: { model.next() })
        ], isCentered: true)
    case .importing:
      guard let step else { return OnboardingButtons() }
      if step.step == .summary {
        let proceed: @MainActor () -> Void = { model.continueAfterImport() }
        return OnboardingButtons(
          trailing: [
            Item(
              button: ClairDialogButton(title: continueTitle, role: .default), kind: .keyed,
              identifier: "clair.onboarding.continue", press: proceed)
          ], escape: proceed)
      }
      guard let proceed = step.proceed else {
        // The progress: no button, and Esc does nothing.
        return OnboardingButtons()
      }
      let skip: @MainActor () -> Void = { model.skip() }
      var trailing: [Item] = []
      if let back = step.back {
        trailing.append(
          Item(
            button: ClairDialogButton(title: ImportStepContent.backTitle, role: .cancel), kind: .back,
            identifier: "clair.dialogBack", press: back))
      }
      trailing.append(
        Item(
          button: ClairDialogButton(title: proceed.title, role: .default, isEnabled: proceed.isEnabled),
          kind: .keyed, identifier: "clair.dialogDefault", press: proceed.action))
      return OnboardingButtons(
        leading: [
          Item(
            button: ClairDialogButton(title: skipTitle, role: .cancel), kind: .keyed,
            identifier: "clair.onboarding.skip", press: skip)
        ], trailing: trailing, escape: skip)
    case .privacy:
      return OnboardingButtons(
        leading: [
          Item(
            button: ClairDialogButton(title: PrivacySettingsView.customizeButton, role: .cancel), kind: .leading,
            identifier: "clair.customizeBlocking", press: { model.customizeBlocking?() })
        ],
        trailing: [
          Item(
            button: ClairDialogButton(title: continueTitle, role: .default), kind: .keyed,
            identifier: "clair.onboarding.privacyContinue", press: { model.continueAfterPrivacy() })
        ])
    case .locationBar:
      return OnboardingButtons(trailing: [
        Item(
          button: ClairDialogButton(title: getStartedTitle, role: .default), kind: .keyed,
          identifier: "clair.onboarding.getStarted", press: { model.getStarted() })
      ])
    }
  }
}
