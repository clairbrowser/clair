// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The import dialog: `ImportFlow`'s steps on a stepped `ClairDialog`, its
/// card the same width on every step.
@MainActor
enum ImportDialog {
  /// Wide enough for the second step's two columns.
  static let width: CGFloat = 560
  static var contentWidth: CGFloat { ClairDialogView.contentWidth(forCardWidth: width) }

  /// Shows the flow on `presenter`'s window. `chooseFile` asks for Safari's
  /// export with a file panel.
  @discardableResult
  static func show(
    _ flow: ImportFlow, on presenter: ClairDialogPresenter, chooseFile: @escaping @MainActor (ImportFlow) -> Void,
    completion: @escaping @MainActor () -> Void = {}
  ) -> ClairDialog {
    let dialog = ClairDialog(page(for: flow, chooseFile: chooseFile))
    follow(flow, in: dialog, chooseFile: chooseFile)
    flow.confirmAdBlocker = { [weak dialog] answer in
      guard let dialog else { return }
      AdBlockerQuestion.swap(into: dialog, answer: answer)
    }
    presenter.show(dialog) { _ in completion() }
    return dialog
  }

  /// Keeps the card's title and buttons following the flow; its content
  /// views follow it themselves.
  private static func follow(
    _ flow: ImportFlow, in dialog: ClairDialog, chooseFile: @escaping @MainActor (ImportFlow) -> Void
  ) {
    withObservationTracking {
      _ = (flow.step, flow.title, flow.defaultButtonTitle, flow.detailsAction, flow.canProceed, flow.sources.count)
    } onChange: { [weak dialog, weak flow] in
      Task { @MainActor in
        guard let dialog, let flow, dialog.presenter != nil else { return }
        let shown = dialog.pages[0]
        // Not under a question on the card, whose own button has the focus.
        let buttonChanged =
          dialog.pages.count == 1
          && (shown.title != flow.title || shown.buttons.last?.title != flow.defaultButtonTitle)
        dialog.updateFirst { $0 = page(for: flow, chooseFile: chooseFile) }
        // A new step's default button, or a step's new one, as Choose File…
        // turning into Import, takes the keyboard focus, so its ring is
        // drawn around it rather than where the old button was.
        if buttonChanged {
          // Once SwiftUI has laid out the new step's buttons.
          Task { @MainActor in dialog.focusDefaultButton() }
        }
        follow(flow, in: dialog, chooseFile: chooseFile)
      }
    }
  }

  static func page(for flow: ImportFlow, chooseFile: @escaping @MainActor (ImportFlow) -> Void) -> ClairDialogPage {
    page(for: ImportStepContent.current(of: flow, chooseFile: chooseFile))
  }

  /// The card for a step: its content, with Cancel before the import runs and
  /// Done on the summary.
  static func page(for content: ImportStepContent) -> ClairDialogPage {
    var buttons: [ClairDialogButton] = []
    if let proceed = content.proceed {
      buttons = [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel),
        ClairDialogButton(
          title: proceed.title, role: .default, isEnabled: proceed.isEnabled, action: { _ in proceed.action() }),
      ]
    } else if content.step == .summary {
      buttons = [
        ClairDialogButton(
          title: String(
            localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
          role: .default)
      ]
    }
    return ClairDialogPage(
      title: content.title, message: content.message, content: content.content, buttons: buttons, width: width,
      escapePressesDefault: content.step == .summary, isStepped: true,
      backButton: content.back.map { back in
        ClairDialogButton(title: ImportStepContent.backTitle, role: .cancel, action: { _ in back() })
      })
  }

