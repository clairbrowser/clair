// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A page's icon, centred in its frame: its favicon or custom icon, a spinner while it loads
/// without one, or a symbol or blank square that stands for it. It draws all
/// but the spinner in its own bounds and centres the spinner by constraints;
/// its intrinsic size is what it shows, and its container gives it the room
/// it's centred in.
final class PageIconView: ElementView {
  enum Icon: Equatable {
    case favicon(NSImage)
    /// The emoji the user gave the tab in its place.
    case emoji(String)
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

  /// Whether what's behind it is light in Dark Mode too, which a favicon is
  /// drawn for (`FaviconDrawing`).
  var isOnLightFill = false {
    didSet { if isOnLightFill != oldValue { needsDisplay = true } }
  }

  /// The symbol it draws, in its colour, for `.globe` and `.incognito`.
  private var symbol: (image: NSImage, color: NSColor)?
  private var spinner: NSProgressIndicator?

  override init(_ role: NSAccessibility.Role = .unknown, identifier: String = "clair.tabFavicon") {
    super.init(role, identifier: identifier)
    wantsLayer = true
    // What it draws is in its middle, so it's drawn again as it resizes.
    layerContentsRedrawPolicy = .duringViewResize
  }

  /// Clicks and hover are the view's it's in.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private func show() {
    symbol = nil
    // What VoiceOver reads for it: only a custom icon says something that the
    // title beside it doesn't.
    if case .emoji(let emoji) = icon { setAccessibilityValue(emoji) } else { setAccessibilityValue(nil) }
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
    case .favicon, .emoji, .blank, .spinner, nil:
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
    case .favicon, .emoji, .blank: NSSize(width: faviconSize, height: faviconSize)
    case .globe, .incognito: symbol?.image.size ?? .zero
    case .spinner: spinner?.intrinsicContentSize ?? .zero
    case nil: NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    switch icon {
    case .favicon(let favicon):
      FaviconDrawing.draw(
        favicon, in: centred(NSSize(width: faviconSize, height: faviconSize)),
        onDark: effectiveAppearance.isDark && !isOnLightFill)
    case .emoji(let emoji):
      EmojiDrawing.draw(emoji, in: centred(NSSize(width: faviconSize, height: faviconSize)))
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
    case .favicon, .emoji: drawn = centred(NSSize(width: faviconSize, height: faviconSize))
    case .blank(let blank): drawn = blank.square(in: centred(NSSize(width: faviconSize, height: faviconSize)))
    case .globe: drawn = centred(NSSize(width: Self.symbolSize, height: Self.symbolSize))
    case .incognito: drawn = centred(Self.incognitoSize)
    case .spinner: drawn = spinner?.frame ?? bounds
    case nil: drawn = bounds
    }
    return window.convertToScreen(convert(drawn, to: nil))
  }
}

/// How a favicon is drawn wherever Clair shows one: with its corners clipped,
/// and, where it's only a black or a white shape that would be lost on what's
/// behind it, in an ink that shows.
enum FaviconDrawing {
  /// The corners' radius, as a share of the favicon's side.
  private static let cornerShare: CGFloat = 0.22

  /// Draws `favicon` in the current context, on something dark or light. One
  /// that would be lost there takes `ink`, or `FaviconFill`'s without one.
  static func draw(_ favicon: NSImage, in place: NSRect, onDark: Bool, ink: NSColor? = nil) {
    guard let graphics = NSGraphicsContext.current else { return }
    let context = graphics.cgContext
    context.saveGState()
    defer { context.restoreGState() }
    context.addPath(CGPath.continuousRoundedRect(place, cornerRadius: place.width * cornerShare))
    context.clip()
    let isLost = IconColor.glyphTone(of: favicon) == (onDark ? .black : .white)
    if isLost { context.beginTransparencyLayer(in: place, auxiliaryInfo: nil) }
    graphics.imageInterpolation = .high
    favicon.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    if isLost {
      context.setBlendMode(.sourceIn)
      context.setFillColor((ink ?? FaviconFill.inkColor(onDark: onDark)).cgColor)
      context.fill(place)
      context.endTransparencyLayer()
    }
  }

  /// `favicon` for a menu's item. A black or white shape is a template, which
  /// the menu draws in its text's colour, a highlighted item's included.
  static func menuImage(_ favicon: NSImage, size: NSSize) -> NSImage {
    let image = NSImage(size: size, flipped: false) { place in
      // A template is opaque where it shows.
      draw(favicon, in: place, onDark: false, ink: .black)
      return true
    }
    image.isTemplate = IconColor.glyphTone(of: favicon) != nil
    return image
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
