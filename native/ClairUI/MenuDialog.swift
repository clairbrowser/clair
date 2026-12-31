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
        if let controller { show(controller) }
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
  /// with it once it shows, or with nil when none has in `limit`: Chromium may
  /// refuse one, or it may close before it shows.
  static func openWindow(
    within limit: Duration = .seconds(15), _ opened: @escaping @MainActor (BrowserWindowController?) -> Void
  ) {
    var answered = false
    let answer = { @MainActor (controller: BrowserWindowController?) in
      guard !answered else { return }
      answered = true
      opened(controller)
    }
    BrowserWindowController.whenNextOpens { answer($0) }
    Task { @MainActor in
      try? await Task.sleep(for: limit)
      answer(nil)
    }
    // Chromium's own item's command, which opens a window with no other one
    // open.
    let newWindow = NSMenuItem()
    newWindow.tag = newWindowCommand
    NSApp.sendAction(NSSelectorFromString("commandDispatch:"), to: nil, from: newWindow)
  }

  /// Chromium's IDC_NEW_WINDOW.
  static let newWindowCommand = 34000
}

extension NSWindow {
  /// Calls `block` once the window is on screen, in a later turn of the run
  /// loop.
  func whenShown(_ block: @escaping @MainActor () -> Void) {
    DispatchQueue.main.async { [self] in
      if isVisible {
        block()
      } else {
        WindowShownWaiter.wait(for: self, block)
      }
    }
  }
}

/// Waits for a window to come on screen: AppKit says so as it becomes key, or
/// as its occlusion changes when it doesn't.
@MainActor
private final class WindowShownWaiter: NSObject {
  private static var waiting: Set<WindowShownWaiter> = []

  private weak var window: NSWindow?
  private let block: @MainActor () -> Void

  static func wait(for window: NSWindow, _ block: @escaping @MainActor () -> Void) {
    waiting.insert(WindowShownWaiter(window: window, block: block))
  }

  private init(window: NSWindow, block: @escaping @MainActor () -> Void) {
    self.window = window
    self.block = block
    super.init()
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification] {
      center.addObserver(self, selector: #selector(changed), name: name, object: window)
    }
    center.addObserver(self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: window)
  }

  @objc private func changed() {
    guard window?.isVisible == true else { return }
    closed()
    block()
  }

  @objc private func closed() {
    NotificationCenter.default.removeObserver(self)
    Self.waiting.remove(self)
  }
}
