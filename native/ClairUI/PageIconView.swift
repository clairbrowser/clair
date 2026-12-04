// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A page's icon, centred in its frame: its favicon, a spinner while it loads
/// without one, or a symbol that stands for it (migrate-sidebar-to-appkit
/// D17).
final class PageIconView: ElementView {
  enum Icon: Equatable {
    case favicon(NSImage)
    case spinner
    /// The page has none.
    case globe(size: CGFloat)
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

  var icon: Icon? {
    didSet { if icon != oldValue { show(replacing: oldValue) } }
  }
  var faviconSize = Metrics.Row.faviconSize {
    didSet { if faviconSize != oldValue { needsLayout = true } }
  }

  private let image = FaviconView()
  private let symbol = SymbolView()
  private var spinner: NSProgressIndicator?

  init() {
    super.init(identifier: "clair.tabFavicon")
    image.isHidden = true
    symbol.isHidden = true
    addSubview(image)
    addSubview(symbol)
  }

  /// Clicks and hover are the view's it's in.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private func show(replacing old: Icon?) {
    image.image = nil
    image.isHidden = true
    symbol.isHidden = true
    if icon != .spinner, let spinner {
      spinner.stopAnimation(nil)
      spinner.removeFromSuperview()
      self.spinner = nil
    }
    switch icon {
    case .favicon(let favicon):
      image.image = favicon
      image.isHidden = false
    case .spinner where spinner == nil:
      let spinner = NSProgressIndicator()
      spinner.style = .spinning
      spinner.controlSize = .small
      spinner.isIndeterminate = true
      spinner.sizeToFit()
      addSubview(spinner)
      spinner.startAnimation(nil)
      self.spinner = spinner
    case .globe(let size):
      symbol.show("globe", size: size)
      symbol.color = .secondaryLabelColor
      symbol.isHidden = false
    case .incognito:
      symbol.show("eye.slash", size: Self.symbolSize)
      symbol.color = .primary(opacity: 0.94)
      symbol.isHidden = false
    case .spinner, nil:
      break
    }
    needsLayout = true
  }

  /// The size of what it draws, which a view that places it by its own
  /// rounding gives it.
  var contentSize: NSSize {
    switch icon {
    case .favicon: NSSize(width: faviconSize, height: faviconSize)
    case .globe, .incognito: symbol.image?.size ?? .zero
    case .spinner: spinner?.frame.size ?? .zero
    case nil: .zero
    }
  }

  override func layout() {
    super.layout()
    image.frame = centred(NSSize(width: faviconSize, height: faviconSize))
    symbol.place(in: bounds)
    if let spinner { spinner.frame = centred(spinner.frame.size) }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  private func centred(_ size: NSSize) -> NSRect {
    NSRect(
      x: pixel(bounds.midX - size.width / 2), y: pixel(bounds.midY - size.height / 2), width: size.width,
      height: size.height)
  }

  // MARK: Accessibility

  /// Where the icon is drawn, not the room around it.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let drawn: NSRect
    switch icon {
    case .favicon: drawn = image.frame
    case .globe: drawn = centred(NSSize(width: Self.symbolSize, height: Self.symbolSize))
    case .incognito: drawn = centred(Self.incognitoSize)
    case .spinner: drawn = spinner?.frame ?? bounds
    case nil: drawn = bounds
    }
    return window.convertToScreen(convert(drawn, to: nil))
  }
}

/// A favicon, scaled to the view.
private final class FaviconView: NSView {
  var image: NSImage? {
    didSet { if image !== oldValue { needsDisplay = true } }
  }

  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    NSGraphicsContext.current?.imageInterpolation = .high
    image?.draw(
      in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }
}
