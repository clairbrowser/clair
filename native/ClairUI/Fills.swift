// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

// Each fill is an `NSColor`, which resolves for the appearance it's drawn in,
// so a view that keeps one's `cgColor` takes it again in
// `viewDidChangeEffectiveAppearance`.

extension NSColor {
  /// `Color.primary.opacity(_:)`: the label colour with its own alpha scaled.
  static func primary(opacity: CGFloat) -> NSColor {
    NSColor(name: nil) { .labelColor.faded(opacity, in: $0) }
  }

  /// `Color.secondary.opacity(_:)`, the same way.
  static func secondary(opacity: CGFloat) -> NSColor {
    NSColor(name: nil) { .secondaryLabelColor.faded(opacity, in: $0) }
  }

  /// The accent color, the same way.
  static func accent(opacity: CGFloat) -> NSColor {
    NSColor(name: nil) { .controlAccentColor.faded(opacity, in: $0) }
  }

  /// A colour that differs between Light and Dark Mode, each worked out for
  /// the appearance it's drawn in.
  fileprivate convenience init(
    light: @escaping @Sendable (NSAppearance) -> NSColor, dark: @escaping @Sendable (NSAppearance) -> NSColor
  ) {
    self.init(name: nil) { $0.isDark ? dark($0) : light($0) }
  }

  fileprivate convenience init(light: NSColor, dark: NSColor) {
    self.init(light: { _ in light }, dark: { _ in dark })
  }

  /// `Color.opacity(_:)`: the colour as it is in `appearance`, with its alpha
  /// scaled. `withAlphaComponent` alone would keep a system colour as it is
  /// in whichever appearance is current when it's called.
  nonisolated func faded(_ opacity: CGFloat, in appearance: NSAppearance) -> NSColor {
    var resolved = self
    appearance.performAsCurrentDrawingAppearance {
      resolved = usingColorSpace(.sRGB) ?? self
    }
    return resolved.withAlphaComponent(resolved.alphaComponent * opacity)
  }
}

/// The sidebar's fills, in Light and Dark Mode. Dark Mode's fields and rows
/// take macOS's own colours, as the dark sidebar does (`SidebarTint.dark`), but
/// a hovered field: no system fill is a little lighter than `systemFill`.
enum SidebarFill {
  /// The URL field, the favorites, the pinned extensions and the Site Control
  /// Center's tiles: a flat fill, no border.
  static func fieldColor(hovered: Bool) -> NSColor {
    NSColor(
      light: NSColor(white: 0, alpha: hovered ? 0.09 : 0.045), dark: hovered ? NSColor(white: 1, alpha: 0.135) : .systemFill)
  }

  /// A card over the dark sidebar, such as the media player's: what a field
  /// at rest looks like there, but opaque, since a card lies over others.
  static let darkCardColor: NSColor = {
    guard let dark = NSAppearance(named: .darkAqua) else { return SidebarTint.dark }
    let fill = NSColor.systemFill.faded(1, in: dark)
    return SidebarTint.dark.blended(withFraction: fill.alphaComponent, of: fill.withAlphaComponent(1)) ?? SidebarTint.dark
  }()

  /// The active tab's pill and a showing split's, whether or not the window
  /// is key.
  static let activePillColor = NSColor(light: NSColor(white: 1, alpha: 0.74), dark: .unemphasizedSelectedContentBackgroundColor)

  /// That pill's shadow: none in Dark Mode.
  static let activeShadowColor = NSColor(light: NSColor(white: 0, alpha: 0.2), dark: .clear)

  /// The dashed square an icon goes in, under the pointer.
  static let iconSquareHoverColor = NSColor(light: NSColor(white: 0, alpha: 0.18), dark: NSColor(white: 1, alpha: 0.18))

  /// A hovered row or icon button.
  static let hoverColor = NSColor(light: NSColor(white: 0, alpha: 0.045), dark: .secondarySystemFill)

  /// A row selected with Cmd+click or Shift+click: about twice the hover's in
  /// Light Mode, and between the hover's and the active tab's in Dark Mode, so
  /// the three can be told apart.
  static let selectedColor = NSColor(light: .primary(opacity: 0.12), dark: .systemFill)

  /// A chip of the split that shows.
  static let chipColor = NSColor(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.07))

  /// Where a tab dropped on another's row would go in their split: the text's
  /// ink.
  static let splitSlotColor = NSColor(light: NSColor(white: 0, alpha: 0.35), dark: NSColor(white: 1, alpha: 0.35))

  /// The tile behind a Peek's favicon on a row.
  static let badgeColor = NSColor(light: .primary(opacity: 0.07), dark: .primary(opacity: 0.12))

  /// The line at an edge of the tab list that hides rows.
  static let edgeLineColor = NSColor(light: NSColor(white: 0, alpha: 0.05), dark: NSColor(white: 1, alpha: 0.07))
}

/// The downloads list's text and controls, and a running download's badge.
enum DownloadsInk {
  static let nameColor = NSColor(light: NSColor(white: 0, alpha: 0.82), dark: NSColor(white: 1, alpha: 0.82))
  static let statusColor = NSColor(light: NSColor(white: 0, alpha: 0.5), dark: NSColor(white: 1, alpha: 0.5))
  /// The badge's disc: white with a little of the accent colour, in both modes.
  static let badgeColor = NSColor(name: nil) { appearance in
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
      .blended(withFraction: 0.1, of: NSColor.controlAccentColor.faded(1, in: appearance)) ?? .white
  }
  static let badgeTrackColor = NSColor.accent(opacity: 0.3)
}

