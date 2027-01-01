// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import SwiftUI

/// Settings › General › Sync with iCloud (`settings-window`, "Sync with iCloud
/// card").
struct SyncCard: View {
  let sync: SyncController
  /// Asks before deleting what is in iCloud.
  let deleteFromCloud: () -> Void

  static let label = String(
    localized: "Sync with iCloud", bundle: #bundle,
    comment: "Settings › General: the switch that keeps the sidebar the same on all the user's Macs.")
  static let subtitle = String(
    localized: "Keep your Spaces, tabs and favorites the same on all your Macs.", bundle: #bundle,
    comment: "Settings › General: under Sync with iCloud. Spaces are Clair's groups of tabs.")
  static let deleteButton = String(
    localized: "Delete from iCloud…", bundle: #bundle,
    comment: "Settings › General: the button that deletes Clair's data from the user's iCloud, after asking.")

  var body: some View {
    let status = Self.statusText(sync.status, notice: sync.notice, isSupported: sync.isSupported)
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Toggle(
          isOn: Binding(
            get: { sync.isOn },
            set: { on in
              if on { Task { await sync.turnOn() } } else { sync.turnOff() }
            })
        ) {
          // A title and subtitle as the page's other rows'.
          VStack(alignment: .leading, spacing: 2) {
            Text(Self.label)
            Text(Self.subtitle)
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .disabled(!sync.isSupported || sync.status == .turningOn)
        .accessibilityLabel(Self.label)
        .accessibilityHint(status ?? "")
        .accessibilityIdentifier("clair.syncToggle")
        if status != nil || sync.isOn {
          HStack(alignment: .firstTextBaseline) {
            if let status {
              Text(status)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("clair.syncStatus")
            }
            Spacer(minLength: 8)
            if sync.isOn {
              Button(Self.deleteButton, action: deleteFromCloud)
                .fixedSize()
                .accessibilityIdentifier("clair.syncDelete")
            }
          }
        }
      }
    }
  }

