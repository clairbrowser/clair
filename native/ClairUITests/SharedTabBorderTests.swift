// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// The border around a shared tab's card (show-shared-tab-as-arc D3). Which
/// card has it is `PageAreaTests`'.
@MainActor
struct SharedTabBorderTests {
  /// Shown in a window, it pulses between Arc's widths; hidden, out of the
  /// window or under Reduce Motion, it runs no animation and is 2 pt wide.
  @Test func itPulsesOnlyWhileItShows() throws {
    let border = SharedTabBorderView(cornerRadius: 8)
    border.reducesMotion = { false }
    func pulse() -> CABasicAnimation? {
      border.line.animation(forKey: SharedTabBorderView.pulseKey) as? CABasicAnimation
    }
    #expect(pulse() == nil)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = border
    let shown = try #require(pulse())
    #expect(shown.fromValue as? CGFloat == 2 && shown.toValue as? CGFloat == 5)
    #expect(shown.duration == 1 && shown.autoreverses && shown.repeatCount == .infinity)
    border.isHidden = true
    #expect(pulse() == nil)
    border.isHidden = false
    #expect(pulse() != nil)
    border.reducesMotion = { true }
    border.updatePulse()
    #expect(pulse() == nil && border.line.lineWidth == 2)
  }

  /// The line runs along the card's edge, half outside it.
  @Test func theLineFollowsTheCardsEdge() {
    let border = SharedTabBorderView(cornerRadius: 8)
    border.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
    border.layoutSubtreeIfNeeded()
    #expect(border.line.path?.boundingBoxOfPath == border.bounds)
    #expect(!border.clipsToBounds && border.layer?.masksToBounds == false)
  }
}
