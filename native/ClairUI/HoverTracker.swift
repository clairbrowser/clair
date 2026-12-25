// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Tells a view when the pointer comes over it and leaves it. The hover also
/// ends when the view moves from under a resting pointer, leaves its window
/// or is hidden, and when its window stops being key, unless it
/// `staysWithoutKey`, as the icon buttons'. Views that move while the button
/// is down keep the hover they had.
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
    let activeAlways = isActiveAlways
    if area?.rect != rect || isOver != isHovered || area?.options.contains(.activeAlways) != activeAlways {
      track(rect, in: view, isOver: isOver, activeAlways: activeAlways)
    }
    isHovered = isOver
  }

  /// Whether the area hears the pointer in a window that isn't key: one
  /// that `staysWithoutKey`, and any while a child that stands for its
  /// window has the keyboard, as an area active only in the key window
  /// would hear nothing then.
  private var isActiveAlways: Bool {
    staysWithoutKey || view?.window.map { !$0.isKeyWindow && $0.isKeyForHover } ?? false
  }

  /// Makes the tracking area anew, knowing whether the pointer is in it, so
  /// that AppKit reports the next change. An area keeps no strong hold on its
  /// owner.
  private func track(_ rect: NSRect, in view: NSView, isOver: Bool, activeAlways: Bool) {
    if let area { view.removeTrackingArea(area) }
    var options: NSTrackingArea.Options = [.mouseEnteredAndExited]
    options.insert(activeAlways ? .activeAlways : .activeInKeyWindow)
    if isOver { options.insert(.assumeInside) }
    let area = NSTrackingArea(rect: rect, options: options, owner: self)
    view.addTrackingArea(area)
    self.area = area
    if isOver { lookAgain() }
  }

  /// How long after the turn that made it AppKit may take to follow a new
  /// area: about 15 ms, as measured, with room to spare.
  private static let areaSettles: DispatchTimeInterval = .milliseconds(50)

  /// Looks again at where the pointer is, once AppKit follows the new area:
  /// an area that assumes the pointer inside never reports that it left
  /// before then, and the view would hover until the next `update()`, as a
  /// tab's row did after the pointer swept over it into the sidebar. A turn
  /// later first, which catches most, so the hover doesn't linger.
  private func lookAgain() {
    DispatchQueue.main.async { [weak self] in
      self?.update()
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.areaSettles) { [weak self] in self?.update() }
    }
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
  /// A window whose key child stands for it counts as key.
  private var canBeHovered: Bool {
    guard let view, let window = view.window else { return false }
    return (window.isKeyForHover || staysWithoutKey || pointerIsOverForTests != nil)
      && !view.isHiddenOrHasHiddenAncestor
  }

  /// Whether a test's pointer rests over the view, in place of the real
  /// pointer, which a test can't place. The view hovers in a window that
  /// isn't key then, as a test's window can't be made key everywhere.
  var pointerIsOverForTests: (() -> Bool)?

  /// Whether the pointer is over the part of the view that shows.
  private var isPointerOver: Bool {
    if let pointerIsOverForTests { return canBeHovered && pointerIsOverForTests() }
    guard canBeHovered, let view, let window = view.window,
      trackedRect.contains(view.convert(window.mouseLocationOutsideOfEventStream, from: nil))
    else { return false }
    // Another window may be in front of one that isn't key.
    return window.isKeyForHover
      || NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
  }

  /// The view's window, or a child of it, became key or stopped being. A turn
  /// later: as the keyboard passes between the window and its child, one
  /// resigns before the other becomes key, and the view would stop hovering
  /// between the two, which ends the Esc of a folder's popover.
  @objc private func keyChanged(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, let viewWindow = view?.window,
      window === viewWindow || window.parent === viewWindow
    else { return }
    DispatchQueue.main.async { [weak self] in self?.update() }
  }

  @objc(mouseEntered:) func mouseEntered(with event: NSEvent) {
    isHovered = true
  }

  @objc(mouseExited:) func mouseExited(with event: NSEvent) {
    isHovered = false
  }
}

/// A child window that stands for its parent while it has the keyboard: the
/// parent is drawn as key, and its views hover.
@MainActor
protocol StandsForParentWhileKey: NSWindow {}

extension NSWindow {
  /// Whether the window is key, or a child that stands for it is.
  @MainActor
  var isKeyForHover: Bool {
    isKeyWindow || (childWindows ?? []).contains { $0 is any StandsForParentWhileKey && $0.isKeyWindow }
  }
}