  /// What the line under the switch says, or nil for nothing.
  static func statusText(
    _ status: SyncController.Status, notice: SyncController.Notice?, isSupported: Bool
  ) -> String? {
    guard isSupported else { return text(.unsupported) }
    // Another Mac's sidebar waits, whatever else goes on.
    if notice == .noBackup, status != .turningOn { return noBackup }
    switch status {
    case .turningOn:
      return String(
        localized: "Looking in iCloud…", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud: while Clair looks for an earlier sidebar in iCloud.")
    case .syncing:
      return String(
        localized: "Syncing…", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud: while changes are on their way.")
    case .upToDate:
      return String(
        localized: "Up to date", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud: everything has synced.")
    case .problem(let problem):
      return text(problem, isOn: true)
    case .off:
      switch notice {
      case nil: return nil
      case .problem(let problem): return text(problem)
      case .accountChanged:
        return String(
          localized: "Sync was turned off because this Mac uses another iCloud account now.", bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, after the Mac's iCloud account changed.")
      case .deletedElsewhere:
        return String(
          localized: "Sync was turned off because the sidebar was deleted from iCloud. This Mac keeps its own.",
          bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, after another Mac deleted what was in iCloud.")
      case .replacedElsewhere:
        return String(
          localized: "iCloud's sidebar changed before this Mac's could replace it. Turn sync on again to choose.",
          bundle: #bundle,
          comment: """
            Settings › General, under Sync with iCloud, when sync turned itself off: the user chose to replace the \
            sidebar in iCloud while offline, and another Mac put a different one there first.
            """)
      case .noBackup: return noBackup
      }
    }
  }

  private static let noBackup = String(
    localized: "This Mac's sidebar couldn't be backed up, so nothing was changed.", bundle: #bundle,
    comment: "Settings › General, under Sync with iCloud, when the sidebar couldn't be saved before replacing it.")

  static func text(_ problem: SyncProblem, isOn: Bool = false) -> String {
    switch problem {
    case .unsupported:
      String(
        localized: "This copy of Clair can't use iCloud.", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud, in a copy of Clair that isn't signed for iCloud.")
    case .signedOut:
      String(
        localized: "Sign in to iCloud in System Settings to sync.", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud, while the Mac isn't signed in to iCloud.")
    case .restricted:
      String(
        localized: "iCloud isn't allowed for Clair on this Mac.", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud, when the user or an organization turned iCloud off.")
    case .offline:
      isOn
        ? String(
          localized: "Clair can't reach iCloud. Your changes will sync once it can.", bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, while the Mac is offline and sync is on.")
        : String(
          localized: "Clair can't reach iCloud. Try again once you're online.", bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, when turning sync on failed without a connection.")
    case .storageFull:
      String(
        localized: "Your iCloud storage is full. Your changes will sync once there's room.", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud, when the user's iCloud storage is full.")
    case .needsUpdate:
      String(
        localized: "Update Clair to sync. Another Mac uses a newer version.", bundle: #bundle,
        comment: "Settings › General, under Sync with iCloud, when a newer Clair wrote what is in iCloud.")
    case .failed:
      isOn
        ? String(
          localized: "Something went wrong with iCloud. Clair will try again.", bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, after an error with no explanation the user could use.")
        : String(
          localized: "Something went wrong with iCloud. Try again later.", bundle: #bundle,
          comment: "Settings › General, under Sync with iCloud, when turning sync on failed with no explanation.")
    }
  }
}

/// The dialogs of the card, on the Settings window.
@MainActor
enum SyncDialogs {
  static let chooseTitle = String(
    localized: "Which sidebar do you want to use?", bundle: #bundle,
    comment: "Title of the dialog shown when iCloud sync is turned on and iCloud already has a sidebar.")
  static let chooseMessage = String(
    localized: """
      iCloud already has a sidebar from another Mac. The one you don't choose is replaced, on every Mac that syncs. \
      Each Mac backs up its sidebar first.
      """,
    bundle: #bundle,
    comment: "Message of the dialog shown when iCloud sync is turned on and iCloud already has a sidebar.")
  static let useCloud = String(
    localized: "Use iCloud's", bundle: #bundle,
    comment: "Button: replace this Mac's sidebar with the one in iCloud.")
  static let replaceCloud = String(
    localized: "Replace with This Mac's", bundle: #bundle,
    comment: "Button: replace the sidebar in iCloud, and on the other Macs, with this Mac's.")
  static let deleteTitle = String(
    localized: "Delete Clair's data from iCloud?", bundle: #bundle,
    comment: "Title of the dialog that confirms deleting what Clair synced from iCloud.")
  static let deleteMessage = String(
    localized: "All your Macs stop syncing. Each one keeps the sidebar it has now.", bundle: #bundle,
    comment: "Message of the dialog that confirms deleting what Clair synced from iCloud.")
  static let deleteButton = String(
    localized: "Delete from iCloud", bundle: #bundle,
    comment: "Button that deletes what Clair synced from iCloud and turns sync off on every Mac.")

  private static var cancel: ClairDialogButton {
    ClairDialogButton(
      title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
      role: .cancel)
  }

  static func choosePage(answer: @escaping @MainActor (ClairDialog, SyncController.Choice) -> Void) -> ClairDialogPage {
    var page = ClairDialogPage(
      title: chooseTitle, message: chooseMessage,
      buttons: [
        cancel,
        ClairDialogButton(title: useCloud, role: .default, action: { answer($0, .useCloud) }),
      ])
    page.leadingButton = ClairDialogButton(
      title: replaceCloud, role: .cancel, action: { answer($0, .replaceCloud) })
    return page
  }

  static func deletePage() -> ClairDialogPage {
    ClairDialogPage(
      title: deleteTitle, message: deleteMessage,
      buttons: [cancel, ClairDialogButton(title: deleteButton, role: .destructiveClickOnly)])
  }

  /// Asks which sidebar to use, and waits for the answer.
  static func choose(on dialogs: ClairDialogPresenter) async -> SyncController.Choice {
    await withCheckedContinuation { continuation in
      var choice = SyncController.Choice.cancel
      let dialog = ClairDialog(
        choosePage { dialog, answer in
          choice = answer
          dialog.answer(.accepted)
        })
      dialogs.show(dialog) { _ in continuation.resume(returning: choice) }
    }
  }
}
