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
  /// The page's tab as it changes, which a chip reads as it lays out, and
  /// what the chip shows for it.
  var state: TabRowState? = nil
  var describe: (@MainActor (any ClairTab) -> (title: String, icon: NSImage?))? = nil

  /// What the chip shows now: the page's tab as it is, or as the list gave
  /// it.
  @MainActor
  var shown: (title: String, icon: NSImage?, isLoading: Bool) {
    if let state, let describe {
      let tab = state.tab
      let (title, icon) = describe(tab)
      return (title, icon, tab.isLoading)
    }
    return (title, icon, tab?.isLoading == true)
  }

  /// What the page does now, which shows the recording dot and the shared
  /// tab's ring in its chip.
  @MainActor
  var indicators: TabIndicators { (state?.tab ?? tab)?.indicators ?? [] }
}

/// A split as one row in the sidebar, as in Arc: a chip per page with its
/// favicon and title, a thin line between them while not selected, a grey
/// pill each while selected. Hovering a selected Today split shows a × on
/// each chip, which closes that page, and one that isn't selected a × at the
/// row's end, which closes both; in the pinned section, the row shows − or ×.
/// The row's button takes its room from the trailing chip alone. A
/// middle-click anywhere on the row closes the split, and it has one menu,
/// the split's. A split the user named shows as a `NamedSplitCell`.
final class SplitCell: TabListCell {
  struct Content {
    let pages: [SplitChipPage]
    let isActive: Bool
    /// The row's button, or nil for a × on each chip.
    let button: Button?
    /// Shows the split, as a press on the row does; VoiceOver's action.
    let onActivate: () -> Void
    let onButton: () -> Void
    /// Closes a chip's page, by its index: its ×, or nil for none.
    var onChipClose: ((Int) -> Void)?
    /// The chip of the focused pane while the split shows, whose × Cmd+W is.
    var focusedIndex: Int?
    /// A middle-click's action, anywhere on the row.
    var onMiddleClick: (() -> Void)?
    /// The split's context menu, wherever the row is right-clicked.
    let menuItems: () -> [MenuBuilder.Entry]
  }

  /// The button the row shows on hover.
  enum Button: Equatable {
    case closeKeepingPins
    case removePin
    /// A Today split's × while it isn't selected, or a named one's, which
    /// closes both its pages.
    case closeSplit

