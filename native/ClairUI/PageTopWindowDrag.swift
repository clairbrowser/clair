// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Whether a drag from the top of the page moves the window. Read at each
/// press, so a change applies to open windows at once. The Settings window
/// shows it as "Allow window dragging from the top of webpages".
struct WindowDragPreference {
  static let key = "ClairDragWindowFromPageTop"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    defaults.register(defaults: [Self.key: true])
  }

  var isEnabled: Bool {
    defaults.bool(forKey: Self.key)
  }
}

/// When a drag from the top of the page moves the window, as in Arc: a press
/// in the strip under the arrow cursor arms it, and the press's first drag
/// moves the window if the cursor is still the arrow. Any other cursor (the
/// I-beam over text, the hand over links, a page's own cursor) leaves the
/// drag to the page, and so does a scrollbar that can scroll, whose cursor is
/// the arrow. A page that cancels the press under the arrow cursor, as
/// some canvas apps and maps do, loses the drag to the window, as in Arc:
/// keeping it would need the renderer's input acknowledgements through the
/// contract.
struct PageTopWindowDrag {
  /// How far below the card's top the strip reaches, the card's header and
  /// infobars included: a press 59 pt below it can move the window, one at
  /// 60 pt can't.
  static let reach: CGFloat = 60

  /// A left mouse event seen by the strip's hit test.
  struct Event {
    enum Kind {
      case press
      case drag
    }

    var kind: Kind
    /// Shared by a press and its drags.
    var number: Int
    var isInStrip = true
    var clickCount = 1
    var hasModifiers = false
    var cursorIsArrow: Bool
    /// Whether the pointer is over a scrollbar of the page that can scroll.
    var isOverScrollbar = false
  }

  /// The press whose first drag moves the window.
  private(set) var armedPress: Int?

  /// Whether the strip takes a press itself: in a window that isn't key,
  /// Chromium doesn't pass the first press to the page, so the strip takes
  /// it, and AppKit's title bar can't.
  static func takesPress(_ event: Event, isWindowKey: Bool) -> Bool {
    event.kind == .press && !isWindowKey && event.isInStrip
  }

  /// Whether a press the strip took moves the window on its first drag. The
  /// cursor doesn't count, nor does a scrollbar: Chromium updates neither in
  /// such a window, and the page wouldn't get the press anyway.
  static func dragsTakenPress(_ event: Event, isEnabled: Bool) -> Bool {
    isEnabled && event.clickCount == 1 && !event.hasModifiers
  }

  /// Takes in an event and says whether the window should move now. Both
  /// AppKit and Chromium hit-test a press, so a press may come in twice.
  mutating func handle(_ event: Event, isEnabled: Bool) -> Bool {
    switch event.kind {
    case .press:
      let arms =
        isEnabled && event.isInStrip && event.clickCount == 1 && !event.hasModifiers && event.cursorIsArrow
        && !event.isOverScrollbar
      armedPress = arms ? event.number : nil
      return false
    case .drag:
      guard let press = armedPress, press == event.number else { return false }
      armedPress = nil
      return isEnabled && event.cursorIsArrow && !event.isOverScrollbar
    }
  }
}

/// After the window server takes a window drag, drags that still reach the
/// app mean it didn't start: they're kept from the page, and so is the
/// release if they went more than 1 pt, so the page neither selects nor
/// clicks.
struct WindowDragSafetyNet {
  private(set) var distance = CGVector.zero

  mutating func drag(dx: CGFloat, dy: CGFloat) {
    distance.dx += abs(dx)
    distance.dy += abs(dy)
  }

  var keepsRelease: Bool {
    hypot(distance.dx, distance.dy) > 1
  }
}

/// A transparent strip over the top of the page.
///
/// In a key window it never takes a press: Chromium's page view hit-tests the
/// window for every mouse event, so the strip's hit test sees the press and
/// its first drag, and feeds them to `PageTopWindowDrag`. In a window that
/// isn't key, it takes the first press itself (`PageTopWindowDrag.takesPress`).
final class PageTopDragStrip: NSView {
  /// Whether dragging from the top of the page is on for this window now.
  var isEnabled: () -> Bool = { false }
  /// Whether the pointer is over a scrollbar of the strip's page.
  var isOverScrollbar: () -> Bool = { false }
  /// Moves the window, from the drag event that started it.
  var onDragWindow: (NSEvent) -> Void = { _ in }

  private static let modifiers: NSEvent.ModifierFlags = [.shift, .control, .option, .command]
  private var rule = PageTopWindowDrag()
  /// Whether the press the strip took moves the window on its first drag.
  private var dragsTakenPress = false

  /// A transparent view answers YES by default, which would let AppKit's
  /// title bar move the window from a press the strip takes.
  override var mouseDownCanMoveWindow: Bool { false }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func mouseDown(with event: NSEvent) {
    let observed = PageTopWindowDrag.Event(
      kind: .press, number: event.eventNumber, clickCount: event.clickCount,
      hasModifiers: !event.modifierFlags.intersection(Self.modifiers).isEmpty, cursorIsArrow: true)
    dragsTakenPress = PageTopWindowDrag.dragsTakenPress(observed, isEnabled: isEnabled())
  }

  override func mouseDragged(with event: NSEvent) {
    guard dragsTakenPress else { return }
    dragsTakenPress = false
    onDragWindow(event)
  }

  override func mouseUp(with event: NSEvent) {
    dragsTakenPress = false
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, let event = NSApp.currentEvent, event.window === window else { return nil }
    let kind: PageTopWindowDrag.Event.Kind
    switch event.type {
    case .leftMouseDown: kind = .press
    case .leftMouseDragged: kind = .drag
    default: return nil
    }
    let isInStrip = bounds.contains(convert(event.locationInWindow, from: nil))
    // Asked only when the answer counts: every drag in the window comes here.
    let asksScrollbar = kind == .press ? isInStrip : rule.armedPress == event.eventNumber
    let observed = PageTopWindowDrag.Event(
      kind: kind,
      number: event.eventNumber,
      isInStrip: isInStrip,
      clickCount: event.clickCount,
      hasModifiers: !event.modifierFlags.intersection(Self.modifiers).isEmpty,
      cursorIsArrow: NSCursor.current === NSCursor.arrow,
      isOverScrollbar: asksScrollbar && isOverScrollbar())
    if PageTopWindowDrag.takesPress(observed, isWindowKey: window.map(SystemInput.current.hasKeyboard) ?? false) {
      return self
    }
    if rule.handle(observed, isEnabled: isEnabled()) {
      onDragWindow(event)
    }
    return nil
  }
}
