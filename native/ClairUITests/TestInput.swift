// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

@testable import ClairUI

/// The test bundle's principal class, which XCTest makes once as it loads
/// the bundle, before any test: gives every test `TestInput`.
@objc(ClairUITestsSetUp)
final class ClairUITestsSetUp: NSObject {
  nonisolated override init() {
    super.init()
    MainActor.assumeIsolated {
      SystemInput.current = TestInput()
    }
  }
}

/// The tests' pointer and keyboard. Each window has its own, as tests that
/// `await` take turns: at first the pointer is over no window, no button or
/// modifier is down and no window is key, wherever the Mac's pointer and
/// keyboard are. A test says otherwise with `NSView.takePointer()` or
/// `NSWindow.movePointer(to:)`, and `NSWindow.takeKeyboard()`. The Mac's
/// pointer sends the views no entries, moves or exits either: nothing in the
/// tests' process runs AppKit's event loop.
final class TestInput: SystemInput {
  override func pointer(for window: NSWindow?) -> NSPoint {
    window?.pointer?() ?? NSPoint(x: -100_000, y: -100_000)
  }

  override func pointer(in window: NSWindow) -> NSPoint { window.convertPoint(fromScreen: pointer(for: window)) }
  override func isPointerOver(_ window: NSWindow) -> Bool { window.frame.contains(pointer(for: window)) }
  override var pressedButtons: Int { 0 }
  override var modifiers: NSEvent.ModifierFlags { [] }

  override func hasKeyboard(_ window: NSWindow) -> Bool {
    objc_getAssociatedObject(window, &hasKeyboardKey) as? Bool ?? false
  }

  /// Takes the keyboard from the window's parent or its children, which are
  /// told as macOS tells them. The Mac's own keyboard stays where it is.
  override func giveKeyboard(to window: NSWindow, front: Bool = false) {
    if front { window.orderFront(nil) }
    let root = window.parent ?? window
    for other in [root] + (root.childWindows ?? []) where other !== window && hasKeyboard(other) {
      setKeyboard(false, other)
    }
    if !hasKeyboard(window) { setKeyboard(true, window) }
  }

  private func setKeyboard(_ hasKeyboard: Bool, _ window: NSWindow) {
    objc_setAssociatedObject(window, &hasKeyboardKey, hasKeyboard, .OBJC_ASSOCIATION_RETAIN)
    NotificationCenter.default.post(
      name: hasKeyboard ? NSWindow.didBecomeKeyNotification : NSWindow.didResignKeyNotification, object: window)
  }
}

private var hasKeyboardKey: UInt8 = 0
private var pointerKey: UInt8 = 0

extension NSWindow {
  /// Where the test's pointer is on the screen; nil while it's away from the
  /// window.
  fileprivate var pointer: (() -> NSPoint)? {
    get { objc_getAssociatedObject(self, &pointerKey) as? () -> NSPoint }
    set { objc_setAssociatedObject(self, &pointerKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
  }

  /// Puts the test's pointer at `point`, in the window's coordinates, in the
  /// window or beside it; it stays there on the screen. The views learn of it
  /// as they next look, with `hover.update()` or as AppKit lays them out.
  func movePointer(to point: NSPoint) {
    let place = convertPoint(toScreen: point)
    pointer = { place }
  }

  /// Shows the window beside the Mac's screens, where its views animate as in
  /// one on a screen, but for what a display link steps, which gets no frames.
  /// On a screen it would be under the Mac's pointer, and over what someone
  /// else is doing there.
  func showOffScreen() {
    setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
    orderFront(nil)
  }

  /// Makes the window key for ClairUI, but not for AppKit.
  func takeKeyboard() { SystemInput.current.giveKeyboard(to: self) }
}

extension NSView {
  /// Rests the test's pointer on the middle of what shows of the view,
  /// wherever the view goes, in a window that is key.
  func takePointer() {
    guard let window else { return }
    window.contentView?.layoutSubtreeIfNeeded()
    window.takeKeyboard()
    window.pointer = { [weak self] in
      guard let self, let window = self.window else { return .zero }
      let shown = visibleRect.intersection(bounds)
      return window.convertPoint(toScreen: convert(NSPoint(x: shown.midX, y: shown.midY), to: nil))
    }
  }

  /// Takes the test's pointer away from the view's window.
  func losePointer() { window?.pointer = nil }

  /// Stops Core Animation's clock for the view and what it holds: an
  /// animation that starts there stays under way for as long as the test
  /// looks, however slow the machine.
  func holdAnimations() { layer?.speed = 0 }
}
