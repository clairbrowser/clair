// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A split the user named, as in Arc (split-view spec, "Naming a split"): a
/// badge with the number of its pages where a tab's favicon is, and its name,
/// in place of a chip per page. It shows this way while it's being named too,
/// the field holding its name, or "2 Tabs" while it has none. The button is a
/// pinned split's − or ×, or in Today a × that closes both pages.
final class NamedSplitCell: TabListTitleCell {
  struct Content {
    /// The split's name, or nil while it's being named for the first time.
    let name: String?
    let pageCount: Int
    let isActive: Bool
    let button: SplitCell.Button
    /// Its rename in progress, if any, and what that renames.
    var rename: RowRename?
    let renameRow: RowRename.Row
    /// Shows the split, as a press on the row does; VoiceOver's action.
    let onActivate: () -> Void
    let onButton: () -> Void
    /// A middle-click's action: a Today split's closes both pages.
    var onMiddleClick: (() -> Void)?
    /// The row's context menu.
    let menuItems: () -> [MenuBuilder.Entry]
    let onRenameEnd: (RowRename.Row, PinsLogic.NameChange) -> Void

    /// What the field holds for a split without a name, which keeping it
    /// unchanged leaves without one, as in Arc.
    static func defaultName(pageCount: Int) -> String {
      String(
        localized: "\(pageCount) Tabs", bundle: #bundle,
        comment: """
          What the field that names a split view in the sidebar holds while the split has no name yet. The \
          placeholder is the number of its tabs.
          """)
    }

    /// What keeping `draft` does: the default name kept unchanged names
    /// nothing, and an empty name clears it.
    static func nameChange(draft: String, current: String?, pageCount: Int) -> PinsLogic.NameChange {
      let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
      if current == nil && trimmed == defaultName(pageCount: pageCount) {
        return .unchanged
      }
      return PinsLogic.nameChange(draft: draft, current: current)
    }
  }

  static let placeholder = String(
    localized: "Title", bundle: #bundle,
    comment: "Placeholder of the field that names a split view in the sidebar, while it's empty, as in Arc.")

  private var content: Content?
  override var isActiveRow: Bool { content?.isActive ?? false }
  private let countBadge = SplitCountBadge()
  /// The name the tooltip was last worded from.
  private var tooltipName: String?

  required init(frame: NSRect) {
    super.init(frame: frame)
    placeLeading(countBadge, gap: Metrics.Row.titleGap)
    titleLabel.setAccessibilityIdentifier("clair.splitName")
    box.setAccessibilityIdentifier("clair.namedSplitRow")
    box.elementOrder = { [unowned self] in [field, titleLabel, button] }
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .namedSplit(let content) = content else { return }
    self.content = content
    let row = content.renameRow, onEnd = content.onRenameEnd
    if let rename = content.rename {
      let count = content.pageCount
      showRename(
        RenameField.Content(
          rename: rename, text: content.name ?? Content.defaultName(pageCount: count), placeholder: Self.placeholder,
          current: content.name, change: { Content.nameChange(draft: $0, current: $1, pageCount: count) }
        ) { change in onEnd(row, change) })
    } else {
      showRename(nil)
    }
    countBadge.count = content.pageCount
    let name = content.name ?? ""
    showTitle(name)
    if box.accessibilityLabel() != name { box.setAccessibilityLabel(name) }
    // Its name alone, as a renamed tab's (tab-names spec).
    if tooltipName != name {
      tooltipName = name
      box.setTooltip { name.isEmpty ? nil : name }
    }
    let button = content.button
    self.button.show(
      button.systemImage, help: button.help, shortcut: button.shortcut, identifier: button.identifier,
      animated: isSameRow)
    self.button.onClick = { [weak self] in
      if button == .closeKeepingPins { self?.kick() }
      content.onButton()
    }
    updateAccessibilitySelected()
    box.onAccessibilityPress = content.onActivate
    hoverChanged()
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: showsActive, isHovered: box.isHovered, isSelected: isSelected)
    setButtonHidden(!box.isHovered || content.rename != nil)
  }

  // MARK: Clicks

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let content, box.frame.contains(point) else { return nil }
    return content.onMiddleClick
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return content.menuItems()
  }
}

/// The number of a named split's pages on a small rounded tile, in the accent
/// colour, where a tab's favicon is, as in Arc.
final class SplitCountBadge: ElementView {
  /// Arc's: 16 points, a 4-point corner, a bold digit.
  static let tileSize: CGFloat = 16
  static let cornerRadius: CGFloat = 4
  static let font = NSFont.systemFont(ofSize: 11, weight: .bold)
  /// Arc's tile: white, tinted with the accent colour, over the sidebar.
  static let fill = NSColor(name: nil) { appearance in
    appearance.isDark
      ? NSColor(white: 1, alpha: 0.14)
      : (NSColor.white.blended(withFraction: 0.08, of: .controlAccentColor) ?? .white).withAlphaComponent(0.8)
  }

  private let tile = PillView()
  private let label = NSTextField.label(font: SplitCountBadge.font, color: .controlAccentColor, takesClicks: false)

  var count = 0 {
    didSet {
      guard count != oldValue else { return }
      label.stringValue = count.formatted()
    }
  }

  init() {
    super.init(identifier: "clair.splitCount")
    tile.cornerRadius = Self.cornerRadius
    tile.fill = Self.fill
    addSubview(constrained: tile)
    addSubview(constrained: label)
    NSLayoutConstraint.activate([
      tile.centerXAnchor.constraint(equalTo: centerXAnchor), tile.centerYAnchor.constraint(equalTo: centerYAnchor),
      tile.widthAnchor.constraint(equalToConstant: Self.tileSize),
      tile.heightAnchor.constraint(equalToConstant: Self.tileSize),
      label.centerXAnchor.constraint(equalTo: centerXAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    // VoiceOver reads the row's name; the number says nothing more.
    setAccessibilityElement(false)
  }

  /// As wide as a tab's icon, so the name starts where a tab's title does.
  override var intrinsicContentSize: NSSize { NSSize(width: Metrics.Row.iconSize, height: Metrics.Row.iconSize) }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
