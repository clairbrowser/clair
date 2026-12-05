// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

// Each fill has an `NSColor` form, and while SwiftUI views use it, a SwiftUI
// form with the same value (migrate-sidebar-to-appkit D16). The `NSColor` forms resolve for the
// appearance they're drawn in, so a view that keeps one's `cgColor` takes it
// again in `viewDidChangeEffectiveAppearance`.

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
  nonisolated fileprivate func faded(_ opacity: CGFloat, in appearance: NSAppearance) -> NSColor {
    var resolved = self
    appearance.performAsCurrentDrawingAppearance {
      resolved = usingColorSpace(.sRGB) ?? self
    }
    return resolved.withAlphaComponent(resolved.alphaComponent * opacity)
  }
}

/// The sidebar's fills, from Arc in Light and Dark Mode (design D18).
enum SidebarFill {
  /// The URL field: a flat fill, no border.
  static func field(_ scheme: ColorScheme, hovered: Bool) -> Color {
    scheme == .dark ? Color.white.opacity(hovered ? 0.2 : 0.15) : Color.black.opacity(hovered ? 0.09 : 0.045)
  }

  static func fieldColor(hovered: Bool) -> NSColor {
    NSColor(
      light: NSColor(white: 0, alpha: hovered ? 0.09 : 0.045), dark: NSColor(white: 1, alpha: hovered ? 0.2 : 0.15))
  }

  /// The active tab's pill, lighter while the window isn't key.
  static func activePillColor(isWindowKey: Bool) -> NSColor {
    NSColor(
      light: { .controlBackgroundColor.faded(isWindowKey ? 0.9 : 0.7, in: $0) },
      dark: { _ in NSColor(white: 1, alpha: isWindowKey ? 0.24 : 0.16) })
  }

  /// The active tab's shadow, the same whether the window is key or not.
  static let activeShadowColor = NSColor(white: 0, alpha: 0.12)

  /// A hovered row or button.
  static func hover(_ scheme: ColorScheme) -> Color {
    scheme == .dark ? Color.white.opacity(0.09) : Color.primary.opacity(0.06)
  }

  static let hoverColor = NSColor(light: .primary(opacity: 0.06), dark: NSColor(white: 1, alpha: 0.09))

  /// A chip of the split that shows.
  static let chipColor = NSColor(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.1))

  /// The tile behind a Peek's favicon.
  static let badgeColor = NSColor(light: .primary(opacity: 0.07), dark: .primary(opacity: 0.12))

  /// Arc's line between a list that scrolls and what's below it: about 4%
  /// black in Light Mode and 8% white in Dark Mode, as measured.
  static let overflowLineColor = NSColor(light: .primary(opacity: 0.04), dark: .primary(opacity: 0.08))
}

/// The pinned section's fills, as contrasts against the sidebar (design
/// D11, "Arc reference"): black overlays in Light Mode, white in Dark Mode.
enum PinFill {
  static func tile(_ scheme: ColorScheme, hovered: Bool, selected: Bool) -> Color {
    if selected {
      return scheme == .dark ? Color(white: 0.6) : Color.white
    }
    // Arc's tiles sit 16 below the sidebar in Light Mode and 19 above it in
    // Dark Mode, 22 and 29 under the pointer, out of 255.
    return scheme == .dark
      ? Color.white.opacity(hovered ? 0.12 : 0.08) : Color.black.opacity(hovered ? 0.10 : 0.07)
  }

  static func tileColor(hovered: Bool, selected: Bool) -> NSColor {
    if selected {
      return NSColor(light: .white, dark: NSColor(white: 0.6, alpha: 1))
    }
    return NSColor(
      light: NSColor(white: 0, alpha: hovered ? 0.10 : 0.07), dark: NSColor(white: 1, alpha: hovered ? 0.12 : 0.08))
  }

  /// The divider's hairline, a little stronger than Arc's.
  static let divider = Color.primary.opacity(0.22)
  static let dividerColor = NSColor.primary(opacity: 0.22)

  /// The Back to Pinned URL button under the pointer: Arc's hovered × or −
  /// background.
  static let backButtonColor = NSColor(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 1, alpha: 0.14))
}
