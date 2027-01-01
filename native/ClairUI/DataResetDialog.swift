// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// "Delete All Data & Reset…" (data-reset spec): asks before everything Clair
/// keeps for the user is deleted. Only a click chooses "Delete and Quit", and
/// the dialog opens on Cancel.
@MainActor
enum DataResetDialog {
  static let title = String(
    localized: "Delete all data and reset Clair?", bundle: #bundle,
    comment: "Title of the dialog that confirms Settings › Advanced › Delete All Data & Reset….")
  static let message = String(
    localized: """
      This permanently deletes every profile, with its Spaces, tabs, bookmarks, history, logins, and extensions, \
      and all of Clair's settings. You can't undo this.
      """,
    bundle: #bundle,
    comment: """
      Message of the dialog that confirms Settings › Advanced › Delete All Data & Reset…. Spaces are Clair's groups \
      of tabs.
      """)
  static let syncMessage = String(
    localized: """
      This permanently deletes every profile, with its Spaces, tabs, bookmarks, history, logins, and extensions, \
      and all of Clair's settings. You can't undo this. The sidebar in iCloud and on your other Macs stays.
      """,
    bundle: #bundle,
    comment: """
      Message of the dialog that confirms Settings › Advanced › Delete All Data & Reset…, while iCloud sync is on. \
      Spaces are Clair's groups of tabs.
      """)
  static let deleteButton = String(
    localized: "Delete and Quit", bundle: #bundle,
    comment: """
      Button of the dialog that confirms Settings › Advanced › Delete All Data & Reset…. Deletes everything and \
      quits Clair.
      """)

  static func page(isSyncing: Bool = false) -> ClairDialogPage {
    ClairDialogPage(
      title: title, message: isSyncing ? syncMessage : message,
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
  static func show(
    on dialogs: ClairDialogPresenter, isSyncing: Bool = false, reset: @escaping @MainActor () -> Void
  ) -> ClairDialog? {
    guard !dialogs.contains(where: { $0.page.title == title }) else { return nil }
    let dialog = ClairDialog(page(isSyncing: isSyncing))
    dialogs.show(dialog) { answer in
      if answer == .accepted {
        reset()
      }
    }
    return dialog
  }
}
