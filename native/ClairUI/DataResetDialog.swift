// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// "Delete All Data & Reset…" (data-reset spec; add-data-reset design D7):
/// asks before everything Clair keeps for the user is deleted. Only a click
/// chooses "Delete and Quit", and the dialog opens on Cancel.
@MainActor
enum DataResetDialog {
  static let title = String(
    localized: "Delete all data and reset Clair?", bundle: #bundle,
    comment: "Title of the dialog that confirms Settings › Advanced › Delete All Data & Reset….")
  static let message = String(
    localized: """
      This permanently deletes every profile, with its Spaces, tabs, bookmarks, history, logins, and extensions, \
      and all of Clair's settings. You can't undo this.

      Downloads in progress are cancelled, but files you've downloaded stay. Clair then quits.
      """,
    bundle: #bundle,
    comment: """
      Message of the dialog that confirms Settings › Advanced › Delete All Data & Reset…. Spaces are Clair's groups \
      of tabs.
      """)
  static let deleteButton = String(
    localized: "Delete and Quit", bundle: #bundle,
    comment: """
      Button of the dialog that confirms Settings › Advanced › Delete All Data & Reset…. Deletes everything and \
      quits Clair.
      """)

  static func page() -> ClairDialogPage {
    ClairDialogPage(
      title: title, message: message,
      buttons: [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel),
        ClairDialogButton(title: deleteButton, role: .destructiveClickOnly),
      ])
  }

  /// Shows the dialog on `dialogs`, unless it already shows or waits there.
  /// `reset` runs for "Delete and Quit", once the dialog has closed.
  @discardableResult
  static func show(on dialogs: ClairDialogPresenter, reset: @escaping @MainActor () -> Void) -> ClairDialog? {
    guard !dialogs.contains(where: { $0.page.title == title }) else { return nil }
    let dialog = ClairDialog(page())
    dialogs.show(dialog) { answer in
      if answer == .accepted {
        reset()
      }
    }
    return dialog
  }
}
