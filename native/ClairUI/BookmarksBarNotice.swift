// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The Bookmarks Bar notice (add-bookmarks-menu design D6): the dialog the
/// engine asks for, once for the whole app, the first time it moves
/// bookmarks out of a Bookmarks Bar. One OK button, which Return and Esc
/// choose.
@MainActor
enum BookmarksBarNotice {
  static let title = String(
    localized: "Clair doesn't have a bookmarks bar", bundle: #bundle,
    comment: "Title of the notice shown the first time bookmarks are moved out of a bookmarks bar.")
  static let message = String(
    localized:
      "Items saved to the Bookmarks Bar or imported from another browser appear directly under the Bookmarks menu instead.",
    bundle: #bundle,
    comment: "Message of the notice shown the first time bookmarks are moved out of a bookmarks bar.")
  static let ok = String(localized: "OK", bundle: #bundle, comment: "Button that closes an alert.")

  static func page() -> ClairDialogPage {
    ClairDialogPage(
      title: title, message: message,
      buttons: [ClairDialogButton(title: ok, role: .default)],
      escapePressesDefault: true)
  }

  /// Shows the notice on `dialogs`, behind any other dialog there, unless it
  /// already shows or waits there.
  static func show(on dialogs: ClairDialogPresenter) {
    guard !dialogs.contains(where: { $0.page.title == title }) else { return }
    dialogs.show(ClairDialog(page())) { _ in }
  }
}
