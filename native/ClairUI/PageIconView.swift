// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A page's icon, centred in its frame: its favicon, a spinner while it loads
/// without one, or a symbol or blank square that stands for it. It draws all
/// but the spinner in its own bounds and centres the spinner by constraints;
/// its intrinsic size is what it shows, and its container gives it the room
/// it's centred in.
final class PageIconView: ElementView {
  enum Icon: Equatable {
    case favicon(NSImage)
    case spinner
    /// The page has none.
    case globe(size: CGFloat)
    /// The page has none, in a place where a faint square stands for one. It
    /// takes the favicon's room.
    case blank(BlankPageIcon)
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
    didSet { if icon != oldValue { show() } }
  }
  var faviconSize = Metrics.Row.faviconSize {
    didSet {
      guard faviconSize != oldValue else { return }
      invalidateIntrinsicContentSize()
      needsDisplay = true
    }
  }

  /// Whether a favicon's corners are clipped, and one of a single colour that
  /// would be lost on what's behind it, dark in Dark Mode or light in Light
  /// Mode, is drawn in an ink that shows.
  var adaptsFavicon = false {
    didSet { if adaptsFavicon != oldValue { needsDisplay = true } }
  }
  /// A clipped favicon's corner radius, as a share of its side.
  private static let faviconCornerShare: CGFloat = 0.22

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
      draw(favicon, in: centred(NSSize(width: faviconSize, height: faviconSize)))
    case .blank(let blank):
      blank.draw(in: centred(NSSize(width: faviconSize, height: faviconSize)))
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

  private func draw(_ favicon: NSImage, in place: NSRect) {
    guard let current = NSGraphicsContext.current else { return }
    let context = current.cgContext
    context.saveGState()
    defer { context.restoreGState() }
    current.imageInterpolation = .high
    if adaptsFavicon {
      context.addPath(
        CGPath.continuousRoundedRect(place, cornerRadius: place.width * Self.faviconCornerShare))
      context.clip()
    }
    let isLost = adaptsFavicon && FaviconTone.of(favicon) == (effectiveAppearance.isDark ? .dark : .light)
    if isLost { context.beginTransparencyLayer(in: place, auxiliaryInfo: nil) }
    favicon.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    if isLost {
      context.setBlendMode(.sourceIn)
      context.setFillColor(FaviconFill.inkColor.cgColor)
      context.fill(place)
      context.endTransparencyLayer()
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
    case .favicon: drawn = centred(NSSize(width: faviconSize, height: faviconSize))
    case .blank(let blank): drawn = blank.square(in: centred(NSSize(width: faviconSize, height: faviconSize)))
    case .globe: drawn = centred(NSSize(width: Self.symbolSize, height: Self.symbolSize))
    case .incognito: drawn = centred(Self.incognitoSize)
    case .spinner: drawn = spinner?.frame ?? bounds
    case nil: drawn = bounds
    }
    return window.convertToScreen(convert(drawn, to: nil))
  }
}

/// Whether a favicon is a glyph of one colour, near black or near white, on
/// nothing: one that can't be seen on a background of its own tone. Worked out
/// once per image.
enum FaviconTone: Int {
  case dark, light

  private static let cache = NSCache<NSImage, NSNumber>()
  /// In the cache, for an image that has no such tone.
  private static let none = -1

  static func of(_ image: NSImage) -> FaviconTone? {
    if let cached = cache.object(forKey: image) { return FaviconTone(rawValue: cached.intValue) }
    let tone = compute(image)
    cache.setObject(NSNumber(value: tone?.rawValue ?? none), forKey: image)
    return tone
  }

  /// Counts the image's visible pixels at 32 by 32. A glyph leaves at least
  /// 15 % of the square clear, and nearly all of it is a dark grey or a light
  /// one: a few edge pixels may be anything.
  private static func compute(_ image: NSImage) -> FaviconTone? {
    let side = 32
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.bitmapData else { return nil }
    var visible = 0, dark = 0, light = 0
    for y in 0..<side {
      for x in 0..<side {
        let pixel = data + y * bitmap.bytesPerRow + x * 4
        let alpha = Double(pixel[3])
        guard alpha > 128 else { continue }
        visible += 1
        // The bitmap's colours are premultiplied.
        let rgb = (0..<3).map { Double(pixel[$0]) / alpha }
        guard let low = rgb.min(), let high = rgb.max(), high - low < 0.15 else { continue }
        let luminance = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
        if luminance < 0.3 { dark += 1 } else if luminance > 0.75 { light += 1 }
      }
    }
    guard visible > 20, Double(visible) < 0.85 * Double(side * side) else { return nil }
    let most = 0.92 * Double(visible)
    return Double(dark) > most ? .dark : Double(light) > most ? .light : nil
  }
}

/// The faint rounded square that stands for a page without a favicon, as in
/// Arc, in the middle of the favicon's place. Each place has its own look.
struct BlankPageIcon: Equatable {
  /// The square's side and its corners' radius, as shares of the favicon's
  /// side.
  let sizeShare: CGFloat
  let cornerShare: CGFloat
  let color: NSColor

  /// A card of the tab switcher, below its preview.
  static let switcher = BlankPageIcon(sizeShare: 1, cornerShare: 4.5 / 16, color: BlankIconFill.switcherColor)
  /// A tab's row, a pinned tab's, and a split's chips.
  static let row = BlankPageIcon(sizeShare: 14 / 16, cornerShare: 3 / 16, color: BlankIconFill.rowColor)
  /// The card a tab dragged over the page turns into.
  static let dragCard = BlankPageIcon(sizeShare: 14 / 16, cornerShare: 3 / 16, color: BlankIconFill.dragCardColor)
  /// A page's item in a menu.
  static let menu = BlankPageIcon(sizeShare: 14 / 16, cornerShare: 3 / 16, color: BlankIconFill.menuColor)
  /// The media player's card.
  static let mediaPlayer = BlankPageIcon(sizeShare: 1, cornerShare: 4 / 16, color: BlankIconFill.mediaPlayerColor)
  /// A Peek's badge, on a row and on a favorite.
  static let peekBadge = BlankPageIcon(sizeShare: 1, cornerShare: 4 / 16, color: BlankIconFill.peekBadgeColor)

  /// The square where a favicon would fill `place`.
  func square(in place: CGRect) -> CGRect {
    let inset = place.width * (1 - sizeShare) / 2
    return place.insetBy(dx: inset, dy: inset)
  }

  /// Draws it where a favicon would fill `place`, in the current context, for
  /// the appearance it's drawn in.
  func draw(in place: CGRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.addPath(CGPath.continuousRoundedRect(square(in: place), cornerRadius: place.width * cornerShare))
    context.setFillColor(color.cgColor)
    context.fillPath()
  }

  /// An image with a favicon's `size`, for a menu's item. It keeps no drawing
  /// of the square, so that the square follows the menu's appearance.
  func image(size: NSSize) -> NSImage {
    let image = NSImage(size: size, flipped: false) { place in
      draw(in: place)
      return true
    }
    image.cacheMode = .never
    return image
  }
}