  /// Asks the user to allow access to a protected source's data folder,
  /// with an open panel on `window` opened on the folder, as Dia does:
  /// choosing it is what macOS takes as the user's consent.
  static func requestAccess(
    to folder: URL, of source: any ImportSource, on window: NSWindow?, done: @escaping @MainActor (Bool) -> Void
  ) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.directoryURL = folder
    panel.message = accessMessage(for: source)
    panel.prompt = String(
      localized: "Allow Access", bundle: #bundle,
      comment: """
        Import: the button of the folder panel that lets Clair read another browser's data. The panel's message \
        names this button.
        """)
    let finish: (NSApplication.ModalResponse) -> Void = { response in
      MainActor.assumeIsolated { done(response == .OK) }
    }
    if let window = window?.attachedSheet ?? window {
      panel.beginSheetModal(for: window, completionHandler: finish)
    } else {
      panel.begin(completionHandler: finish)
    }
  }

  /// The access panel's message (browser-import "Access to protected data").
  static func accessMessage(for source: any ImportSource) -> String {
    let name = source.id == "chrome" ? "Google Chrome" : source.name
    return String(
      localized: "Select “Allow Access” to let Clair access your \(name) data.", bundle: #bundle,
      comment: """
        Import: the message of the folder panel that lets Clair read another browser's data. The placeholder is \
        the browser's name, such as Google Chrome. “Allow Access” is the panel's button: use its translation.
        """)
  }

  /// Asks for Safari's export with an open panel on `window`.
  static func chooseSafariFile(for flow: ImportFlow, on window: NSWindow?) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.zip, .folder]
    panel.message = String(
      localized: "Choose the .zip Safari exported, or the folder it unpacks to.", bundle: #bundle,
      comment: "Import from Safari: the message of the file panel that picks Safari's exported browsing data.")
    let done: (NSApplication.ModalResponse) -> Void = { response in
      if response == .OK, let url = panel.url {
        flow.chooseSafariFile(url)
      }
    }
    if let window = window?.attachedSheet ?? window {
      panel.beginSheetModal(for: window, completionHandler: done)
    } else {
      panel.begin(completionHandler: done)
    }
  }
}

// MARK: The menu item

/// Clair › Import from Another Browser… (browser-import "Import menu item"):
/// the dialog on the frontmost window, on a new window when none is open,
/// and one dialog at a time.
@MainActor
final class ImportMenu: NSObject {
  static let title = String(
    localized: "Import from Another Browser…", bundle: #bundle,
    comment: "Application menu item that opens the dialog importing bookmarks, history and more from another browser.")

  let item = NSMenuItem(title: ImportMenu.title, action: #selector(choose), keyEquivalent: "")
  private let host: any ClairHost
  private let environment: () -> ImportEnvironment
  /// The dialog showing, and the window it shows on.
  private(set) weak var dialog: ClairDialog?
  private weak var dialogWindow: NSWindow?
  /// Set while a new window opens for the dialog.
  private var waitingForWindow = false

  init(host: any ClairHost, environment: @escaping () -> ImportEnvironment = { .current }) {
    self.host = host
    self.environment = environment
    super.init()
    item.target = self
  }

  /// Adds the item to the Clair menu where Chromium's "Import Bookmarks and
  /// Settings…" stood, after Clear Browsing Data…, or else after Settings….
  func install(in mainMenu: NSMenu?) {
    guard let appMenu = mainMenu?.items.first?.submenu, appMenu.index(of: item) < 0 else { return }
    appMenu.insertItem(item, at: Self.insertionIndex(in: appMenu))
  }

  /// Chromium's IDC_IMPORT_SETTINGS and IDC_CLEAR_BROWSING_DATA. The items
  /// are found by their command tags, since their titles are in Chromium's
  /// language.
  static let importSettingsTag = 40014
  static let clearBrowsingDataTag = 40013

  static func insertionIndex(in appMenu: NSMenu) -> Int {
    for tag in [importSettingsTag, clearBrowsingDataTag, SettingsWindowController.menuTag] {
      if let index = appMenu.items.firstIndex(where: { $0.tag == tag }) {
        return index + 1
      }
    }
    return min(1, appMenu.numberOfItems)
  }

  @objc func choose() {
    if let dialog, dialog.presenter != nil, let window = dialogWindow {
      window.makeKeyAndOrderFront(nil)
      return
    }
    if let controller = BrowserWindowController.main {
      show(on: controller)
    } else if !waitingForWindow {
      waitingForWindow = true
      BrowserWindowController.whenNextOpens { [weak self] controller in
        guard let self else { return }
        waitingForWindow = false
        show(on: controller)
      }
      // Chromium's File › New Window, which opens a window with no other one
      // open.
      let newWindow = NSMenuItem()
      newWindow.tag = Self.newWindowCommand
      NSApp.sendAction(NSSelectorFromString("commandDispatch:"), to: nil, from: newWindow)
    }
  }

  /// Chromium's IDC_NEW_WINDOW.
  static let newWindowCommand = 34000

  func show(on controller: BrowserWindowController) {
    guard dialog?.presenter == nil else { return }
    let flow = ImportFlow(host: host, environment: environment())
    let window = controller.window
    flow.requestAccess = { folder, source, done in
      ImportDialog.requestAccess(to: folder, of: source, on: window, done: done)
    }
    dialog = ImportDialog.show(flow, on: controller.dialogs) { flow in
      ImportDialog.chooseSafariFile(for: flow, on: window)
    }
    dialogWindow = window
  }
}