/// An icon button's glyph.
enum GlyphInk {
  /// At rest.
  static let restingColor = NSColor(light: NSColor(white: 0, alpha: 0.59), dark: .secondaryLabelColor)
  /// How opaque a glyph is while its button is pressed, unless it already is
  /// more so at rest.
  static let pressedOpacity: CGFloat = 0.92

  /// `color` on its way to its pressed opacity: as it is at a `press` of 0,
  /// and all the way at 1.
  static func color(_ color: NSColor, press: CGFloat) -> NSColor {
    guard press > 0 else { return color }
    return NSColor(name: nil) { appearance in
      let resting = color.faded(1, in: appearance)
      let opacity = resting.alphaComponent
      return resting.withAlphaComponent(opacity + max(0, pressedOpacity - opacity) * min(press, 1))
    }
  }
}

/// The round buttons' fill beside a Peek: white, or dark grey in Dark Mode.
enum PeekFill {
  static let buttonColor = NSColor(light: .white, dark: NSColor(srgbRed: 0.22, green: 0.22, blue: 0.22, alpha: 1))
}

/// The pinned section's fills, as contrasts against the sidebar
/// (docs/reference/arc-sidebar-rows.md): black overlays in Light Mode, white
/// in Dark Mode.
enum PinFill {
  /// A favorite's tile: the URL field's fill, hovered or not, as the pinned
  /// extensions' tiles have. Arc's are a little darker in Light Mode.
  static func tileColor(hovered: Bool) -> NSColor { SidebarFill.fieldColor(hovered: hovered) }

  /// The tile a drag over the favorites shows: about a shown tile's colour,
  /// but opaque, since it lies over other tiles and casts a shadow.
  static let liftedTileColor = NSColor(light: .white, dark: NSColor(white: 0.6, alpha: 1))

  /// The tile of the favorite the window shows. In Dark Mode, as Arc's, a
  /// translucent white that leans toward its icon's colour, `tint`, or a
  /// slightly fainter plain one for an icon without a colour.
  static func shownTileColor(tint: NSColor?) -> NSColor {
    let dark = tint.flatMap { NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1).blended(withFraction: 0.18, of: $0) }
    return NSColor(light: .white, dark: dark?.withAlphaComponent(0.56) ?? NSColor(white: 1, alpha: 0.51))
  }

  /// The ring of the favorite the window shows, over its tile: its icon's
  /// colour, `tint`, at half strength, or a neutral one for an icon without a
  /// colour.
  static func shownRingColor(tint: NSColor?) -> NSColor {
    tint?.withAlphaComponent(0.5)
      ?? NSColor(light: NSColor(white: 0, alpha: 0.17), dark: NSColor(white: 1, alpha: 0.14))
  }

  /// That tile's shadow, just below it.
  static let shownTileShadowColor = NSColor.black.withAlphaComponent(0.1)

  /// The shadow of the Peek's badge, as Arc's.
  static let peekBadgeShadowColor = NSColor.black.withAlphaComponent(0.26)

  /// The divider's hairline, a little stronger than Arc's.
  static let dividerColor = NSColor.primary(opacity: 0.22)

  /// The Back to Pinned URL button under the pointer: Arc's hovered × or −
  /// background.
  static let backButtonColor = NSColor(light: NSColor(white: 0, alpha: 0.047), dark: NSColor(white: 1, alpha: 0.1))
  /// Back to Pinned URL while the mouse is down on it: darker than under the
  /// pointer in both modes. Both fills are the same on the selected row's
  /// pill and on a row that isn't selected, as measured.
  static let backButtonPressedColor = NSColor(
    light: NSColor(white: 0, alpha: 0.065), dark: NSColor(white: 1, alpha: 0.065))
}

/// The ink a favicon of one colour is drawn in where its own would be lost
/// (`FaviconDrawing`).
enum FaviconFill {
  static func inkColor(onDark: Bool) -> NSColor {
    onDark ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0, alpha: 0.85)
  }
}

/// The fills of the square that stands for a missing favicon
/// (`BlankPageIcon`), by place.
enum BlankIconFill {
  static let switcherColor = NSColor(light: NSColor(white: 0, alpha: 0.1), dark: NSColor(white: 1, alpha: 0.14))
  /// Shares of the title's colour beside it: the label colour in a row and a
  /// menu, and black or white on a dragged tab's card.
  static let rowColor = NSColor(light: .primary(opacity: 0.18), dark: .primary(opacity: 0.28))
  static let dragCardColor = NSColor(light: NSColor(white: 0, alpha: 0.18), dark: NSColor(white: 1, alpha: 0.28))
  static let menuColor = NSColor.primary(opacity: 0.35)
  static let mediaPlayerColor = NSColor(light: NSColor(white: 0, alpha: 0.15), dark: NSColor(white: 1, alpha: 0.15))
  static let peekBadgeColor = NSColor(light: NSColor(white: 0, alpha: 0.13), dark: NSColor(white: 1, alpha: 0.13))
}
