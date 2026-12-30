// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The question asked when the user ticks an ad blocker in an import
/// (browser-import "Asking before an ad blocker comes over").
@MainActor
enum AdBlockerQuestion {
  /// Whether the ad blocker comes over.
  typealias Answer = @MainActor (Bool) -> Void

  /// The triangle's tooltip on the extensions step, too.
  static let title = String(
    localized: "Clair already blocks ads", bundle: #bundle,
    comment: """
      Title of the dialog shown when the user chooses to import an ad blocking extension, and the tooltip of the \
      warning symbol beside one.
      """)
  static let message = String(
    localized: "Adding another ad blocker can slow down or break pages.", bundle: #bundle,
    comment: "Message of the dialog shown when the user chooses to import an ad blocking extension.")
  static let dontImport = String(
    localized: "Don't Import", bundle: #bundle,
    comment: "Default button of the dialog about importing an ad blocking extension: leaves the extension out.")
  static let importAnyway = String(
    localized: "Import Anyway", bundle: #bundle,
    comment: "Button of the dialog about importing an ad blocking extension: imports it all the same.")

  /// "Import Anyway" is the leading button, which no key chooses: as the
  /// cancelling one, Esc would bring the ad blocker over.
  private static func page(width: CGFloat? = nil, answer: @escaping @MainActor (ClairDialog, Bool) -> Void)
    -> ClairDialogPage
  {
    ClairDialogPage(
      title: title, message: message,
      buttons: [ClairDialogButton(title: dontImport, role: .default, action: { answer($0, false) })],
      leadingButton: ClairDialogButton(title: importAnyway, role: .cancel, action: { answer($0, true) }),
      width: width, escapePressesDefault: true)
  }

  /// Asks in a dialog of its own, as over onboarding's window.
  static func show(on presenter: ClairDialogPresenter, answer: @escaping Answer) {
    let page = page { dialog, imports in
      dialog.answer(imports ? .accepted : .cancelled)
      answer(imports)
    }
    presenter.show(ClairDialog(page)) { _ in }
  }

  /// Asks on the import dialog's own card, since a second dialog would wait
  /// for the import's to close.
  static func swap(into dialog: ClairDialog, answer: @escaping Answer) {
    dialog.swap(
      to: page(width: dialog.page.width) { dialog, imports in
        dialog.swapBack()
        answer(imports)
        focusDefaultButton(of: dialog)
      })
    focusDefaultButton(of: dialog)
  }

  /// Once SwiftUI has laid out the page's buttons: the focus would otherwise
  /// stay where the last page's checkbox or button was.
  private static func focusDefaultButton(of dialog: ClairDialog) {
    Task { @MainActor in dialog.focusDefaultButton() }
  }
}
