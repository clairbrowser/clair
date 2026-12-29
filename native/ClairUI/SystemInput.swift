// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Where the pointer is and which window has the keyboard, as macOS has them.
/// All of ClairUI asks here, never `NSEvent` or `NSWindow` itself, so the
/// unit tests put a pointer and a keyboard of their own in their place, once
/// for all of them (`TestInput`): the Mac's are shared with whatever else runs
/// on it.
@MainActor
class SystemInput {
  static var current = SystemInput()

  init() {}

  /// Where the pointer is on the screen. `window` is the one that asks: a
  /// test's pointer is over its own window alone.
  func pointer(for window: NSWindow?) -> NSPoint { NSEvent.mouseLocation }

  /// Where the pointer is in `window`'s coordinates, in it or not.
  func pointer(in window: NSWindow) -> NSPoint { window.mouseLocationOutsideOfEventStream }

  /// Whether `window` is the one in front where the pointer is.
  func isPointerOver(_ window: NSWindow) -> Bool {
    NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
  }

  /// The mouse buttons that are down, as `NSEvent.pressedMouseButtons`.
  var pressedButtons: Int { NSEvent.pressedMouseButtons }

  /// The modifier keys that are down.
  var modifiers: NSEvent.ModifierFlags { NSEvent.modifierFlags }

  /// Whether `window` is key.
  func hasKeyboard(_ window: NSWindow) -> Bool { window.isKeyWindow }

  /// Makes `window` key, and first brings it to the front if `front`.
  func giveKeyboard(to window: NSWindow, front: Bool = false) {
    if front { window.makeKeyAndOrderFront(nil) } else { window.makeKey() }
  }
}
