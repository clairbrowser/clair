// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The revealed sidebar's trailing edge (resize-revealed-sidebar design D1,
/// D3, D5): the grip that resizes the hidden sidebar while it floats over the
/// page, as the split view's divider resizes the docked one. It draws
/// nothing. The root view controller places it across the panel's edge,
/// shows it while the panel rests, and takes its drag, its double-click and
/// VoiceOver's steps through the same placement as the docked divider's.
///
/// A sibling of the panel, not a subview: half of it lies outside the
/// panel's bounds, where a subview takes no press.
final class RevealedSidebarEdge: NSView {
  static let identifier = "clair.revealedSidebarEdge"
  /// How far one of VoiceOver's steps moves the edge.
  static let step: CGFloat = 10

  /// A press that isn't a double-click's second, at a place in the window.
  var onPress: ((NSPoint) -> Void)?
  /// The pointer's place in the window as the press drags.
  var onDrag: ((NSPoint) -> Void)?
  /// The press's release, however its tracking ended.
  var onRelease: (() -> Void)?
  var onDoubleClick: (() -> Void)?
  /// VoiceOver's increment or decrement, by this many points.
  var onStep: ((CGFloat) -> Void)?
  /// The sidebar's width, which VoiceOver reads as the splitter's value.
  var width: () -> CGFloat = { 0 }

  /// Which ways the edge can still move, which the pointer shows.
  private(set) var canNarrow = true
  private(set) var canWiden = true
  /// Where the cursor rectangle was last made, in the window.
  private var cursorFrame = NSRect.null

  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true)
    // The role has the system's own description: no words of Clair's.
    setAccessibilityRole(.splitter)
    setAccessibilityIdentifier(Self.identifier)
    setAccessibilityOrientation(.vertical)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Across the panel's edge, where the split view's grip is across the
  /// docked sidebar's.
  override var intrinsicContentSize: NSSize {
    NSSize(width: BrowserSplitViewController.dividerGrip, height: NSView.noIntrinsicMetric)
  }

  /// A press on it never moves the window, even level with the title bar.
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: The pointer

  /// The root view controller's, after each layout: which ways the edge can
  /// move from where it is. The cursor rectangle is made again when they
  /// change or the edge has moved, which a move without a resize doesn't do
  /// by itself.
  func update(canNarrow: Bool, canWiden: Bool) {
    let frameInWindow = convert(bounds, to: nil)
    guard canNarrow != self.canNarrow || canWiden != self.canWiden || frameInWindow != cursorFrame else { return }
    self.canNarrow = canNarrow
    self.canWiden = canWiden
    window?.invalidateCursorRects(for: self)
  }

  /// Left and right, or one way only at a limit, as the split view's divider
  /// shows.
  var resizeCursor: NSCursor {
    var directions: NSHorizontalDirection.Set = []
    if canNarrow { directions.insert(.left) }
    if canWiden { directions.insert(.right) }
    return .columnResize(directions: directions.isEmpty ? .all : directions)
  }

  override func resetCursorRects() {
    cursorFrame = convert(bounds, to: nil)
    addCursorRect(bounds, cursor: resizeCursor)
  }

  // MARK: The drag (D3)

  /// As `BrowserSplitView` does: the second press of a double-click is
  /// reported instead of tracked, and any other is tracked here until its
  /// release, so the drag has a certain end.
  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      onDoubleClick?()
      return
    }
    guard let window else { return }
    onPress?(event.locationInWindow)
    defer { onRelease?() }
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      onDrag?(next.locationInWindow)
    }
  }

  // MARK: VoiceOver's splitter (D5)

  override func accessibilityValue() -> Any? {
    width()
  }

  override func accessibilityPerformIncrement() -> Bool {
    onStep?(Self.step)
    return true
  }

  override func accessibilityPerformDecrement() -> Bool {
    onStep?(-Self.step)
    return true
  }
}
