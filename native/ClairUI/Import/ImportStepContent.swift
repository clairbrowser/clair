// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import SwiftUI

/// What `ImportFlow`'s current step shows, with nothing of a dialog in it
/// (add-onboarding design D6): the import dialog draws it on a stepped card
/// with Cancel and Done, and onboarding in its own window with Skip and
/// Continue.
@MainActor
struct ImportStepContent {
  /// The step's button that goes on, at the bottom trailing corner.
  struct Proceed {
    var title: String
    var isEnabled: Bool
    var action: @MainActor () -> Void
  }

  var step: ImportFlow.Step
  var title: String
  var message: String?
  var content: AnyView
  /// The steps before the import runs: Continue, Choose File… or Import.
  /// Nil on the progress, which has no button, and on the summary, whose one
  /// button is the presenter's.
  var proceed: Proceed?
  /// The import's own Back, to its previous step, on the steps that have it.
  var back: (@MainActor () -> Void)?

  /// Whether the step has buttons at all: the progress has none.
  var hasButtons: Bool { step != .importing }
  /// Whether the presenter's way out, Cancel or Skip, belongs on the step:
  /// every step before the import runs.
  var isCancellable: Bool { proceed != nil }

  /// The flow's current step. `chooseFile` asks for Safari's export with a
  /// file panel.
  static func current(of flow: ImportFlow, chooseFile: @escaping @MainActor (ImportFlow) -> Void) -> ImportStepContent {
    switch flow.step {
    case .choose:
      return ImportStepContent(
        step: .choose, title: flow.title, message: ImportFlow.chooseMessage, content: AnyView(SourceCards(flow: flow)),
        proceed: Proceed(
          title: flow.defaultButtonTitle
            ?? String(
              localized: "Continue", bundle: #bundle,
              comment: "Import dialog, first step: the button that goes on to the browser's details."),
          isEnabled: !flow.sources.isEmpty,
          action: { flow.continueToDetails() }))
    case .details, .extensions:
      let isDetails = flow.step == .details
      return ImportStepContent(
        step: flow.step, title: flow.title,
        message: isDetails ? (flow.needsSafariFile ? nil : ImportFlow.profilesMessage) : ImportFlow.extensionsMessage,
        content: isDetails
          ? AnyView(DetailsView(flow: flow, chooseFile: { chooseFile(flow) })) : AnyView(ExtensionsList(flow: flow)),
        proceed: Proceed(
          title: flow.defaultButtonTitle
            ?? String(
              localized: "Import", bundle: #bundle,
              comment: "Import dialog: the button that starts importing from the other browser."),
          isEnabled: flow.canProceed,
          action: {
            if flow.detailsAction == .chooseFile {
              chooseFile(flow)
            } else {
              flow.proceed()
            }
          }),
        back: { flow.back() })
    case .importing:
      return ImportStepContent(step: .importing, title: flow.title, content: AnyView(ProgressStep(flow: flow)))
    case .summary:
      return ImportStepContent(step: .summary, title: flow.title, content: AnyView(SummaryView(flow: flow)))
    }
  }

  /// The import's Back's title, as the dialog and onboarding show it.
  static var backTitle: String {
    String(localized: "Back", bundle: #bundle, comment: "Import dialog: the button that returns to the previous step.")
  }
}
