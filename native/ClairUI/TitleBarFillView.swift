// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// An opaque bar behind the window controls in the title bar macOS reveals at
/// the top of a full-screen window, for a page in full screen. Clair's title
/// bars are transparent, and whether AppKit fills one there itself is up to the
/// macOS: it does on 27.3. Where it doesn't, a video would show behind the
/// controls.
///
/// It lies at the back of AppKit's title bar view, which AppKit moves into a
/// window of its own in full screen. It takes no clicks: the controls and the
/// bar keep theirs.
final class TitleBarFillView: NSView {
  init() {
    super.init(frame: .zero)
    wantsLayer = true
    autoresizingMask = [.width, .height]
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Puts the bar in `window`'s title bar, or takes it out.
  func show(_ shows: Bool, in window: NSWindow) {
    guard shows, let titleBar = window.standardWindowButton(.closeButton)?.superview else {
      if superview != nil { removeFromSuperview() }
      return
    }
    guard superview !== titleBar else { return }
    frame = titleBar.bounds
    titleBar.addSubview(self, positioned: .below, relativeTo: nil)
  }

  override var wantsUpdateLayer: Bool { true }

  override func updateLayer() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(1).cgColor
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
