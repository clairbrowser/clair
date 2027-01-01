// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// What the Restore Sidebar dialog shows and does (`sidebar-backup`, "The
/// Restore Sidebar dialog").
@MainActor
@Observable
final class RestoreSidebarFlow {
  enum Step: Equatable {
    case loading
    case choosing
    case restoring
    case failed(SidebarBackups.RestoreError)
  }

  private(set) var step: Step = .loading
  private(set) var backups: [SidebarBackupSummary] = []
  var selection: SidebarBackupSummary.ID?
  /// Whether sync is on, so that other Macs' sidebars are replaced too.
  let isSyncing: Bool
  @ObservationIgnored private let source: SidebarBackups
  /// Runs once a backup is in place.
  @ObservationIgnored var onRestored: () -> Void = {}

  init(source: SidebarBackups) {
    self.source = source
    isSyncing = source.isSyncing()
  }

  func load() async {
    let store = source.store
    backups = await Task.detached { store.summaries() }.value
    if step == .loading { step = .choosing }
  }

  var canRestore: Bool { step == .choosing && selection != nil }

  func restore() async {
    guard canRestore, let selection else { return }
    step = .restoring
    do {
      try await source.restore(selection)
      onRestored()
    } catch let error as SidebarBackups.RestoreError {
      step = .failed(error)
    } catch {
      step = .failed(.noBackup)
    }
  }
}

/// The dialog itself: `RestoreSidebarFlow` on a `ClairDialog`.
@MainActor
enum RestoreSidebarDialog {
  static let title = String(
    localized: "Restore Sidebar", bundle: #bundle,
    comment: "Title of the dialog that puts an earlier state of the sidebar back.")
  static let message = String(
    localized: """
      Choose a backup to put your Spaces, tabs and favorites back as they were. Your current sidebar is backed up \
      first. Tabs that aren't in the backup close.
      """,
    bundle: #bundle,
    comment: "Message of the Restore Sidebar dialog, above the list of backups. Spaces are Clair's groups of tabs.")
  static let syncMessage = String(
    localized: """
      Choose a backup to put your Spaces, tabs and favorites back as they were, on this Mac and on all your Macs that \
      sync with iCloud. Each Mac's current sidebar is backed up first. Tabs that aren't in the backup close.
      """,
    bundle: #bundle,
    comment: """
      Message of the Restore Sidebar dialog, above the list of backups, while iCloud sync is on. Spaces are Clair's \
      groups of tabs.
      """)
  static let emptyMessage = String(
    localized: "There are no backups yet. Clair makes one each day.", bundle: #bundle,
    comment: "Message of the Restore Sidebar dialog when there is no backup to choose. Clair is the app's name.")
  static let restoreButton = String(
    localized: "Restore", bundle: #bundle,
    comment: "Button of the Restore Sidebar dialog. Replaces the sidebar with the chosen backup.")

  static func failure(_ error: SidebarBackups.RestoreError) -> String {
    switch error {
    case .noBackup:
      String(
        localized: "Your current sidebar couldn't be backed up, so nothing was changed.", bundle: #bundle,
        comment: "Message of the Restore Sidebar dialog when restoring stopped before it changed anything.")
    case .unreadable:
      String(
        localized: "This backup can't be read. Nothing was changed.", bundle: #bundle,
        comment: "Message of the Restore Sidebar dialog when the chosen backup's file is damaged or gone.")
    case .noProfile:
      String(
        localized: "A profile this backup uses couldn't be created, so nothing was changed.", bundle: #bundle,
        comment: "Message of the Restore Sidebar dialog when restoring stopped before it changed anything.")
    case .incomplete:
      String(
        localized: """
          Some of this backup couldn't be put back. Try again, or restore the backup Clair just made of the sidebar \
          you had.
          """,
        bundle: #bundle,
        comment: "Message of the Restore Sidebar dialog when only a part of the chosen backup is in the sidebar now.")
    }
  }

