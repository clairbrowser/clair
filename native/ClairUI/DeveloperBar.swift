// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The developer bar's own colours, which follow the window's appearance:
/// near white or dark grey, and its stripes about two levels of 255 from it,
/// as Arc's are.
enum DeveloperBarFill {
  static let background = NSColor(name: "clair.developerBar") { appearance in
    NSColor(srgbWhite: appearance.isDark ? 43 : 252)
  }
  static let stripe = NSColor(name: "clair.developerBarStripe") { appearance in
    NSColor(srgbWhite: appearance.isDark ? 47 : 249)
  }
}

extension NSColor {
  /// An opaque grey, `level` of 255.
  fileprivate convenience init(srgbWhite level: CGFloat) {
    self.init(srgbRed: level / 255, green: level / 255, blue: level / 255, alpha: 1)
  }
}

/// The developer bar's stripes, behind its controls: bands at 45° that run
/// down towards the trailing end. It takes no clicks, so the bar does.
final class DeveloperBarStripesView: NSView {
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    let pitch = Metrics.DeveloperBar.stripePitch, width = Metrics.DeveloperBar.stripeWidth
    let height = bounds.height
    let path = NSBezierPath()
    var x = -((height / pitch).rounded(.up) * pitch)
    while x < bounds.width {
      path.move(to: NSPoint(x: x, y: 0))
      path.line(to: NSPoint(x: x + width, y: 0))
      path.line(to: NSPoint(x: x + width + height, y: height))
      path.line(to: NSPoint(x: x + height, y: height))
      path.close()
      x += pitch
    }
    DeveloperBarFill.stripe.setFill()
    path.fill()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsDisplay = true
  }
}

/// The thin line between two groups of the developer bar's controls, in the
/// middle of its room.
final class DeveloperBarLineView: NSView {
  private let line = NSBox()

  init() {
    super.init(frame: .zero)
    line.boxType = .custom
    line.borderWidth = 0
    line.fillColor = .separatorColor
    addSubview(constrained: line)
    NSLayoutConstraint.activate([
      line.widthAnchor.constraint(equalToConstant: Metrics.DeveloperBar.lineSize.width),
      line.heightAnchor.constraint(equalToConstant: Metrics.DeveloperBar.lineSize.height),
      line.centerXAnchor.constraint(equalTo: centerXAnchor), line.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var intrinsicContentSize: NSSize {
    NSSize(width: Metrics.DeveloperBar.lineRoom, height: Metrics.DeveloperBar.lineSize.height)
  }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
