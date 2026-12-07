// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The red crossed-out lock of a page without HTTPS, with its tooltip: at
/// the start of the sidebar's URL field, and before the toolbar's host
/// (migrate-window-to-appkit D11).
final class NotSecureMark: ElementView {
  /// Where the symbol goes in the mark.
  enum Placement {
    /// At the mark's leading edge, the mark being the symbol's box: the URL
    /// field's.
    case leading
    /// In the middle of the mark, as SwiftUI centred an image in a larger
    /// frame: the toolbar's 16 × 24.
    case centred
  }

  private let text: String
  private let placement: Placement
  private let symbol = SymbolView()
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] isOver in
    guard let self else { return }
    TooltipCenter.shared.pointer(isOver: isOver, self, tooltip: Tooltip(text: self.text))
  }

  /// `text` is its tooltip and what VoiceOver reads: each place looks it up
  /// with its own comment for translators.
  init(text: String, placement: Placement = .leading) {
    self.text = text
    self.placement = placement
    super.init(.image, identifier: "clair.notSecure")
    setAccessibilityLabel(text)
    symbol.show("lock.slash.fill", size: 11)
    symbol.color = .systemRed
    addSubview(symbol)
  }

  /// A press on it is its container's: the toolbar's moves the window.
  override var mouseDownCanMoveWindow: Bool { false }

  /// The symbol's box, as SwiftUI lays it out: its alignment rectangle's
  /// width.
  var size: CGSize {
    guard let image = symbol.image else { return .zero }
    return CGSize(width: image.alignmentRect.width, height: image.size.height)
  }

  /// Where the symbol is drawn: its alignment rectangle at the box's leading
  /// edge or in its middle, as SwiftUI draws an image, which for this symbol
  /// is half a point in from the image's own edge.
  private var drawnFrame: CGRect {
    guard let image = symbol.image else { return .zero }
    let alignment = image.alignmentRect
    let x =
      switch placement {
      case .leading: bounds.minX - alignment.minX
      case .centred: bounds.midX - alignment.width / 2 - alignment.minX
      }
    return CGRect(
      x: pixel(x), y: pixel((bounds.height - image.size.height) / 2), width: image.size.width,
      height: image.size.height)
  }

  override func layout() {
    super.layout()
    symbol.frame = drawnFrame
    hover.update()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// The frame SwiftUI reported for this symbol, as measured: the image's
  /// box, 1 pt in at its top and bottom and half a point in at its trailing
  /// side. VoiceOver outlines it, and the probe hovers its middle.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let drawn = drawnFrame
    let reported = CGRect(x: drawn.minX, y: drawn.minY + 1, width: drawn.width - 0.5, height: drawn.height - 2)
    return window.convertToScreen(convert(reported, to: nil))
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  /// It's hidden until a page isn't secure, and then needs its tracking
  /// area, which it had none of while hidden.
  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }
}
