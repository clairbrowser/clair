// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Draws an SF Symbol in one colour, for what Clair draws itself rather than
/// shows in an `NSImageView`: a view's own drawing, a layer's contents and a
/// drag's image (adopt-idiomatic-appkit-window D6, rule 7: a drawing in a
/// view's own bounds).
@MainActor
enum SymbolDrawing {
  /// Where `image` goes to be in the middle of `rect`, on whole pixels: across
  /// by its alignment rectangle's width, since a symbol's size is rounded up
  /// to whole points, and half a pixel going up, also for a symbol wider than
  /// `rect`.
  static func rect(of image: NSImage, centredIn rect: CGRect, scale: CGFloat) -> CGRect {
    let size = image.size
    return CGRect(
      x: ((rect.minX + (rect.width - image.alignmentRect.width) / 2) * scale + 0.5).rounded(.down) / scale,
      y: ((rect.minY + (rect.height - size.height) / 2) * scale + 0.5).rounded(.down) / scale,
      width: size.width, height: size.height)
  }

  /// Draws `image` in `rect` in one colour, upright in a flipped context
  /// too, as a flipped view's or a flipped image's. It's drawn for the
  /// screen's pixels: left to itself, a symbol that's drawn again can come
  /// out fitted to other pixels, and narrower.
  static func draw(_ image: NSImage, color: NSColor, in rect: CGRect, scale: CGFloat, context: CGContext) {
    var proposed = rect
    let symbol = image.cgImage(forProposedRect: &proposed, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
    guard let symbol else { return }
    // On its own, so that the colour fills the symbol and not what's behind
    // it, as when a drag's image is made of the row.
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    if NSGraphicsContext.current?.isFlipped == true {
      // A bitmap is drawn from its bottom row up, so in coordinates that run
      // down it would come out reflected: reflect it back about its middle.
      context.saveGState()
      context.translateBy(x: 0, y: proposed.minY + proposed.maxY)
      context.scaleBy(x: 1, y: -1)
      context.draw(symbol, in: proposed)
      context.restoreGState()
    } else {
      context.draw(symbol, in: proposed)
    }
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
}
