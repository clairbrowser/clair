// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// "Warn before quitting" (settings-window spec): the dialog Cmd+Q and
/// Clair › Quit Clair show while the setting is on, worded and laid out as
/// Dia's (`dia-reference/README.md` of the native-quit-confirmation
/// change): "Always quit" alone at the leading edge, Cancel and Quit at the
/// trailing one.
@MainActor
enum QuitConfirmation {
  static let title = String(
    localized: "Are you sure you want to quit Clair?", bundle: #bundle,
    comment: "Title of the dialog Cmd+Q shows while Settings › Warn before quitting is on.")
  static let message = String(
    localized: "You may lose unsaved work in your tabs.", bundle: #bundle,
    comment: "Message of the dialog Cmd+Q shows while Settings › Warn before quitting is on.")
  static let alwaysQuit = String(
    localized: "Always quit", bundle: #bundle,
    comment: "Button in the quit confirmation dialog. Quits and turns the warning off for good.")
  static let quit = String(
    localized: "Quit", bundle: #bundle, comment: "Button in the quit confirmation dialog. Quits Clair.")

  /// `alwaysQuit` runs for "Always quit", which answers only through it.
  static func page(
    icon: NSImage? = NSApp.applicationIconImage, alwaysQuit: (@MainActor (ClairDialog) -> Void)? = nil
  ) -> ClairDialogPage {
    ClairDialogPage(
      icon: icon, title: title, message: message,
      buttons: [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel),
        ClairDialogButton(title: quit, role: .destructive),
      ],
      leadingButton: ClairDialogButton(title: Self.alwaysQuit, role: .cancel, action: alwaysQuit))
  }

  /// Shows the dialog on `dialogs`, unless it already shows or waits there.
  /// Quit quits; Always quit turns the warning off first; Cancel, Esc or the
  /// window closing keep Clair running.
  static func show(on dialogs: ClairDialogPresenter, host: any ClairHost, icon: NSImage? = NSApp.applicationIconImage) {
    guard !dialogs.contains(where: { $0.page.title == title }) else { return }
    let page = Self.page(icon: icon) { dialog in
      host.warnsBeforeQuitting = false
      dialog.answer(.accepted)
    }
    dialogs.show(ClairDialog(page)) { answer in
      if answer == .accepted {
        host.quitWithoutWarning()
      }
    }
  }
}
