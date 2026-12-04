// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One page of a split's row.
struct SplitChipPage {
  let title: String
  let icon: NSImage?
  /// The tab, while the page is open.
  let tab: (any ClairTab)?
  /// The pin, for a pinned or favorited split's page.
  let pin: (any ClairPin)?
  /// The row Rename… edits for this chip: its tab's, or its pinned tab's; a
  /// favorite's is a dialog.
  var renameRow: RowRename.Row? = nil
  /// The rename in progress in this chip, or nil.
  var rename: RowRename? = nil

  /// `page`'s chip, with its rename while `renaming` is its row's.
  static func editable(
    title: String, icon: NSImage?, tab: (any ClairTab)?, pin: (any ClairPin)?, renaming: RowRename?
  ) -> SplitChipPage {
    let row: RowRename.Row? =
      if let pin { pin.isFavorite ? nil : .pin(pin.pinID) } else { tab.map { .tab($0.tabID) } }
    return SplitChipPage(
      title: title, icon: icon, tab: tab, pin: pin, renameRow: row,
      rename: row != nil && renaming?.row == row ? renaming : nil)
  }
}

/// A split as one row in the sidebar, as in Arc (add-split-view design D13):
/// a chip per page with its favicon and title, a thin line between them while
/// not selected, a grey pill each while selected. In Today, hovering the row
/// shows a × on each chip, which closes that page; in the pinned section, the
/// row shows − or ×.
final class SplitCell: TabListCell {
  struct Content {
    let pages: [SplitChipPage]
    let isActive: Bool
    let isWindowKey: Bool
    /// The row's button, or nil for a × on each chip.
    let button: Button?
    /// Shows the split, as a press on the row does; VoiceOver's action.
    let onActivate: () -> Void
    let onButton: () -> Void
    /// Closes a chip's page, by its index: its × and a middle-click.
    var onChipClose: ((Int) -> Void)?
    /// The chip of the focused pane while the split shows, whose × Cmd+W is.
    var focusedIndex: Int?
    /// Each chip's context menu, by its index.
    let menuItems: (Int) -> [MenuBuilder.Entry]
    /// Ends a chip's rename in place.
    var onRenameEnd: ((RowRename.Row, PinsLogic.NameChange) -> Void)?
  }

  /// The button the row shows on hover.
  enum Button: Equatable {
    case closeKeepingPins
    case removePin

    var help: String {
      switch self {
      case .closeKeepingPins:
        String(
          localized: "Close and Keep Pinned", bundle: #bundle,
          comment: "Tooltip of the − on a pinned split view's row in the sidebar. Closes its tabs and keeps the pin.")
      case .removePin:
        String(
          localized: "Remove Pin", bundle: #bundle,
          comment: "Tooltip of the × on a pinned split view's row in the sidebar. Removes the pin.")
      }
    }

    var systemImage: String { self == .closeKeepingPins ? "minus" : "xmark" }
    var shortcut: [String] { self == .removePin ? [] : ["⌘", "W"] }
    var identifier: String {
      switch self {
      case .closeKeepingPins: "clair.pinClose"
      case .removePin: "clair.pinRemove"
      }
    }
  }

  private var content: Content?
  private var chips: [SplitChipView] = []
  private var dividers: [PillView] = []
  private let button = RowButton()

  required init(frame: NSRect) {
    super.init(frame: frame)
    button.isHidden = true
    box.addSubview(button)
    box.setAccessibilityIdentifier("clair.splitRow")
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .split(let content) = content else { return }
    self.content = content
    makeChips(content.pages.count)
    for (index, page) in content.pages.enumerated() {
      chips[index].show(page, isActive: content.isActive, onRenameEnd: content.onRenameEnd)
      chips[index].close.onClick = { content.onChipClose?(index) }
      chips[index].close.shortcut = content.focusedIndex == index ? ["⌘", "W"] : []
    }
    for divider in dividers { divider.isHidden = content.isActive }
    if let button = content.button {
      self.button.show(
        button.systemImage, help: button.help, shortcut: button.shortcut, identifier: button.identifier)
      self.button.onClick = content.onButton
    }
    box.setAccessibilityLabel(content.pages.map(\.title).joined(separator: ", "))
    box.setAccessibilitySelected(content.isActive)
    box.setAccessibilityFocused(content.pages.contains { $0.rename != nil })
    box.onAccessibilityPress = content.onActivate
    hoverChanged()
  }

