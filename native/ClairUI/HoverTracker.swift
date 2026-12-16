// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Tells a view when the pointer comes over it and leaves it
/// (migrate-sidebar-to-appkit D16). The hover also ends when the view moves
/// from under a resting pointer, leaves its window or is hidden, and when its
/// window stops being key, unless it `staysWithoutKey`, as the icon buttons'.
/// Views that move while the button is down keep the hover they had.
///
/// The view keeps the tracker and calls `update()` from its
/// `updateTrackingAreas()`, which AppKit calls as the view moves or resizes,
/// and from `viewDidMoveToWindow()` and `viewDidHide()`.
@MainActor
final class HoverTracker: NSObject {
  private weak var view: NSView?
  private let staysWithoutKey: Bool
  private let onChange: (Bool) -> Void
  private var area: NSTrackingArea?
  /// The part of the view at its leading end that hovers as another's, which
  /// covers it there: 0 for most.
  var coveredLeading: CGFloat = 0 {
    didSet { if coveredLeading != oldValue { update() } }
  }

  private(set) var isHovered = false {
    didSet {
      if isHovered != oldValue { onChange(isHovered) }
    }
  }

  init(_ view: NSView, staysWithoutKey: Bool = false, onChange: @escaping (Bool) -> Void) {
    self.view = view
    self.staysWithoutKey = staysWithoutKey
    self.onChange = onChange
    super.init()
    // Every window's, and `keyChanged` picks the view's own. Keeping the
    // window to follow its notifications alone would mean a weak reference
    // to it, which the runtime refuses, and aborts, while the window is
    // being freed and its views still hover.
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(keyChanged), name: name, object: nil)
    }
  }

  /// Follows the view's place and window.
  func update() {
    guard let view else { return }
    // The pointer may rest where the view came to, or left from. Not while the
    // button is down: a drag passes over views without hovering over them.
    let isOver = NSEvent.pressedMouseButtons == 0 ? isPointerOver : isHovered && canBeHovered
    let rect = trackedRect
    if area?.rect != rect || isOver != isHovered { track(rect, in: view, isOver: isOver) }
    isHovered = isOver
  }

  /// Makes the tracking area anew, knowing whether the pointer is in it, so
  /// that AppKit reports the next change. An area keeps no strong hold on its
  /// owner.
  private func track(_ rect: NSRect, in view: NSView, isOver: Bool) {
    if let area { view.removeTrackingArea(area) }
    var options: NSTrackingArea.Options = [.mouseEnteredAndExited]
    options.insert(staysWithoutKey ? .activeAlways : .activeInKeyWindow)
    if isOver { options.insert(.assumeInside) }
    let area = NSTrackingArea(rect: rect, options: options, owner: self)
    view.addTrackingArea(area)
    self.area = area
  }

  /// The part of the view that shows. `visibleRect`, and so a tracking area
  /// with `inVisibleRect`, reaches beyond a view that doesn't clip.
  private var trackedRect: NSRect {
    guard let view else { return .zero }
    var rect = view.bounds.intersection(view.visibleRect)
    rect.size.width = max(0, rect.width - coveredLeading)
    rect.origin.x += coveredLeading
    return rect
  }

  /// Whether the view shows, in its key window unless it `staysWithoutKey`.
  private var canBeHovered: Bool {
    guard let view, let window = view.window else { return false }
    return (window.isKeyWindow || staysWithoutKey) && !view.isHiddenOrHasHiddenAncestor
  }

  /// Whether a test's pointer rests over the view, in place of the real
  /// pointer, which a test can't place.
  var pointerIsOverForTests: (() -> Bool)?

  /// Whether the pointer is over the part of the view that shows.
  private var isPointerOver: Bool {
    if let pointerIsOverForTests { return canBeHovered && pointerIsOverForTests() }
    guard canBeHovered, let view, let window = view.window,
      trackedRect.contains(view.convert(window.mouseLocationOutsideOfEventStream, from: nil))
    else { return false }
    // Another window may be in front of one that isn't key.
    return window.isKeyWindow
      || NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
  }

  @objc private func keyChanged(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, window === view?.window else { return }
    update()
  }

  @objc(mouseEntered:) func mouseEntered(with event: NSEvent) {
    isHovered = true
  }

  @objc(mouseExited:) func mouseExited(with event: NSEvent) {
    isHovered = false
  }
}
