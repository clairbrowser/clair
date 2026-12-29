// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The colour of a site search in the command bar: of its name's pill, and of
/// the glow as it's entered.
enum SiteSearchColor {
  /// A known site's own colour; else the main colour of `icon`, the engine's;
  /// else, for an engine with no icon or a black, white or grey one, the
  /// accent.
  static func color(searchURL: URL?, icon: NSImage?) -> NSColor {
    searchURL.flatMap(known) ?? IconColor.tint(of: icon) ?? .controlAccentColor
  }

  /// The colour of the site `url` searches, whatever the engine is called and
  /// whichever keyword it has.
  static func known(_ url: URL) -> NSColor? {
    guard let host = url.host()?.lowercased() else { return nil }
    // Google Maps has no host of its own.
    if host == "www.google.com" || host == "google.com" {
      return url.path().hasPrefix("/maps") ? color(0xFBBC05) : nil
    }
    return sites.first { host == $0.host || host.hasSuffix(".\($0.host)") }.map { $0.rgb == 0 ? black : color($0.rgb) }
  }

  /// A black site's colour: a light grey in Dark Mode, where the command bar
  /// is nearly black itself.
  private static let black = NSColor(name: nil) { .sRGBGrey($0.isDark ? 0.82 : 0) }

  /// The name's, on a pill of `color`: white, and dark on that light grey.
  static func inkColor(on color: NSColor?) -> NSColor {
    guard color === black else { return .white }
    return NSColor(name: nil) { .sRGBGrey($0.isDark ? 0.1 : 1) }
  }

  /// The domains of Amazon's stores, each a country's, after "amazon.".
  private static let amazonStores = [
    "ae", "ca", "co.jp", "co.uk", "co.za", "com", "com.au", "com.be", "com.br", "com.mx", "com.tr", "de", "eg", "es",
    "fr", "ie", "in", "it", "nl", "pl", "sa", "se", "sg",
  ]

  private static let sites: [(host: String, rgb: Int)] = amazonStores.map { ("amazon.\($0)", 0xFF9900) } + [
    ("drive.google.com", 0x0F9D58),
    ("mail.google.com", 0xD44638),
    ("calendar.google.com", 0x9C27B0),
    ("docs.google.com", 0x4285F4),
    ("dropbox.com", 0x007EE5),
    ("github.com", 0x743FC7),
    ("figma.com", 0xF24E1E),
    ("x.com", 0x000000),
    ("twitter.com", 0x000000),
    ("youtube.com", 0xFF0000),
    ("wikipedia.org", 0xFFA500),
    ("reddit.com", 0xFF4500),
    ("soundcloud.com", 0xF85216),
    ("asana.com", 0xF06A6A),
    ("linkedin.com", 0x0B66C2),
    ("music.apple.com", 0xFA2A44),
    ("spotify.com", 0x1DB954),
  ]

  private static func color(_ rgb: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255,
      alpha: 1)
  }
}
