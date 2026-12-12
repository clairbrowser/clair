// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The size of one line of text: its width rounded up to a whole pixel and
/// its height to a whole point, for tests to compare a view's size with its
/// text's. The views themselves take their text's size from their labels
/// (adopt-idiomatic-appkit-window D6).
enum TextSize {
  static func of(_ text: String, font: NSFont, scale: CGFloat = 2) -> CGSize {
    let size = NSAttributedString(string: text, attributes: [.font: font]).size()
    return CGSize(width: (size.width * scale).rounded(.up) / scale, height: size.height.rounded(.up))
  }
}