    var help: String {
      switch self {
      case .closeSplit:
        PinsLogic.closeSplitView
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
    var shortcut: [String] { self == .closeKeepingPins ? ["⌘", "W"] : [] }
    var identifier: String {
      switch self {
      case .closeKeepingPins: "clair.pinClose"
      case .removePin: "clair.pinRemove"
      case .closeSplit: "clair.splitRowClose"
      }
    }
  }

  private var content: Content?
  override var isActiveRow: Bool { content?.isActive ?? false }
  /// The chips, side by side, and the row's button.
  private let row = NSStackView()
  private let chipRow = NSStackView()
  private var chips: [SplitChipView] = []
  private var dividers: [PillView] = []
  private let button = RowButton()

  required init(frame: NSRect) {
    super.init(frame: frame)
    chipRow.orientation = .horizontal
    // Every chip but the last holds its share of the row (`makeChips`), and
    // the last takes the rest: all of its own share, or less by the row's
    // button while that shows.
    chipRow.distribution = .fill
    chipRow.spacing = Metrics.Split.chipGap
    chipRow.setHuggingPriority(.init(1), for: .horizontal)
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = Metrics.Split.chipGap
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.Split.inset, bottom: 0, right: Metrics.Split.inset)
    row.addArrangedSubview(chipRow)
    row.addArrangedSubview(button)
    box.addSubview(constrained: row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: pill.leadingAnchor),
      row.trailingAnchor.constraint(equalTo: pill.trailingAnchor),
      row.topAnchor.constraint(equalTo: pill.topAnchor),
      row.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
    ])
    button.isHidden = true
    box.setAccessibilityIdentifier("clair.splitRow")
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .split(let content) = content else { return }
    let previous = self.content
    self.content = content
    // Another row's, other tabs to read, or, for a page without a tab to
    // read (a closed pin's), another title: the joined label is read again.
    if !isSameRow || previous?.pages.map(\.state).elementsEqual(content.pages.map(\.state), by: ===) != true
      || previous?.pages.map(\.title) != content.pages.map(\.title)
    {
      box.needsLayout = true
    }
    makeChips(content.pages.count)
    for (index, page) in content.pages.enumerated() {
      chips[index].show(page)
      chips[index].close.onClick = { content.onChipClose?(index) }
      chips[index].close.shortcut = content.focusedIndex == index ? ["⌘", "W"] : []
    }
    if let button = content.button {
      self.button.show(
        button.systemImage, help: button.help, shortcut: button.shortcut, identifier: button.identifier,
        animated: isSameRow)
      self.button.onClick = { [weak self] in
        if button == .closeKeepingPins { self?.kick() }
        content.onButton()
      }
    }
    updateAccessibilitySelected()
    box.onAccessibilityPress = content.onActivate
    hoverChanged()
  }

  /// Reads the chips' tabs as they are now.
  override func layoutRow() {
    guard let content else { return }
    let label = content.pages.map(\.shown.title).joined(separator: ", ")
    if box.accessibilityLabel() != label { box.setAccessibilityLabel(label) }
  }

  /// A chip per page, and a line between each two, made again only when
  /// their number changes.
  private func makeChips(_ count: Int) {
    guard chips.count != count else { return }
    for view in chips {
      chipRow.removeArrangedSubview(view)
      view.removeFromSuperview()
      view.close.removeFromSuperview()
      view.recordingDot.removeFromSuperview()
    }
    for view in dividers { view.removeFromSuperview() }
    chips = (0..<count).map { SplitChipView(index: $0) }
    dividers = (0..<max(0, count - 1)).map { _ in
      let divider = PillView()
      divider.fill = PinFill.dividerColor
      return divider
    }
    for chip in chips {
      chipRow.addArrangedSubview(chip)
      // Over the chip's end, in front of it.
      box.addSubview(constrained: chip.close)
      NSLayoutConstraint.activate([
        chip.close.trailingAnchor.constraint(equalTo: chip.trailingAnchor, constant: -SplitChipView.closeTrailing),
        chip.close.centerYAnchor.constraint(equalTo: chip.centerYAnchor),
      ])
      chip.placeRecordingDot(in: box)
    }
    // An equal share of the pill, less the row's insets and the gaps, for
    // every chip but the last, with the row's button or without. It gives way
    // below a control's size and a stack view's insets, so that in a pill too
    // narrow for it the last chip keeps its icon.
    let share = 1 / CGFloat(max(count, 1))
    let taken = (2 * Metrics.Split.inset + CGFloat(max(0, count - 1)) * Metrics.Split.chipGap) * share
    NSLayoutConstraint.activate(
      chips.dropLast().map { chip in
        let width = chip.widthAnchor.constraint(equalTo: pill.widthAnchor, multiplier: share, constant: -taken)
        width.priority = Self.chipSharePriority
        return width
      })
    // In the gap without taking room, behind the chips, so the chips stay
    // as close as Arc's and don't move as it hides while selected.
    for (index, divider) in dividers.enumerated() {
      box.addSubview(constrained: divider, positioned: .below, relativeTo: row)
      NSLayoutConstraint.activate([
        divider.centerXAnchor.constraint(
          equalTo: chips[index + 1].leadingAnchor, constant: -Metrics.Split.chipGap / 2),
        divider.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        divider.widthAnchor.constraint(equalToConstant: 1),
        divider.heightAnchor.constraint(equalToConstant: Self.dividerHeight),
      ])
    }
    // VoiceOver reads each chip, after its ring and its recording dot, then
    // its ×.
    box.elementOrder = { [unowned self] in
      chips.flatMap { [$0.sharedRing, $0.recordingDot, $0, $0.close] } + [button]
    }
  }

  override func hoverChanged() { showHover(box.isHovered) }

  /// Each chip hovers too, for its page's title.
  override func updateHover() {
    super.updateHover()
    for chip in chips { chip.hover.update() }
  }

  /// Shows the row as it is under the pointer, or away from it: its fill,
  /// and its button or its chips' ×s.
  func showHover(_ isHovered: Bool) {
    guard let content else { return }
    pill.showRow(isActive: showsActive, isHovered: isHovered, isSelected: isSelected)
    button.setHidden(!isHovered || content.button == nil)
    for divider in dividers { divider.setHidden(showsActive) }
    for chip in chips {
      chip.showsPill = showsActive
      chip.showsClose = isHovered && content.onChipClose != nil
    }
  }

  private static let dividerHeight: CGFloat = 16
  /// How hard a chip holds its equal share of the row: below `.control` and
  /// the stack views' insets (`defaultHigh`), above a title's wish for room.
  private static let chipSharePriority = NSLayoutConstraint.Priority(rawValue: 740)

  // MARK: Clicks

  /// Whether `point` is on the row's pill, around which the row is the
  /// sidebar's own.
  private func isOnRow(_ point: NSPoint) -> Bool {
    row.convert(row.bounds, to: self).contains(point)
  }

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let content, isOnRow(point) else { return nil }
    return content.onMiddleClick
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, isOnRow(point) else { return nil }
    return content.menuItems()
  }
}

