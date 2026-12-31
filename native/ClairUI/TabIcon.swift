// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The icon a tab, pinned tab or favorite shows: its page's favicon, or the
/// emoji the user chose in its place (tab-icons spec).
enum TabIcon: Equatable {
  case favicon(NSImage)
  case emoji(String)

  /// `emoji`, or else `favicon`; nil with neither.
  init?(emoji: String?, favicon: NSImage?) {
    if let emoji, !emoji.isEmpty {
      self = .emoji(emoji)
    } else if let favicon {
      self = .favicon(favicon)
    } else {
      return nil
    }
  }

  /// An image of it, whose main colour the shown favorite's ring takes.
  @MainActor
  var image: NSImage {
    switch self {
    case .favicon(let favicon): favicon
    case .emoji(let emoji): EmojiDrawing.image(of: emoji)
    }
  }

  /// Draws it in the current context, on something dark or light.
  @MainActor
  func draw(in place: NSRect, onDark: Bool) {
    switch self {
    case .favicon(let favicon): FaviconDrawing.draw(favicon, in: place, onDark: onDark)
    case .emoji(let emoji): EmojiDrawing.draw(emoji, in: place)
    }
  }

  /// It, for a menu's item. An emoji is never a template, so a black or white
  /// one keeps its colour.
  @MainActor
  func menuImage(size: NSSize) -> NSImage {
    switch self {
    case .favicon(let favicon):
      FaviconDrawing.menuImage(favicon, size: size)
    case .emoji(let emoji):
      NSImage(size: size, flipped: false) { place in
        EmojiDrawing.draw(emoji, in: place)
        return true
      }
    }
  }
}

/// Draws an emoji to fill a square as a favicon does, whole and in its own
/// colours: text would leave it off the square's middle, by its line's
/// ascent.
@MainActor
enum EmojiDrawing {
  /// The size it's set at before it's scaled to its square.
  private static let font = NSFont(name: "AppleColorEmoji", size: 16) ?? .systemFont(ofSize: 16)
  private static let images = NSCache<NSString, NSImage>()

  static func draw(_ emoji: String, in place: NSRect) {
    guard let graphics = NSGraphicsContext.current else { return }
    let context = graphics.cgContext
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
    // The square the emoji's picture fills, from the line's origin.
    let drawn = CTLineGetImageBounds(line, nil)
    guard drawn.width > 0, drawn.height > 0 else { return }
    let scale = min(place.width / drawn.width, place.height / drawn.height)
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x: place.midX, y: place.midY)
    context.scaleBy(x: scale, y: graphics.isFlipped ? -scale : scale)
    context.textMatrix = .identity
    context.textPosition = CGPoint(x: -drawn.midX, y: -drawn.midY)
    CTLineDraw(line, context)
  }

  /// The same image each time: `IconColor` keeps an image's colour by the
  /// image itself.
  static func image(of emoji: String) -> NSImage {
    if let image = images.object(forKey: emoji as NSString) { return image }
    let image = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { place in
      draw(emoji, in: place)
      return true
    }
    images.setObject(image, forKey: emoji as NSString)
    return image
  }
}
