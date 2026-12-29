// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The yellow ring along the fill of a tab's row, or of its chip in a split's,
/// while another page or an extension shares the tab, as around the tab's card
/// (`SharedTabBorderView`), but steady. It takes no clicks, so the row under it
/// does. VoiceOver reads it before the title.
final class SharedRowRingView: ElementView {
  static let width: CGFloat = 2

  init(cornerRadius: CGFloat) {
    super.init(identifier: "clair.sharedTabRing")
    setAccessibilityLabel(RecordingDotView.label(isShared: true))
    wantsLayer = true
    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous
    layer?.borderWidth = Self.width
    // The same in Light and Dark Mode.
    layer?.borderColor = SharedTabBorderView.color.cgColor
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