/// A chip of a split's row: a page's favicon and title, on a grey pill while
/// the split shows.
final class SplitChipView: TitledElementView {
  static let height: CGFloat = 28
  static let cornerRadius: CGFloat = 7
  static let inset: CGFloat = 6
  /// From the title to the chip's end without a ×; the text ends 2 points
  /// further in.
  static let titleTrailing: CGFloat = 2
  /// From the × to the chip's end.
  static let closeTrailing: CGFloat = 1

  /// The chip's ×, which the row places over its end.
  let close = RowButton()
  /// The recording dot, which the row places at the chip's start, in front
  /// of it, while the page records; the icon and title then start after it.
  let recordingDot = RecordingDotView()
  /// The ring along the chip's edge while the page is shared.
  let sharedRing = SharedRowRingView(cornerRadius: SplitChipView.cornerRadius)
  var showsClose = false {
    didSet {
      close.setHidden(!showsClose)
      // Room for the chip's ×, which then covers the title's end, and the
      // same gap after the title as before it.
      row.edgeInsets.right = showsClose ? Metrics.Row.closeSize + Self.inset : Self.titleTrailing
    }
  }
  /// Whether it shows as a pill of its own, on the open split's row.
  var showsPill = false {
    didSet { pill.fill = showsPill ? SidebarFill.chipColor : nil }
  }

  private let pill = PillView()
  private let row = NSStackView()
  private let icon = PageIconView()
  private let titleLabel = NSTextField.label(font: Metrics.Row.titleFont, color: .labelColor, takesClicks: false)
  private var page: SplitChipPage?
  /// The least room a title shows in: its ellipsis. In less, as in the
  /// trailing chip of a narrow sidebar's row beside the row's button, the
  /// chip shows its dot and icon alone, not a cut ellipsis.
  static let leastTitleWidth = ceil(("…" as NSString).size(withAttributes: [.font: Metrics.Row.titleFont]).width)
  /// Whether the chip has room for its title, which it reads from its own
  /// bounds as it lays out.
  private(set) var showsTitle = true

