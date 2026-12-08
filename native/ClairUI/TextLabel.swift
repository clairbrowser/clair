// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One line of text that truncates at its tail, placed by its own box: its
/// frame is the text's, with no margin, so a layout places the text itself
/// (migrate-sidebar-to-appkit D16).
final class TextLabel: NSTextField {
  override class var cellClass: AnyClass? {
    get { TextLabelCell.self }
    set {}
  }

  init(_ text: String = "", font: NSFont, color: NSColor) {
    super.init(frame: .zero)
    isEditable = false
    isSelectable = false
    isBordered = false
    drawsBackground = false
    lineBreakMode = .byTruncatingTail
    maximumNumberOfLines = 1
    cell?.usesSingleLineMode = true
    cell?.truncatesLastVisibleLine = true
    setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    self.font = font
    // At the start of its room whatever its script, where layouts place it.
    alignment = .left
    textColor = color
    stringValue = text
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Clicks and hover are the view's it's in.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Where the text is drawn: a text field's own frame reaches a point beyond
  /// it, and to the end of its room.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    var text = bounds
    text.size.width = min(bounds.width, drawnWidth)
    return window.convertToScreen(convert(text, to: nil))
  }

  /// The width of the text as it's drawn, truncated or not, in whole pixels.
  private var drawnWidth: CGFloat {
    let full = intrinsicContentSize.width
    guard full > bounds.width else { return full }
    let line = CTLineCreateWithAttributedString(attributedStringValue)
    let mark = CTLineCreateWithAttributedString(
      NSAttributedString(string: "…", attributes: attributedStringValue.attributes(at: 0, effectiveRange: nil)))
    guard let truncated = CTLineCreateTruncatedLine(line, bounds.width, .end, mark) else { return bounds.width }
    let scale = window?.backingScaleFactor ?? 2
    return (CTLineGetTypographicBounds(truncated, nil, nil, nil) * scale).rounded(.up) / scale
  }

  /// The text's own size, its width rounded up to a whole pixel, so it isn't
  /// cut and its frame stays on the pixel grid.
  override var intrinsicContentSize: NSSize {
    let size = attributedStringValue.size()
    let scale = window?.backingScaleFactor ?? 2
    return NSSize(width: (size.width * scale).rounded(.up) / scale, height: size.height.rounded(.up))
  }
}

/// Draws the text from its frame's edge, without a text field's 2 pt.
private final class TextLabelCell: NSTextFieldCell {
  override func drawingRect(forBounds rect: NSRect) -> NSRect { rect }
  override func titleRect(forBounds rect: NSRect) -> NSRect { rect }

  override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
    attributedStringValue.draw(
      with: cellFrame, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
  }
}