  private func makeChips(_ count: Int) {
    guard chips.count != count else { return }
    for view in chips { view.removeFromSuperview() }
    for view in dividers { view.removeFromSuperview() }
    chips = (0..<count).map { SplitChipView(index: $0) }
    dividers = (0..<max(0, count - 1)).map { _ in
      let divider = PillView()
      divider.fill = PinFill.dividerColor
      return divider
    }
    for divider in dividers { box.addSubview(divider, positioned: .below, relativeTo: button) }
    for chip in chips {
      box.addSubview(chip, positioned: .below, relativeTo: button)
      // Beside the chip for VoiceOver, which reads a chip as one element.
      box.addSubview(chip.close, positioned: .below, relativeTo: button)
    }
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: content.isActive, isHovered: box.isHovered, isWindowKey: content.isWindowKey)
    button.isHidden = !box.isHovered || content.button == nil
    for chip in chips { chip.showsClose = box.isHovered && content.onChipClose != nil }
    box.needsLayout = true
  }

  override func layoutRow() {
    super.layoutRow()
    guard !chips.isEmpty else { return }
    let gap = Metrics.Split.chipGap
    let middle = pill.frame.midY
    var end = box.bounds.width - Metrics.Split.inset
    if !button.isHidden {
      let size = Metrics.Row.closeSize
      button.frame = NSRect(x: end - size, y: middle - size / 2, width: size, height: size)
      end = button.frame.minX - gap
    }
    let count = CGFloat(chips.count)
    let width = (end - Metrics.Split.inset - gap * (count - 1)) / count
    for (index, chip) in chips.enumerated() {
      let x = pixel(Metrics.Split.inset + (width + gap) * CGFloat(index))
      let height = SplitChipView.height
      chip.frame = NSRect(x: x, y: middle - height / 2, width: pixel(x + width) - x, height: height)
      let size = Metrics.Row.closeSize
      chip.close.frame = NSRect(
        x: chip.frame.maxX - SplitChipView.closeTrailing - size, y: middle - size / 2, width: size, height: size)
      if index > 0 {
        // In the gap without taking room, so the chips stay as close as Arc's
        // and don't move as it hides while selected.
        dividers[index - 1].frame = NSRect(
          x: chip.frame.minX - (gap + 1) / 2, y: middle - Self.dividerHeight / 2, width: 1, height: Self.dividerHeight)
      }
    }
  }

  private static let dividerHeight: CGFloat = 16

  // MARK: Clicks

  /// The chip at `point`, between which and above which the row is the
  /// sidebar's own.
  private func chip(at point: NSPoint) -> Int? {
    let point = convert(point, to: box)
    return chips.firstIndex { $0.frame.contains(point) }
  }

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let index = chip(at: point), let close = content?.onChipClose else { return nil }
    return { close(index) }
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    chip(at: point).flatMap { content?.menuItems($0) }
  }
}

/// A chip of a split's row: a page's favicon and title, on a grey pill while
/// the split shows.
final class SplitChipView: ElementView {
  static let height: CGFloat = 28
  static let cornerRadius: CGFloat = 7
  static let inset: CGFloat = 6
  /// From the × to the chip's end.
  static let closeTrailing: CGFloat = 1

  /// The chip's ×, which the row places over its end.
  let close = RowButton()
  var showsClose = false {
    didSet {
      close.isHidden = !showsClose
      if showsClose != oldValue { needsLayout = true }
    }
  }

  private let pill = PillView()
  private let icon = PageIconView()
  private let titleLabel = TextLabel(font: Metrics.Row.titleFont, color: .labelColor)
  private var field: RenameField?

