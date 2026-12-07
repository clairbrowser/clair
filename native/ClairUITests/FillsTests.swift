// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import Testing

@testable import ClairUI

/// The fills' `NSColor`s against the SwiftUI colours the sidebar drew
/// before it was AppKit (migrate-sidebar-to-appkit D16).
@MainActor
struct FillsTests {
  struct Mode: CustomTestStringConvertible {
    let scheme: ColorScheme
    let appearance: NSAppearance.Name
    var testDescription: String { scheme == .dark ? "Dark" : "Light" }
  }

  nonisolated static let modes = [
    Mode(scheme: .light, appearance: .aqua), Mode(scheme: .dark, appearance: .darkAqua),
  ]

  /// Red, green, blue and alpha in sRGB.
  private func components(_ color: Color, _ mode: Mode) -> [Double] {
    var environment = EnvironmentValues()
    environment.colorScheme = mode.scheme
    let resolved = color.resolve(in: environment)
    return [resolved.red, resolved.green, resolved.blue, resolved.opacity].map(Double.init)
  }

  private func components(_ color: NSColor, _ mode: Mode) throws -> [Double] {
    var cgColor: CGColor?
    try #require(NSAppearance(named: mode.appearance)).performAsCurrentDrawingAppearance {
      cgColor = color.usingColorSpace(.sRGB)?.cgColor
    }
    return try #require(cgColor?.components).map(Double.init)
  }

  private func expectSame(
    _ color: NSColor, _ swiftUI: Color, _ mode: Mode, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let got = try components(color, mode), wanted = components(swiftUI, mode)
    let isSame = zip(got, wanted).allSatisfy { abs($0 - $1) < 0.002 }
    #expect(isSame, "\(got) isn't \(wanted)", sourceLocation: sourceLocation)
  }

  @Test(arguments: modes) func sidebarFills(_ mode: Mode) throws {
    for flag in [false, true] {
      // What SwiftUI's form of the field's fill was, before the Site Control
      // Center, its last user, was AppKit.
      try expectSame(
        SidebarFill.fieldColor(hovered: flag),
        mode.scheme == .dark ? Color.white.opacity(flag ? 0.2 : 0.15) : Color.black.opacity(flag ? 0.09 : 0.045), mode)
      try expectSame(
        SidebarFill.activePillColor(isWindowKey: flag),
        mode.scheme == .dark
          ? Color.white.opacity(flag ? 0.24 : 0.16) : Color(nsColor: .controlBackgroundColor).opacity(flag ? 0.9 : 0.7),
        mode)
    }
    try expectSame(SidebarFill.activeShadowColor, Color.black.opacity(0.12), mode)
    try expectSame(
      SidebarFill.hoverColor, mode.scheme == .dark ? Color.white.opacity(0.09) : Color.primary.opacity(0.06), mode)
    try expectSame(
      SidebarFill.chipColor, mode.scheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.06), mode)
    try expectSame(SidebarFill.badgeColor, Color.primary.opacity(mode.scheme == .dark ? 0.12 : 0.07), mode)
    try expectSame(.secondary(opacity: 0.75), Color.secondary.opacity(0.75), mode)
    try expectSame(.accent(opacity: 0.5), Color(nsColor: .controlAccentColor).opacity(0.5), mode)
  }

  @Test(arguments: modes) func pinFills(_ mode: Mode) throws {
    for hovered in [false, true] {
      for selected in [false, true] {
        let tile: Color =
          if selected {
            mode.scheme == .dark ? Color(white: 0.6) : Color.white
          } else {
            mode.scheme == .dark
              ? Color.white.opacity(hovered ? 0.12 : 0.08) : Color.black.opacity(hovered ? 0.10 : 0.07)
          }
        try expectSame(PinFill.tileColor(hovered: hovered, selected: selected), tile, mode)
      }
    }
    try expectSame(PinFill.dividerColor, Color.primary.opacity(0.22), mode)
    try expectSame(PinFill.backButtonColor, mode.scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), mode)
  }

  @Test(arguments: modes) func iconColors(_ mode: Mode) throws {
    let icon = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
      NSColor(srgbRed: 1, green: 0.4, blue: 0, alpha: 1).setFill()
      rect.fill()
      return true
    }
    for image in [icon, nil] {
      let ring = IconColor.ring(of: image)
      try expectSame(ring, Color(nsColor: ring), mode)
    }
  }

  @Test(arguments: modes) func primaryIsTheLabelColour(_ mode: Mode) throws {
    try expectSame(.primary(opacity: 1), .primary, mode)
    try expectSame(.primary(opacity: 0.4), .primary.opacity(0.4), mode)
  }
}
