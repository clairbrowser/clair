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
/// The hover is where the pointer is, not what AppKit last said: its entered
/// and exited events only prompt a look, and so does every move of the
/// pointer in the window while a view hovers (`HoverWatch`). A view whose
/// exit AppKit never sends, as when the pointer leaves an area before AppKit
/// has heard of it, stops hovering at the pointer's next move.
///
/// The view keeps the tracker and calls `update()` from its
/// `updateTrackingAreas()`, which AppKit calls as the view moves or resizes,
/// and from `viewDidMoveToWindow()` and `viewDidHide()`.
///
/// AppKit's areas know nothing of what's in front of them, so a view that shows
/// over others, as the downloads list over the tabs, says so with `cover(_:)`:
/// nothing under it hovers, or shows its tooltip, where it is.
@MainActor
final class HoverTracker: NSObject {
  /// The views that cover others in their windows.
  private static let covers = NSHashTable<NSView>.weakObjects()

  static func cover(_ view: NSView) { covers.add(view) }
  static func uncover(_ view: NSView) { covers.remove(view) }

  /// Whether a view the tracker's isn't in, and doesn't hold, is over it where
  /// the pointer is.
  private var isCovered: Bool {
    guard let view, let window = view.window else { return false }
    return Self.covers.allObjects.contains { cover in
      cover.window === window && !cover.isHiddenOrHasHiddenAncestor && !view.isDescendant(of: cover)
        && !cover.isDescendant(of: view)
        && cover.bounds.contains(cover.convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }
  }

  private weak var view: NSView?
  private let staysWithoutKey: Bool
  private let onChange: (Bool) -> Void
  private var area: NSTrackingArea?
  /// The part of the view at its leading end that hovers as another's, which
  /// covers it there: 0 for most.
  var coveredLeading: CGFloat = 0 {
    didSet { if coveredLeading != oldValue { update() } }
  }

  /// The pointer moved over the view, or may have.
  var onMove: () -> Void = {}

  private(set) var isHovered = false {
    didSet {
      guard isHovered != oldValue else { return }
      HoverWatch.shared.tracker(self, isHovered: isHovered, in: view?.window)
      onChange(isHovered)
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
    if area?.rect != rect || area?.options.contains(.activeAlways) != activeAlways {
      track(rect, in: view, activeAlways: activeAlways)
    }
    isHovered = isOver
    if isOver { onMove() }
  }

  /// Ends the hover where the pointer rests, as the view is lifted into a
  /// drag; the next look finds it again.
  func end() { isHovered = false }

  /// Whether the area hears the pointer in a window that isn't key: one
  /// that `staysWithoutKey`, and any while a child that stands for its
  /// window has the keyboard, as an area active only in the key window
  /// would hear nothing then.
  private var isActiveAlways: Bool {
    staysWithoutKey || view?.window.map { !$0.isKeyWindow && $0.isKeyForHover } ?? false
  }

  /// Makes the tracking area anew, where the view is now. It never says
  /// that the pointer is inside (`assumeInside`): AppKit then owes an exit
  /// that it doesn't send when the pointer has left by the time it hears of
  /// the area. An area keeps no strong hold on its owner.
  private func track(_ rect: NSRect, in view: NSView, activeAlways: Bool) {
    if let area { view.removeTrackingArea(area) }
    var options: NSTrackingArea.Options = [.mouseEnteredAndExited]
    options.insert(activeAlways ? .activeAlways : .activeInKeyWindow)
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
      trackedRect.contains(view.convert(window.mouseLocationOutsideOfEventStream, from: nil)), !isCovered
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
    if !isCovered { isHovered = true }
  }

  @objc(mouseExited:) func mouseExited(with event: NSEvent) {
    isHovered = false
  }
}

/// Looks again at the views that hover whenever the pointer may have left
/// them with no exit from AppKit: as it moves in their window or leaves it,
/// and as a button comes up or a menu closes, during which no move is heard.
/// Each window with a view that hovers gets one area over all of it, made
/// once and never remade, so no move is missed.
@MainActor
final class HoverWatch: NSObject {
  static let shared = HoverWatch()
  private let hovered = NSHashTable<HoverTracker>.weakObjects()

  override private init() {
    super.init()
    // A turn later: the button is up by then, and what the release did is
    // done.
    NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp, .otherMouseUp]) { [weak self] event in
      DispatchQueue.main.async { self?.look() }
      return event
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(menuClosed), name: NSMenu.didEndTrackingNotification, object: nil)
  }

  /// A view came under the pointer in `window`, or stopped being.
  fileprivate func tracker(_ tracker: HoverTracker, isHovered: Bool, in window: NSWindow?) {
    guard isHovered else { return hovered.remove(tracker) }
    hovered.add(tracker)
    // The window's frame view, which outlives its content view. The area is
    // found by its owner: a table of windows would hold each weakly, which
    // the runtime refuses of one being freed.
    guard let root = window?.contentView.map({ $0.superview ?? $0 }),
      !root.trackingAreas.contains(where: { $0.owner === self })
    else { return }
    root.addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  /// Each view that hovers looks at where the pointer is.
  private func look() {
    for tracker in hovered.allObjects { tracker.update() }
  }

  @objc private func menuClosed() {
    DispatchQueue.main.async { [weak self] in self?.look() }
  }

  @objc(mouseMoved:) func mouseMoved(with event: NSEvent) { look() }
  @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { look() }
  @objc(mouseExited:) func mouseExited(with event: NSEvent) { look() }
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
