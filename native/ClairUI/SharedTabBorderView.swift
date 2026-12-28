// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The yellow border around the card of a tab that another page shares, as
/// in Arc: a line centred on the card's edge, whose width goes from 2 pt to 5
/// pt and back every 2 s while it shows, and stays 2 pt under Reduce Motion.
/// The colour is the same in Light and Dark Mode.
///
/// The view lies over the card, as big as it, and its line reaches past its
/// edges. It takes no clicks, so the page under it does.
final class SharedTabBorderView: NSView {
  /// Arc's yellow: the one that reads as Arc's in a screen recording.
  static let color = NSColor(srgbRed: 1, green: 204 / 255, blue: 0, alpha: 1)
  static let thinnest: CGFloat = 2
  static let thickest: CGFloat = 5
  /// From thinnest to thickest and back, at a steady speed.
  static let period: CFTimeInterval = 2
  static let pulseKey = "clair.sharedPulse"

  let line = CAShapeLayer()
  /// The card's corner radius.
  private var cornerRadius: CGFloat {
    didSet { if cornerRadius != oldValue { needsLayout = true } }
  }
  /// Whether animations are left out, as under Reduce Motion; tests say.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  private var displayOptions: NSObjectProtocol?

  init(cornerRadius: CGFloat) {
    self.cornerRadius = cornerRadius
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = false
    line.fillColor = nil
    line.strokeColor = Self.color.cgColor
    line.lineWidth = Self.thinnest
    layer?.addSublayer(line)
    setAccessibilityElement(false)
    displayOptions = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.updatePulse() }
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    if let displayOptions { NSWorkspace.shared.notificationCenter.removeObserver(displayOptions) }
  }

  /// Shows `border` around `card`, in `parent` above it, or hides it: made the
  /// first time it shows, since few tabs are ever shared.
  static func show(
    _ shows: Bool, _ border: inout SharedTabBorderView?, over card: NSView, in parent: NSView, cornerRadius: CGFloat
  ) {
    if shows, border == nil {
      let view = SharedTabBorderView(cornerRadius: cornerRadius)
      parent.addSubview(constrained: view, positioned: .above, relativeTo: card)
      NSLayoutConstraint.activate(PageCardView.pin(view, to: card))
      border = view
    }
    border?.cornerRadius = cornerRadius
    border?.isHidden = !shows
  }

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The line is a layer in the view's own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    line.frame = bounds
    line.path = CGPath.continuousRoundedRect(bounds, cornerRadius: cornerRadius)
    CATransaction.commit()
  }

  /// Pulses while it shows in a window and Reduce Motion is off; otherwise
  /// the line keeps its thinnest width.
  func updatePulse() {
    guard window != nil, !isHiddenOrHasHiddenAncestor, !reducesMotion() else {
      line.removeAnimation(forKey: Self.pulseKey)
      return
    }
    guard line.animation(forKey: Self.pulseKey) == nil else { return }
    let pulse = CABasicAnimation(keyPath: "lineWidth")
    pulse.fromValue = Self.thinnest
    pulse.toValue = Self.thickest
    pulse.duration = Self.period / 2
    pulse.autoreverses = true
    pulse.repeatCount = .infinity
    pulse.isRemovedOnCompletion = false
    line.add(pulse, forKey: Self.pulseKey)
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updatePulse()
  }

  override func viewDidHide() {
    super.viewDidHide()
    updatePulse()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    updatePulse()
  }
}
