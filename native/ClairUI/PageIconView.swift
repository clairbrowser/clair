// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A page's icon, centred in its frame: its favicon, a spinner while it loads
/// without one, or a symbol or blank square that stands for it. It draws all
/// but the spinner in its own bounds and centres the spinner by constraints; its
/// intrinsic size is what it shows, and its container gives it the room it's
/// centred in.
final class PageIconView: ElementView {
  enum Icon: Equatable {
    case favicon(NSImage)
    case spinner
    /// The page has none.
    case globe(size: CGFloat)
    /// The page has none, in the tab switcher: a faint rounded square the
    /// favicon's size, as in Arc.
    case blank
    /// Incognito's new tab: the crossed-out eye, near-white like the header's
    /// badge, as in Arc.
    case incognito
  }

  /// The symbols' size, in a tab's row.
  static let symbolSize: CGFloat = 13
  /// How large the crossed-out eye is drawn.
  private static let incognitoSize = NSSize(width: 17.5, height: 14)
  /// The globe's share of a favicon's size, where a pin's icon shows.
  static let pinGlobeShare: CGFloat = 0.8
  /// The blank square's corner radius, as a share of its size: 4.5 pt at 16.
  private static let blankRadiusShare: CGFloat = 4.5 / 16

  var icon: Icon? {
    didSet { if icon != oldValue { show() } }
  }
  var faviconSize = Metrics.Row.faviconSize {
    didSet {
      guard faviconSize != oldValue else { return }
      invalidateIntrinsicContentSize()
      needsDisplay = true
    }
  }

  /// The symbol it draws, in its colour, for `.globe` and `.incognito`.
  private var symbol: (image: NSImage, color: NSColor)?
  private var spinner: NSProgressIndicator?

  init() {
    super.init(identifier: "clair.tabFavicon")
    wantsLayer = true
    // What it draws is in its middle, so it's drawn again as it resizes.
    layerContentsRedrawPolicy = .duringViewResize
  }

  /// Clicks and hover are the view's it's in.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private func show() {
    symbol = nil
    if icon != .spinner, let spinner {
      spinner.stopAnimation(nil)
      spinner.removeFromSuperview()
      self.spinner = nil
    }
    switch icon {
    case .spinner where spinner == nil:
      let spinner = NSProgressIndicator()
      spinner.style = .spinning
      spinner.controlSize = .small
      spinner.isIndeterminate = true
      addSubview(constrained: spinner)
      NSLayoutConstraint.activate([
        spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
        spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
      spinner.startAnimation(nil)
      self.spinner = spinner
    case .globe(let size):
      symbol = Self.symbol("globe", size: size).map { ($0, .secondaryLabelColor) }
    case .incognito:
      symbol = Self.symbol("eye.slash", size: Self.symbolSize).map { ($0, .primary(opacity: 0.94)) }
    case .favicon, .blank, .spinner, nil:
      break
    }
    invalidateIntrinsicContentSize()
    needsDisplay = true
  }

  private static func symbol(_ name: String, size: CGFloat) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: .regular))
  }

  /// The size of what it shows.
  override var intrinsicContentSize: NSSize {
    switch icon {
    case .favicon, .blank: NSSize(width: faviconSize, height: faviconSize)
    case .globe, .incognito: symbol?.image.size ?? .zero
    case .spinner: spinner?.intrinsicContentSize ?? .zero
    case nil: NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    switch icon {
    case .favicon(let favicon):
      NSGraphicsContext.current?.imageInterpolation = .high
      favicon.draw(
        in: centred(NSSize(width: faviconSize, height: faviconSize)), from: .zero, operation: .sourceOver,
        fraction: 1, respectFlipped: true, hints: nil)
    case .blank:
      guard let context = NSGraphicsContext.current?.cgContext else { return }
      context.addPath(
        CGPath.continuousRoundedRect(
          centred(NSSize(width: faviconSize, height: faviconSize)), cornerRadius: faviconSize * Self.blankRadiusShare))
      context.setFillColor(SwitcherFill.blankIconColor.cgColor)
      context.fillPath()
    case .globe, .incognito:
      guard let symbol, let context = NSGraphicsContext.current?.cgContext else { return }
      let scale = window?.backingScaleFactor ?? 2
      SymbolDrawing.draw(
        symbol.image, color: symbol.color, in: SymbolDrawing.rect(of: symbol.image, centredIn: bounds, scale: scale),
        scale: scale, context: context)
    case .spinner, nil:
      break
    }
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsDisplay = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  /// `size` in the middle of the view, on whole pixels.
  private func centred(_ size: NSSize) -> NSRect {
    backingAlignedRect(
      NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height),
      options: .alignAllEdgesNearest)
  }

  // MARK: Accessibility

  /// Where the icon is drawn, not the room around it.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let drawn: NSRect
    switch icon {
    case .favicon, .blank: drawn = centred(NSSize(width: faviconSize, height: faviconSize))
    case .globe: drawn = centred(NSSize(width: Self.symbolSize, height: Self.symbolSize))
    case .incognito: drawn = centred(Self.incognitoSize)
    case .spinner: drawn = spinner?.frame ?? bounds
    case nil: drawn = bounds
    }
    return window.convertToScreen(convert(drawn, to: nil))
  }
}
