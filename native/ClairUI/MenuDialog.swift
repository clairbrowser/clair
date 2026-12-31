// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A dialog a Clair menu item opens: on the frontmost window, on a new window
/// when none is open, and one at a time (browser-import "Import menu item",
/// data-export "Export menu item").
@MainActor
final class MenuDialog {
  /// The dialog showing, and the window it shows on.
  private(set) weak var dialog: ClairDialog?
  private weak var window: NSWindow?
  /// Set while a new window opens for the dialog.
  private var waitingForWindow = false

  /// Brings the dialog's window forward while it shows; otherwise calls `show`
  /// with the window to show it on.
  func open(show: @escaping @MainActor (BrowserWindowController) -> Void) {
    if let dialog, dialog.presenter != nil, let window {
      window.makeKeyAndOrderFront(nil)
      return
    }
    if let controller = BrowserWindowController.main {
      show(controller)
    } else if !waitingForWindow {
      waitingForWindow = true
      Self.openWindow { [weak self] controller in
        self?.waitingForWindow = false
        show(controller)
      }
    }
  }

  /// Shows what `make` makes on `controller`'s window, unless the dialog shows
  /// already.
  func show(on controller: BrowserWindowController, make: () -> ClairDialog) {
    guard dialog?.presenter == nil else { return }
    dialog = make()
    window = controller.window
  }

  /// Opens a browser window, as File › New Window does, and calls `opened`
  /// with it.
  static func openWindow(_ opened: @escaping @MainActor (BrowserWindowController) -> Void) {
    BrowserWindowController.whenNextOpens(opened)
    // Chromium's own item's command, which opens a window with no other one
    // open.
    let newWindow = NSMenuItem()
    newWindow.tag = newWindowCommand
    NSApp.sendAction(NSSelectorFromString("commandDispatch:"), to: nil, from: newWindow)
  }

  /// Chromium's IDC_NEW_WINDOW.
  static let newWindowCommand = 34000
}
