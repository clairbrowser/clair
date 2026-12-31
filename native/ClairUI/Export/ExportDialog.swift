// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import UniformTypeIdentifiers

/// The export dialog: `ExportFlow` on a `ClairDialog`.
@MainActor
enum ExportDialog {
  @discardableResult
  static func show(_ flow: ExportFlow, on presenter: ClairDialogPresenter) -> ClairDialog {
    let dialog = ClairDialog(page(for: flow))
    follow(flow, in: dialog)
    presenter.show(dialog) { _ in }
    return dialog
  }

  /// Keeps the card's words and buttons following the flow; its content
  /// follows it by itself.
  private static func follow(_ flow: ExportFlow, in dialog: ClairDialog) {
    let step = flow.step
    withObservationTracking {
      _ = (flow.step, flow.canExport)
    } onChange: { [weak dialog, weak flow] in
      Task { @MainActor in
        guard let dialog, let flow, dialog.presenter != nil else { return }
        dialog.update { $0 = page(for: flow) }
        if flow.step != step {
          // Once SwiftUI has laid out the new buttons.
          Task { @MainActor in dialog.focusDefaultButton() }
        }
        follow(flow, in: dialog)
      }
    }
  }

  static func page(for flow: ExportFlow) -> ClairDialogPage {
    let done = ClairDialogButton(
      title: String(localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
      role: .default)
    var page = ClairDialogPage(title: flow.title, message: flow.pageMessage, buttons: [])
    switch flow.step {
    case .options:
      page.content = AnyView(ExportOptions(flow: flow))
      page.buttons = [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel),
        ClairDialogButton(
          title: String(
            localized: "Export…", bundle: #bundle,
            comment: "Button in the export dialog. Opens a panel that asks where to save the file."),
          role: .default, isEnabled: flow.canExport, action: { _ in flow.chooseFile() }),
      ]
    case .exporting:
      page.content = AnyView(ExportProgress(flow: flow))
    case .complete:
      page.buttons = [done]
      page.escapePressesDefault = true
      page.leadingButton = ClairDialogButton(
        title: String(
          localized: "Show in Finder", bundle: #bundle,
          comment: "Button in the export dialog, once the file is saved. Shows it in the Finder."),
        role: .cancel,
        action: { dialog in
          if let file = flow.file {
            NSWorkspace.shared.activateFileViewerSelecting([file])
          }
          dialog.answer(.accepted)
        })
    case .failed:
      page.buttons = [done]
      page.escapePressesDefault = true
    }
    return page
  }

  /// Asks where to save the file, with a save panel on `window`.
  static func chooseDestination(
    named name: String, on window: NSWindow?, done: @escaping @MainActor (URL?) -> Void
  ) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    panel.allowedContentTypes = [.zip]
    panel.canCreateDirectories = true
    let finish: (NSApplication.ModalResponse) -> Void = { response in
      MainActor.assumeIsolated { done(response == .OK ? panel.url : nil) }
    }
    if let window = window?.attachedSheet ?? window {
      panel.beginSheetModal(for: window, completionHandler: finish)
    } else {
      panel.begin(completionHandler: finish)
    }
  }
}

/// The profiles and History, each with a checkbox, and what to know about the
/// file.
struct ExportOptions: View {
  @Bindable var flow: ExportFlow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      // Scrolls only when it has to: a list that fits would show a scroller
      // too, on a Mac that always shows them.
      ViewThatFits(in: .vertical) {
        profiles
        ScrollView { profiles }
      }
      .frame(maxHeight: 220)
      .fixedSize(horizontal: false, vertical: true)
      .background(
        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
      Toggle(isOn: $flow.includesHistory) {
        Text("History", bundle: #bundle, comment: "The export dialog: the checkbox that adds the history to the file.")
          .font(.system(size: 13))
      }
      .toggleStyle(.checkbox)
      .accessibilityIdentifier("clair.exportHistory")
      Text(ExportFlow.privacyNote)
        .font(.system(size: 12))
        .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("clair.exportPrivacyNote")
    }
    .padding(.top, 4)
  }

  private var profiles: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(flow.rows.enumerated()), id: \.offset) { index, row in
        Toggle(isOn: Binding(get: { flow.rows[index].isTicked }, set: { flow.setTicked($0, at: index) })) {
          Text(verbatim: row.name)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .accessibilityIdentifier("clair.exportProfile.\(index)")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
  }
}

struct ExportProgress: View {
  let flow: ExportFlow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ProgressView(value: flow.progress)
        .progressViewStyle(.linear)
        .accessibilityIdentifier("clair.exportProgress")
      Text(flow.phaseText)
        .font(.system(size: 13))
        .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
    }
    .padding(.top, 8)
  }
}

// MARK: The menu item

/// Clair › Export Clair Data… (data-export "Export menu item").
@MainActor
final class ExportMenu: NSObject {
  static let title = String(
    localized: "Export Clair Data…", bundle: #bundle,
    comment: "Application menu item that opens the dialog saving the user's data to a file. Clair is the app's name.")

  let item = NSMenuItem(title: ExportMenu.title, action: #selector(choose), keyEquivalent: "")
  private let host: any ClairHost
  private let settings: @MainActor () -> ClairSettings
  private let shown = MenuDialog()
  /// The dialog showing.
  var dialog: ClairDialog? { shown.dialog }

  init(host: any ClairHost, settings: @escaping @MainActor () -> ClairSettings) {
    self.host = host
    self.settings = settings
    super.init()
    item.target = self
  }

  /// Adds the item right after `importItem`.
  func install(after importItem: NSMenuItem) {
    guard let menu = importItem.menu, menu.index(of: item) < 0 else { return }
    menu.insertItem(item, at: menu.index(of: importItem) + 1)
  }

  @objc func choose() {
    shown.open { [weak self] in self?.show(on: $0) }
  }

  func show(on controller: BrowserWindowController) {
    shown.show(on: controller) {
      let flow = ExportFlow(host: host, settings: settings)
      let window = controller.window
      flow.chooseDestination = { name, done in
        ExportDialog.chooseDestination(named: name, on: window, done: done)
      }
      flow.prepareWindow = { [weak flow] ready in
        // With incognito or guest windows alone, the engine has no window to
        // bring the profiles' tabs back in.
        if BrowserWindowController.hasRegularWindow {
          ready(true)
        } else {
          // The new window comes forward, and again once its tabs are back,
          // so the dialog's does when there's something to read on it.
          flow?.onEnd = { window?.makeKeyAndOrderFront(nil) }
          MenuDialog.openWindow { ready($0 != nil) }
        }
      }
      return ExportDialog.show(flow, on: controller.dialogs)
    }
  }
}