  init(index: Int) {
    super.init(identifier: "clair.splitChip.\(index)")
    pill.cornerRadius = Self.cornerRadius
    for view in [pill, icon, titleLabel] { addSubview(view) }
    close.isHidden = true
    close.show(
      "xmark",
      help: String(
        localized: "Close tab", bundle: #bundle,
        comment: "Tooltip of a tab's × button, in the sidebar or a split view. Closes that tab."),
      identifier: "clair.splitClose.\(index)")
  }

  func show(
    _ page: SplitChipPage, isActive: Bool, onRenameEnd: ((RowRename.Row, PinsLogic.NameChange) -> Void)?
  ) {
    setAccessibilityLabel(page.title)
    setAccessibilityFocused(page.rename != nil)
    pill.fill = isActive ? SidebarFill.chipColor : nil
    icon.icon = .pin(page.icon, isLoading: page.tab?.isLoading == true, size: Metrics.Row.faviconSize)
    titleLabel.stringValue = page.title
    if let rename = page.rename, let row = page.renameRow {
      let content = RenameField.Content(
        rename: rename, text: page.title, placeholder: page.pin?.title ?? page.tab?.title ?? "",
        current: page.pin == nil ? page.tab?.name : nil
      ) { change in onRenameEnd?(row, change) }
      if let field, field.content.rename.id == rename.id {
        field.content = content
      } else {
        field?.removeFromSuperview()
        let field = RenameField(content)
        addSubview(field)
        self.field = field
      }
    } else {
      field?.removeFromSuperview()
      field = nil
    }
    titleLabel.isHidden = field != nil
    needsLayout = true
  }

  override func layout() {
    super.layout()
    pill.frame = bounds
    let size = Metrics.Row.iconSize
    icon.frame = NSRect(x: Self.inset, y: bounds.midY - size / 2, width: size, height: size)
    // Room for the chip's ×, which then covers the title's end, and the same
    // gap after the title as before it.
    let end = bounds.width - (showsClose ? Metrics.Row.closeSize : Self.inset) - Self.inset
    let start = icon.frame.maxX + Self.inset
    let height = titleLabel.intrinsicContentSize.height
    let frame = NSRect(
      x: start, y: pixel(bounds.midY - height / 2), width: max(0, pixel(end - start)), height: height)
    titleLabel.frame = frame
    if let field { field.frame = field.frame(forAlignmentRect: frame) }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}

/// The split a tab dropped on a row would make (migrate-sidebar-to-appkit
/// D9): two chips, the one on the dragged tab's side filled with the accent
/// color, the other the row's own page, faint.
final class TabListSplitPreview: ElementView {
  /// Arc's accent chip, the band's color, and its faint page.
  static let accentOpacity: CGFloat = 0.5
  static let pageOpacity: CGFloat = 0.35

  private let accent = PillView()
  private let chip = SplitChipView(index: 0)
  private var side = SplitSide.leading

  init() {
    super.init(identifier: "clair.splitPreview")
    accent.cornerRadius = SplitChipView.cornerRadius
    accent.fill = .accent(opacity: Self.accentOpacity)
    chip.alphaValue = Self.pageOpacity
    addSubview(accent)
    addSubview(chip)
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ page: SplitChipPage, side: SplitSide) {
    setAccessibilityLabel(page.title)
    chip.show(page, isActive: false, onRenameEnd: nil)
    self.side = side
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let gap = Metrics.Split.chipGap
    let width = (bounds.width - 2 * Metrics.Split.inset - gap) / 2
    let y = Metrics.Row.pillInset + (Metrics.Row.pillHeight - SplitChipView.height) / 2
    let leading = NSRect(x: Metrics.Split.inset, y: y, width: width, height: SplitChipView.height)
    let trailing = leading.offsetBy(dx: width + gap, dy: 0)
    accent.frame = side == .leading ? leading : trailing
    chip.frame = side == .leading ? trailing : leading
  }
}