  static func page(for flow: RestoreSidebarFlow) -> ClairDialogPage {
    if case .failed(let error) = flow.step {
      var page = ClairDialogPage(
        title: title, message: failure(error),
        buttons: [
          ClairDialogButton(
            title: String(
              localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
            role: .default)
        ])
      page.escapePressesDefault = true
      return page
    }
    let isEmpty = flow.step != .loading && flow.backups.isEmpty
    return ClairDialogPage(
      title: title, message: isEmpty ? emptyMessage : flow.isSyncing ? syncMessage : message,
      content: isEmpty ? nil : AnyView(SidebarBackupList(flow: flow)),
      buttons: flow.step == .restoring
        ? []
        : [
          ClairDialogButton(
            title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
            role: .cancel),
          ClairDialogButton(
            title: restoreButton, role: .default, isEnabled: flow.canRestore,
            action: { _ in Task { await flow.restore() } }),
        ])
  }

  @discardableResult
  static func show(_ flow: RestoreSidebarFlow, on presenter: ClairDialogPresenter) -> ClairDialog {
    let dialog = ClairDialog(page(for: flow))
    flow.onRestored = { [weak dialog] in dialog?.answer(.accepted) }
    follow(flow, in: dialog)
    presenter.show(dialog) { _ in }
    Task { await flow.load() }
    return dialog
  }

  /// Keeps the card's words and buttons following the flow.
  private static func follow(_ flow: RestoreSidebarFlow, in dialog: ClairDialog) {
    withObservationTracking {
      _ = (flow.step, flow.selection, flow.backups)
    } onChange: { [weak dialog, weak flow] in
      Task { @MainActor in
        guard let dialog, let flow, dialog.presenter != nil else { return }
        dialog.update { $0 = page(for: flow) }
        follow(flow, in: dialog)
      }
    }
  }
}

/// The backups, newest first, one of which can be selected.
struct SidebarBackupList: View {
  @Bindable var flow: RestoreSidebarFlow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ScrollView {
      VStack(spacing: 2) {
        ForEach(flow.backups) { backup in
          row(backup)
        }
      }
      .padding(6)
    }
    .frame(height: 224)
    .background(
      RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
    .overlay {
      if flow.step != .choosing { ProgressView().controlSize(.small) }
    }
    .disabled(flow.step != .choosing)
    .padding(.top, 4)
  }

  private func row(_ backup: SidebarBackupSummary) -> some View {
    let isSelected = flow.selection == backup.id
    return Button {
      flow.selection = backup.id
    } label: {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(backup.date, format: .dateTime.weekday(.wide).month().day().hour().minute())
            .font(.system(size: 13, weight: .medium))
          if let note = Self.note(backup.reason) {
            Text(note)
              .font(.system(size: 11))
              .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
          }
        }
        Spacer(minLength: 12)
        HStack(spacing: 10) {
          if let spaces = SpacesLogic.spaceCountLabel(backup.spaces) { Text(spaces) }
          Text(Self.tabs(backup.tabs))
        }
        .font(.system(size: 12))
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
      }
      .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .frame(maxWidth: .infinity)
      .background(
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isSelected ? Color.accentColor : .clear))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier("clair.sidebarBackup")
  }

  static func tabs(_ count: Int) -> String {
    String(localized: "\(count) tabs", bundle: #bundle, comment: "How many tabs a backup of the sidebar has.")
  }

  /// What a backup that isn't the day's was made before.
  static func note(_ reason: SidebarBackup.Reason) -> String? {
    switch reason {
    case .daily: nil
    case .beforeSync:
      String(
        localized: "Before the sidebar from iCloud replaced it", bundle: #bundle,
        comment: "Restore Sidebar dialog: under a backup's date, when it was made as iCloud sync replaced the sidebar.")
    case .beforeRestore:
      String(
        localized: "Before another backup was restored", bundle: #bundle,
        comment: "Restore Sidebar dialog: under a backup's date, when it was made as another backup was restored.")
    }
  }
}

/// Help › Troubleshooting › Restore Sidebar… (`help-menu`, "Troubleshooting
/// submenu").
@MainActor
final class TroubleshootingMenu: NSObject {
  static let title = String(
    localized: "Troubleshooting", bundle: #bundle,
    comment: "Help menu: the submenu with what helps when something has gone wrong.")
  static let restoreTitle = String(
    localized: "Restore Sidebar…", bundle: #bundle,
    comment: "Help › Troubleshooting menu item. Opens the dialog that puts an earlier state of the sidebar back.")

  let item = NSMenuItem(title: TroubleshootingMenu.title, action: nil, keyEquivalent: "")
  let restoreItem = NSMenuItem(
    title: TroubleshootingMenu.restoreTitle, action: #selector(restoreSidebar), keyEquivalent: "")
  private let backups: SidebarBackups
  private let shown = MenuDialog()
  /// The dialog showing.
  var dialog: ClairDialog? { shown.dialog }

  init(backups: SidebarBackups) {
    self.backups = backups
    super.init()
    restoreItem.target = self
    let submenu = NSMenu(title: TroubleshootingMenu.title)
    submenu.addItem(restoreItem)
    item.submenu = submenu
  }

  /// Adds the submenu at the end of the Help menu, below a divider.
  func install(in helpMenu: NSMenu?) {
    guard let helpMenu, item.menu == nil else { return }
    helpMenu.addItem(.separator())
    helpMenu.addItem(item)
  }

  @objc func restoreSidebar() {
    shown.open { [weak self] controller in
      guard let self else { return }
      shown.show(on: controller) {
        RestoreSidebarDialog.show(RestoreSidebarFlow(source: backups), on: controller.dialogs)
      }
    }
  }
}
