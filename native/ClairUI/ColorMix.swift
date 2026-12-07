// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

extension NSColor {
  /// SwiftUI's `Color.mix(with:by:)`: this colour moved `fraction` of the way
  /// to `other`, in Oklab with premultiplied alpha, worked out for the
  /// appearance it's drawn in (migrate-window-to-appkit D9).
  /// `blended(withFraction:of:)` mixes in the colour space's own components,
  /// which comes out visibly different.
  func mix(with other: NSColor, by fraction: CGFloat) -> NSColor {
    NSColor(name: nil) { appearance in
      var mixed = NSColor.clear
      appearance.performAsCurrentDrawingAppearance {
        mixed = OklabMix.mix(self, other, by: fraction)
      }
      return mixed
    }
  }
}

/// The arithmetic of `NSColor.mix(with:by:)`, measured against SwiftUI's:
/// both colours to linear sRGB and then Oklab, each scaled by its alpha,
/// interpolated with the alphas, divided by the mixed alpha and taken back.
/// Nothing is clamped, so a mix can be just outside sRGB, as SwiftUI's is.
enum OklabMix {
  /// `a` mixed with `b` by `fraction`, both as they are in the current
  /// drawing appearance, in extended sRGB.
  static func mix(_ a: NSColor, _ b: NSColor, by fraction: CGFloat) -> NSColor {
    let first = components(a), second = components(b)
    let alpha = first.alpha + (second.alpha - first.alpha) * fraction
    guard alpha > 0 else { return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0) }
    let labA = oklab(first.rgb).map { $0 * first.alpha }
    let labB = oklab(second.rgb).map { $0 * second.alpha }
    let lab = (0..<3).map { (labA[$0] + (labB[$0] - labA[$0]) * fraction) / alpha }
    let rgb = linearRGB(lab).map(encode)
    return NSColor(
      colorSpace: .extendedSRGB, components: [rgb[0], rgb[1], rgb[2], alpha], count: 4)
  }

  /// Red, green and blue in extended sRGB, still encoded, and alpha.
  static func components(_ color: NSColor) -> (rgb: [CGFloat], alpha: CGFloat) {
    guard let srgb = color.usingColorSpace(.extendedSRGB) else { return ([0, 0, 0], 0) }
    return ([srgb.redComponent, srgb.greenComponent, srgb.blueComponent], srgb.alphaComponent)
  }

  /// Oklab's L, a and b of an encoded sRGB colour.
  static func oklab(_ rgb: [CGFloat]) -> [CGFloat] {
    let r = decode(rgb[0]), g = decode(rgb[1]), b = decode(rgb[2])
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return [
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    ]
  }

  /// Linear sRGB of Oklab's L, a and b.
  static func linearRGB(_ lab: [CGFloat]) -> [CGFloat] {
    let l = pow3(lab[0] + 0.3963377774 * lab[1] + 0.2158037573 * lab[2])
    let m = pow3(lab[0] - 0.1055613458 * lab[1] - 0.0638541728 * lab[2])
    let s = pow3(lab[0] - 0.0894841775 * lab[1] - 1.2914855480 * lab[2])
    return [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    ]
  }

  private static func pow3(_ value: CGFloat) -> CGFloat { value * value * value }

  /// sRGB's transfer function and its inverse, extended to values below 0
  /// and above 1 by symmetry.
  static func decode(_ value: CGFloat) -> CGFloat {
    let magnitude = abs(value)
    let linear = magnitude <= 0.04045 ? magnitude / 12.92 : pow((magnitude + 0.055) / 1.055, 2.4)
    return value < 0 ? -linear : linear
  }

  static func encode(_ value: CGFloat) -> CGFloat {
    let magnitude = abs(value)
    let encoded = magnitude <= 0.0031308 ? magnitude * 12.92 : 1.055 * pow(magnitude, 1 / 2.4) - 0.055
    return value < 0 ? -encoded : encoded
  }
}
