// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The red crossed-out lock of a page without HTTPS, with its tooltip: at
/// the start of the sidebar's URL field, and before the toolbar's host.
/// Its size is the symbol's box, its alignment rectangle's width by the
/// image's height, and the symbol is an image view placed by constraints.
final class NotSecureMark: ElementView {
  /// Where the symbol goes in the mark.
  enum Placement {
    /// At the mark's leading edge: the URL field's, which makes the mark
    /// the symbol's box.
    case leading
    /// In the middle of the mark: the toolbar's.
    case centred
  }

  /// Its symbol and colour, which the Site Control Center's pill shows too.
  static let symbolName = "lock.slash.fill"
  static let color = NSColor.systemRed

  private let text: String
  private let symbol = NSImageView.symbol(NotSecureMark.symbolName, size: 11, color: NotSecureMark.color)
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] isOver in
    guard let self else { return }
    TooltipCenter.shared.pointer(isOver: isOver, self, tooltip: Tooltip(text: self.text))
  }

  /// `text` is its tooltip and what VoiceOver reads: each place looks it up
  /// with its own comment for translators.
  init(text: String, placement: Placement = .leading) {
    self.text = text
    super.init(.image, identifier: "clair.notSecure")
    setAccessibilityLabel(text)
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
      placement == .leading
        ? symbol.leadingAnchor.constraint(equalTo: leadingAnchor)
        : symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  /// A press on it is its container's: the toolbar's moves the window.
  override var mouseDownCanMoveWindow: Bool { false }

  /// The symbol's box: its alignment rectangle's width, by which a symbol is
  /// centred, and the image's height.
  var size: CGSize {
    guard let image = symbol.image else { return .zero }
    return CGSize(width: image.alignmentRect.width, height: image.size.height)
  }

  override var intrinsicContentSize: NSSize { size }

  /// The image's box, 1 pt in at its top and bottom and half a point in at
  /// its trailing side, around the lock's ink. VoiceOver outlines it, and the
  /// probe hovers its middle.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let drawn = symbol.frame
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
