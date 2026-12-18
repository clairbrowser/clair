// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import Testing

@testable import ClairUI

/// The fills' `NSColor`s, each against the same colour built with SwiftUI's
/// `Color` (migrate-sidebar-to-appkit D16).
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

  @Test(arguments: modes) func primaryIsTheLabelColour(_ mode: Mode) throws {
    try expectSame(.primary(opacity: 1), .primary, mode)
    try expectSame(.primary(opacity: 0.4), .primary.opacity(0.4), mode)
  }
}
