// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What the update flow asks or tells the user.
protocol UpdatePrompting {
  func showUpToDate(version: String)
  func showCheckFailed(reason: String)
  /// Returns true if the user chose "Restart and Update".
  func askToRestart(forVersion version: String) -> Bool
}

/// Small alerts, the only update UI Clair shows (design D4).
struct UpdateAlerts: UpdatePrompting {
  func showUpToDate(version: String) {
    run(
      title: String(
        localized: "Clair is up to date", bundle: #bundle,
        comment: "Title of the alert Check for Updates… shows when no update is available."),
      message: String(
        localized: "You're running Clair \(version).", bundle: #bundle,
        comment: """
          Message of the alert Check for Updates… shows when no update is available. The placeholder is \
          Clair's version number, such as 0.1.0.
          """),
      buttons: [Self.ok])
  }

  func showCheckFailed(reason: String) {
    run(
      title: String(
        localized: "Clair couldn't check for updates", bundle: #bundle,
        comment: "Title of the alert Check for Updates… shows when the check failed, above the updater's reason."),
      message: reason, buttons: [Self.ok])
  }

  func askToRestart(forVersion version: String) -> Bool {
    run(
      title: String(
        localized: "Clair \(version) is ready", bundle: #bundle,
        comment: """
          Title of the alert that offers to restart into a downloaded update. The placeholder is the update's \
          version number, such as 0.2.0.
          """),
      message: String(
        localized: "Restart Clair to finish updating. Your windows and tabs will come back.", bundle: #bundle,
        comment: "Message of the alert that offers to restart into a downloaded update."),
      buttons: [
        String(
          localized: "Restart and Update", bundle: #bundle,
          comment: "Button in the alert that offers to restart into a downloaded update. Restarts Clair now."),
        String(
          localized: "Later", bundle: #bundle,
          comment: "Button in the alert that offers to restart into a downloaded update. Closes the alert."),
      ]
    ) == .alertFirstButtonReturn
  }

  private static let ok = String(localized: "OK", bundle: #bundle, comment: "Button that closes an alert.")

  @discardableResult
  private func run(title: String, message: String, buttons: [String]) -> NSApplication.ModalResponse {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    for button in buttons {
      alert.addButton(withTitle: button)
    }
    NSApp.activate()
    return alert.runModal()
  }
}
