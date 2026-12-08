// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// An SF Symbol in one colour, at its own size, which takes no clicks
/// (migrate-sidebar-to-appkit D16).
final class SymbolView: NSView {
  var image: NSImage? {
    didSet { needsDisplay = true }
  }
  var color = NSColor.secondaryLabelColor {
    didSet { needsDisplay = true }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the symbol `name` at a font's size and weight.
  func show(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) {
    image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
  }

  /// Centres the symbol on whole pixels, so it stays sharp: by its alignment
  /// rectangle's width, since a symbol's size is rounded up to whole points,
  /// and half a pixel goes up, also for a symbol wider than `bounds`.
  func place(in bounds: CGRect) {
    guard let image else { return }
    frame = Self.frame(of: image, in: bounds, scale: window?.backingScaleFactor ?? 2)
  }

  /// Where `place(in:)` puts `image`.
  static func frame(of image: NSImage, in bounds: CGRect, scale: CGFloat) -> CGRect {
    let size = image.size
    return CGRect(
      x: ((bounds.minX + (bounds.width - image.alignmentRect.width) / 2) * scale + 0.5).rounded(.down) / scale,
      y: ((bounds.minY + (bounds.height - size.height) / 2) * scale + 0.5).rounded(.down) / scale,
      width: size.width, height: size.height)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
    Self.draw(image, color: color, in: bounds, scale: window?.backingScaleFactor ?? 2, context: context)
  }

  /// Draws `image` in `rect` in one colour. It's drawn for the screen's
  /// pixels: left to itself, a symbol that's drawn again can come out fitted
  /// to other pixels, and narrower.
  static func draw(_ image: NSImage, color: NSColor, in rect: CGRect, scale: CGFloat, context: CGContext) {
    var proposed = rect
    let symbol = image.cgImage(forProposedRect: &proposed, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
    guard let symbol else { return }
    // On its own, so that the colour fills the symbol and not what's behind
    // it, as when a drag's image is made of the row.
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.draw(symbol, in: proposed)
    color.setFill()
    rect.fill(using: .sourceIn)
    context.endTransparencyLayer()
  }

  /// `image` in one colour, as `draw` draws it, for a layer's contents.
  static func image(of image: NSImage, color: NSColor, scale: CGFloat, appearance: NSAppearance) -> CGImage? {
    let size = image.size
    let width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    let previous = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    appearance.performAsCurrentDrawingAppearance {
      draw(image, color: color, in: CGRect(origin: .zero, size: size), scale: scale, context: context)
    }
    NSGraphicsContext.current = previous
    return context.makeImage()
  }

  /// The part of `image` that has ink, from its top-leading corner, in whole
  /// pixels.
  static func inkBox(of image: NSImage, scale: CGFloat) -> CGRect {
    let width = Int((image.size.width * scale).rounded(.up)), height = Int((image.size.height * scale).rounded(.up))
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return CGRect(origin: .zero, size: image.size) }
    // In points before the context is made, so that it draws at `scale`.
    bitmap.size = image.size
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return CGRect(origin: .zero, size: image.size) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    var minX = width, maxX = -1, minY = height, maxY = -1
    for y in 0..<height {
      for x in 0..<width where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.02 {
        minX = min(minX, x)
        maxX = max(maxX, x)
        minY = min(minY, y)
        maxY = max(maxY, y)
      }
    }
    guard maxX >= minX, maxY >= minY else { return CGRect(origin: .zero, size: image.size) }
    return CGRect(
      x: CGFloat(minX) / scale, y: CGFloat(minY) / scale, width: CGFloat(maxX + 1 - minX) / scale,
      height: CGFloat(maxY + 1 - minY) / scale)
  }
}