  init(index: Int) {
    super.init(identifier: "clair.splitChip.\(index)")
    pill.cornerRadius = Self.cornerRadius
    titleLabel.setContentHuggingPriority(.init(1), for: .horizontal)
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = Self.inset
    row.edgeInsets = NSEdgeInsets(top: 0, left: Self.inset, bottom: 0, right: Self.titleTrailing)
    icon.adaptsFavicon = true
    row.addArrangedSubview(icon)
    row.addArrangedSubview(titleLabel)
    sharedRing.isHidden = true
    for view in [pill, sharedRing, row] {
      addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
    // Deep in folders in a narrow sidebar, the chips shrink to what's left,
    // and their icons with them.
    let iconWidth = icon.widthAnchor.constraint(equalToConstant: Metrics.Row.iconSize)
    iconWidth.priority = .control
    NSLayoutConstraint.activate([
      iconWidth, icon.heightAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
    ])
    setContentHuggingPriority(.defaultHigh, for: .vertical)
    setContentCompressionResistancePriority(.control, for: .vertical)
    close.isHidden = true
    recordingDot.isHidden = true
    close.show(
      "xmark",
      help: String(
        localized: "Close tab", bundle: #bundle,
        comment: "Tooltip of a tab's × button, in the sidebar or a split view. Closes that tab."),
      identifier: "clair.splitClose.\(index)")
  }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  /// Puts the recording dot in `container`, which holds the chip, 5 points
  /// into the chip and in its middle, as in Arc.
  func placeRecordingDot(in container: NSView) {
    container.addSubview(constrained: recordingDot)
    NSLayoutConstraint.activate([
      recordingDot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.Split.recordingDotInset),
      recordingDot.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  func show(_ page: SplitChipPage) {
    let previous = self.page
    self.page = page
    if previous?.state !== page.state
      || page.state == nil
        && (previous?.title != page.title || previous?.icon !== page.icon
          || previous?.tab?.isLoading != page.tab?.isLoading || previous?.tab?.indicators != page.tab?.indicators)
    {
      needsLayout = true
      needsUpdateConstraints = true
    }
  }

  /// Shows the recording dot, and starts the icon after it, while the page
  /// records, and the ring while it's shared, as a tab's row does, reading its
  /// tab as it is now: in the constraints pass, where a stack view's insets
  /// change.
  override func updateConstraints() {
    let indicators = page?.indicators ?? []
    let isRecording = indicators.usesCameraOrMicrophone
    sharedRing.setHidden(!indicators.contains(.shared))
    if recordingDot.isHidden == isRecording { recordingDot.isHidden = !isRecording }
    let leading = isRecording ? Metrics.Split.recordingDotInset + RecordingDotView.size + Self.inset : Self.inset
    if row.edgeInsets.left != leading { row.edgeInsets.left = leading }
    super.updateConstraints()
  }

  /// Reads the page's tab as it is now.
  override func layout() {
    if let page {
      let shown = page.shown
      if titleLabel.stringValue != shown.title { titleLabel.stringValue = shown.title }
      if accessibilityLabel() != shown.title { setAccessibilityLabel(shown.title) }
      titleTooltip = TitleTooltip(title: shown.title)
      icon.icon = .row(shown.icon, isLoading: shown.isLoading)
    }
    // The room left after the icon, in the chip's own bounds: the title
    // stays in the row's layout and only stops drawing.
    let room = bounds.width - row.edgeInsets.left - Metrics.Row.iconSize - row.spacing - row.edgeInsets.right
    showsTitle = room >= Self.leastTitleWidth
    if (titleLabel.alphaValue == 1) != showsTitle { titleLabel.alphaValue = showsTitle ? 1 : 0 }
    super.layout()
  }
}

/// The split a tab dropped on a row would make, in two halves: a slot for the
/// dragged tab on its side, and the row's own page, faint, on the other. The
/// slot fades in as the page makes room for it, and the two change places as
/// the side changes.
final class TabListSplitPreview: ElementView {
  static let pageOpacity: CGFloat = 0.35
  static let duration: TimeInterval = 0.15

  private let slot = PillView()
  private let chip = SplitChipView(index: 0)
  private let halves = NSStackView()
  private var side: SplitSide?

  init() {
    super.init(identifier: "clair.splitPreview")
    slot.cornerRadius = SplitChipView.cornerRadius
    slot.fill = SidebarFill.splitSlotColor
    chip.alphaValue = Self.pageOpacity
    halves.orientation = .horizontal
    halves.distribution = .fillEqually
    halves.spacing = Metrics.Split.chipGap
    halves.setViews([slot, chip], in: .leading)
    addSubview(constrained: halves)
    chip.placeRecordingDot(in: self)
    for view in [slot, chip] { view.wantsLayer = true }
    NSLayoutConstraint.activate([
      halves.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.Split.inset),
      halves.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.Split.inset),
      halves.topAnchor.constraint(
        equalTo: topAnchor, constant: Metrics.Row.pillInset + (Metrics.Row.pillHeight - SplitChipView.height) / 2),
      halves.heightAnchor.constraint(equalToConstant: SplitChipView.height),
      slot.heightAnchor.constraint(equalToConstant: SplitChipView.height),
    ])
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the row's `page` with the slot on `side`. A preview that `isNew`
  /// starts with the page in the leading half, where the row had it.
  func show(_ page: SplitChipPage, side: SplitSide, isNew: Bool, animated: Bool) {
    setAccessibilityLabel(page.title)
    chip.show(page)
    let moves = isNew ? side == .leading : side != self.side
    guard isNew || moves else { return }
    self.side = side
    halves.setViews(side == .leading ? [slot, chip] : [chip, slot], in: .leading)
    for view in [slot, chip, chip.recordingDot] { view.layer?.removeAnimation(forKey: Self.animationKey) }
    guard animated else { return }
    layoutSubtreeIfNeeded()
    if isNew { slot.layer?.add(Self.animation("opacity", from: 0), forKey: Self.animationKey) }
    guard moves else { return }
    // From the other half to this one. The recording dot is beside the chip,
    // not in it.
    let distance = slot.frame.minX - chip.frame.minX
    for view in [chip, chip.recordingDot] {
      view.layer?.add(Self.animation("position.x", from: distance, isAdditive: true), forKey: Self.animationKey)
    }
    if !isNew {
      slot.layer?.add(Self.animation("position.x", from: -distance, isAdditive: true), forKey: Self.animationKey)
    }
  }

  static let animationKey = "clair.splitPreview"

  /// An animation of `keyPath` to where it is: from a distance from there, or
  /// up to a full opacity.
  private static func animation(_ keyPath: String, from: CGFloat, isAdditive: Bool = false) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.fromValue = from
    animation.toValue = isAdditive ? 0 : 1
    animation.isAdditive = isAdditive
    animation.duration = duration
    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
    animation.fillMode = .backwards
    return animation
  }
}
