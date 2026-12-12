// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A view that VoiceOver reads as one element, or, as a group, with its
/// subviews inside (migrate-sidebar-to-appkit D16). A plain `NSView` says it's
/// disabled, and `unknown` would be read out as its role.
class ElementView: NSView {
  /// What VoiceOver's press does, or nil for nothing.
  var onAccessibilityPress: (() -> Void)?
  private let role: NSAccessibility.Role

  init(_ role: NSAccessibility.Role = .unknown, identifier: String) {
    self.role = role
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(role)
    if role == .unknown { setAccessibilityRoleDescription("") }
    setAccessibilityEnabled(true)
    setAccessibilityIdentifier(identifier)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func accessibilityChildren() -> [Any]? { role == .group ? super.accessibilityChildren() : [] }

  override func accessibilityPerformPress() -> Bool {
    guard let onAccessibilityPress else { return false }
    onAccessibilityPress()
    return true
  }

  override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
    if selector == #selector(accessibilityPerformPress) { return onAccessibilityPress != nil }
    return super.isAccessibilitySelectorAllowed(selector)
  }
}

extension NSView {
  /// The press, or the right or middle button's release, that AppKit is
  /// finding a view for, when it's at `point`, in the superview's
  /// coordinates: a view that takes the clicks for all it holds says so
  /// from `hitTest(_:)` only then. VoiceOver and XCUITest find what's under
  /// a point with `hitTest(_:)` too, and the nearest element around the view
  /// it gives is what they read and click. `NSApp.currentEvent` stays the
  /// last event once it's handled, so the event has to be in this window
  /// and at this very point. The left button's drag and release go to the
  /// view its press found.
  func pressBeingHandled(at point: NSPoint) -> NSEvent? {
    guard let event = NSApp.currentEvent, event.window === window, let superview,
      [.leftMouseDown, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp].contains(event.type)
    else { return nil }
    let location = superview.convert(event.locationInWindow, from: nil)
    return abs(location.x - point.x) < 0.5 && abs(location.y - point.y) < 0.5 ? event : nil
  }
}
