// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

// The small helpers the window's views are laid out with
// (adopt-idiomatic-appkit-window D6, D8): a view added to be placed by
// constraints, a label and a symbol as system controls.

extension NSLayoutConstraint.Priority {
  /// How hard a control resists being made smaller than its intrinsic size:
  /// above a stack view's edge insets, which `NSStackView` holds at
  /// `defaultHigh`, so that a stack too small for its controls gives up its
  /// margins, or leaves controls out by their visibility priority, rather
  /// than squeezing one. At `defaultHigh` itself, the tie between a control
  /// and the stack's edges is an ambiguous layout.
  static let control = NSLayoutConstraint.Priority(rawValue: 760)
  /// The sidebar's chosen width (adopt-idiomatic-appkit-window D3). Below
  /// the window's own size, which AppKit holds at 500, so the window can be
  /// made narrower than the sidebar and the page's minimum want, and the
  /// sidebar gives way; above the split view's holding priorities. What in
  /// the sidebar may give way, such as the end of the footer's row, does so
  /// below it, or it would widen the sidebar instead.
  static let sidebarWidth = NSLayoutConstraint.Priority(rawValue: 400)
  /// What in the page area may give way (adopt-idiomatic-appkit-window
  /// D4): below `.sidebarWidth` and the window's size, or the page area
  /// would rather grow than give way, and push the sidebar or the window;
  /// above the split views' holding priorities.
  static let pageContent = NSLayoutConstraint.Priority(rawValue: 300)
  /// How hard an overlay over the page or the window (the toast, the link
  /// status, find, the command bar) holds to the room it's given there, as
  /// at most the pane's width less its margins (D6, rule 3). Below the
  /// panes' holding priority (250) and everything else the page and the
  /// window hold to, so an overlay never moves a split's divider, the
  /// sidebar or the window's edge: one whose controls can't fit reaches
  /// past its room instead.
  static let overlayFit = NSLayoutConstraint.Priority(rawValue: 200)
  /// How hard what an overlay cuts short to fit its room, such as its text,
  /// resists that: below `.overlayFit`, so it's cut before the overlay
  /// reaches past its room.
  static let overlayText = NSLayoutConstraint.Priority(rawValue: 190)
}

extension NSView {
  /// Adds `view` as a subview placed by constraints, turning off its
  /// autoresizing mask, which would otherwise add constraints of its own
  /// that conflict with the ones the caller adds (D6, rule 8).
  func addSubview(
    constrained view: NSView, positioned place: NSWindow.OrderingMode = .above, relativeTo other: NSView? = nil
  ) {
    view.translatesAutoresizingMaskIntoConstraints = false
    if let other {
      addSubview(view, positioned: place, relativeTo: other)
    } else {
      addSubview(view)
    }
  }

  /// Puts the subviews in `order`, back to front, without taking any out of
  /// the view, which would drop its constraints; one `order` doesn't name
  /// goes in front.
  func orderSubviews(_ order: [NSView]) {
    let ranks = SubviewRanks(order)
    withExtendedLifetime(ranks) {
      sortSubviews(
        { first, second, context in
          let ranks = Unmanaged<SubviewRanks>.fromOpaque(context!).takeUnretainedValue()
          let a = ranks.rank(of: first)
          let b = ranks.rank(of: second)
          return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
        }, context: Unmanaged.passUnretained(ranks).toOpaque())
    }
  }
}

/// Each subview's place in an order, for `sortSubviews`.
private final class SubviewRanks {
  private let ranks: [ObjectIdentifier: Int]

  init(_ order: [NSView]) {
    ranks = Dictionary(uniqueKeysWithValues: order.enumerated().map { (ObjectIdentifier($1), $0) })
  }

  func rank(of view: NSView) -> Int { ranks[ObjectIdentifier(view)] ?? Int.max }
}

extension NSStackView {
  /// Makes the stack as small across its direction as its views allow: a
  /// row as tall as its tallest view, a column as wide as its widest
  /// (adopt-idiomatic-appkit-window D6). `NSStackView` holds its views'
  /// alignment, such as a row's centres, at 260 and sets nothing on its own
  /// size across them, so a stack nothing else sizes that way has an
  /// ambiguous layout. Call `holds(_:)` for each view it arranges.
  func hugsItsViewsAcross() {
    let across: NSLayoutConstraint.Orientation = orientation == .horizontal ? .vertical : .horizontal
    // Its own hugging, at 250 by default, would rather squeeze a view that
    // gives way below it.
    setHuggingPriority(.init(1), for: across)
    let size = (orientation == .horizontal ? heightAnchor : widthAnchor).constraint(equalToConstant: 0)
    size.priority = .fittingSizeCompression
    size.isActive = true
  }

  /// Keeps `view`, one of the stack's, inside it across its direction.
  func holds(_ view: NSView) {
    let within =
      orientation == .horizontal
      ? view.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor)
      : view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
    within.isActive = true
  }
}

extension NSTextField {
  /// A label: one line of text, cut short at its end with an ellipsis when
  /// its row has no room, before the controls beside it give way (D6, rule
  /// 6). Its alignment rectangle and baseline line it up, where `TextLabel`
  /// set a frame on the text's ink (D8).
  ///
  /// - Parameters:
  ///   - text: what it shows; Clair's own wording is a lookup in the
  ///     catalog, and a name or a page's text is shown as it comes.
  ///   - isElement: whether VoiceOver reads it on its own. A label inside a
  ///     composite element, such as a row VoiceOver reads as one, isn't.
  ///   - takesClicks: whether a click on it, and VoiceOver's and XCUITest's
  ///     search for what's under a point, find it. A row's label doesn't:
  ///     the row does, as a press on the row is the row's.
  static func label(
    _ text: String = "", font: NSFont = .systemFont(ofSize: NSFont.systemFontSize),
    color: NSColor = .labelColor, isElement: Bool = true, takesClicks: Bool = true
  ) -> NSTextField {
    let label = takesClicks ? NSTextField(labelWithString: text) : PassiveLabel(labelWithString: text)
    label.font = font
    label.textColor = color
    label.lineBreakMode = .byTruncatingTail
    label.maximumNumberOfLines = 1
    label.cell?.truncatesLastVisibleLine = true
    label.isSelectable = false
    label.translatesAutoresizingMaskIntoConstraints = false
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    label.setContentHuggingPriority(.defaultHigh, for: .vertical)
    label.setContentCompressionResistancePriority(.defaultHigh, for: .vertical)
    if !isElement { label.setAccessibilityElement(false) }
    return label
  }
}

/// A label that takes no clicks: what's under it is the view it's in's.
final class PassiveLabel: NSTextField {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension NSImageView {
  /// An SF Symbol at a point size and weight, in `color`, at its own size
  /// (D8). It doesn't shrink, as a control doesn't, and VoiceOver
  /// doesn't read it unless `isElement`: the control it's part of says what
  /// it is.
  static func symbol(
    _ name: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .secondaryLabelColor,
    isElement: Bool = false
  ) -> NSImageView {
    let view = NSImageView()
    view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    view.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
    view.contentTintColor = color
    view.imageScaling = .scaleNone
    view.translatesAutoresizingMaskIntoConstraints = false
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      view.setContentHuggingPriority(.defaultHigh, for: orientation)
      view.setContentCompressionResistancePriority(.control, for: orientation)
    }
    view.setAccessibilityElement(isElement)
    return view
  }
}
