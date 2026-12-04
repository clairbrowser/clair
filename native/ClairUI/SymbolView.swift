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

  /// Centres the symbol on whole pixels, as SwiftUI does: by its alignment
  /// rectangle's width, since a symbol's size is rounded up to whole points,
  /// and half a pixel goes up, also for a symbol wider than `bounds`.
  func place(in bounds: CGRect) {
    guard let image else { return }
    let scale = window?.backingScaleFactor ?? 2
    let size = image.size
    frame = CGRect(
      x: ((bounds.minX + (bounds.width - image.alignmentRect.width) / 2) * scale + 0.5).rounded(.down) / scale,
      y: ((bounds.minY + (bounds.height - size.height) / 2) * scale + 0.5).rounded(.down) / scale,
      width: size.width, height: size.height)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
    // Drawn for the screen's pixels: left to itself, a symbol that's drawn
    // again can come out fitted to other pixels, and narrower.
    let scale = window?.backingScaleFactor ?? 2
    var rect = bounds
    let symbol = image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
    guard let symbol else { return }
    // On its own, so that the colour fills the symbol and not what's behind
    // it, as when a drag's image is made of the row.
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.draw(symbol, in: rect)
    color.setFill()
    bounds.fill(using: .sourceIn)
    context.endTransparencyLayer()
  }
}
