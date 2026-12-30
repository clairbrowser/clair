// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The outline along the fill of the open tab's row while its page is in
/// developer mode, as in Arc: yellow and near black in turn, the same in Light
/// and Dark Mode. It takes no clicks, so the row under it does, and says
/// nothing to VoiceOver, which reads the row's host and port.
final class DeveloperRowOutlineView: NSView {
  static let width: CGFloat = 2
  static let dash: CGFloat = 6
  static let dashColor = NSColor(srgbRed: 30 / 255, green: 30 / 255, blue: 30 / 255, alpha: 1)

  /// The yellow line, and the dashes over it.
  private let line = CAShapeLayer()
  private let dashes = CAShapeLayer()

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    for (shape, color) in [(line, SharedTabBorderView.color), (dashes, Self.dashColor)] {
      shape.fillColor = nil
      shape.lineWidth = Self.width
      shape.strokeColor = color.cgColor
      layer?.addSublayer(shape)
    }
    dashes.lineDashPattern = [NSNumber(value: Self.dash), NSNumber(value: Self.dash)]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    // Inside the fill's edge, as the shared tab's ring is.
    let half = Self.width / 2
    let path = CGPath.continuousRoundedRect(
      bounds.insetBy(dx: half, dy: half), cornerRadius: Metrics.Row.cornerRadius - half)
    for shape in [line, dashes] {
      shape.frame = bounds
      shape.contentsScale = window?.backingScaleFactor ?? 2
      shape.path = path
    }
    CATransaction.commit()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }
}
