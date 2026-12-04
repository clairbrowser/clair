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
