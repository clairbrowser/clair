// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

// The rows of the tab list (migrate-sidebar-to-appkit D17): a Today tab, a
// pinned tab, and the divider with "New Tab". A folder's is in
// `FolderCell.swift`, a split's in `SplitCell.swift`.

/// A row with a title, which a rename turns into a field, and what stands at
/// its trailing end: a button while the pointer is over it, and for a tab, its
/// Peek's badge.
class TabListTitleCell: TabListCell {
  let titleLabel: TextLabel
  let button = RowButton()
  private(set) var field: RenameField?

  required init(frame: NSRect) {
    titleLabel = TextLabel(font: Metrics.Row.titleFont, color: .labelColor)
    super.init(frame: frame)
    button.isHidden = true
  }

  /// Shows the title, or the field that edits it.
  final func showTitle(_ title: String, rename: RenameField.Content?) {
    titleLabel.stringValue = title
    if let rename, let field, field.content.rename.id == rename.rename.id {
      field.content = rename
    } else {
      field?.removeFromSuperview()
      field = nil
      if let rename {
        let field = RenameField(rename)
        box.addSubview(field, positioned: .below, relativeTo: titleLabel)
        self.field = field
      }
    }
    titleLabel.isHidden = field != nil
    box.setAccessibilityFocused(field != nil)
  }

  /// Places the button and the badge at the trailing end, and returns where
  /// the title's room ends.
  final func layoutTrailing(badge: NSView? = nil) -> CGFloat {
    let gap = Metrics.Row.titleGap
    var x = box.bounds.width - Metrics.Row.horizontalPadding
    if !button.isHidden {
      let size = Metrics.Row.closeSize
      button.frame = NSRect(
        x: box.bounds.width - Metrics.Row.closeTrailing - size, y: rowMiddle - size / 2, width: size, height: size)
      x = button.frame.minX - gap
    }
    if let badge {
      let size = Metrics.PeekBadge.size
      // Closer to the pill's end than the row's other content, without the
      // button.
      if !box.isHovered { x = box.bounds.width - Metrics.PeekBadge.trailing }
      badge.frame = NSRect(x: x - size, y: rowMiddle - size / 2, width: size, height: size)
      x = badge.frame.minX - gap
    }
    return x - gap
  }

  /// Places the title, or its field, from `x` to `end`, in the row's middle
  /// or with its top at `top`. Each frame is set once per layout: with Auto
  /// Layout on in the window, a frame moved twice asks for another pass, which
  /// moves it twice again, until AppKit gives up.
  final func layoutTitle(from x: CGFloat, to end: CGFloat, top: CGFloat? = nil) {
    let height = titleLabel.intrinsicContentSize.height
    let frame = NSRect(
      x: pixel(x), y: top ?? pixel(rowMiddle - height / 2), width: max(0, pixel(end - x)), height: height)
    titleLabel.frame = frame
    if let field { field.frame = field.frame(forAlignmentRect: frame) }
  }

  /// How far a point of the cell is from the title's start.
  final func titleOffset(of point: NSPoint) -> CGFloat { convert(point, to: titleLabel).x }

  /// The pill's middle.
  final var rowMiddle: CGFloat { Metrics.Row.pillInset + Metrics.Row.pillHeight / 2 }
}

/// The × or − at a row's trailing end: 26 pt with a small bold glyph, as in
/// Arc.
final class RowButton: IconButtonView {
  static let glyphSize: CGFloat = 12

  init() {
    super.init(glyph: RowButton.glyph("xmark"), size: NSSize(width: Metrics.Row.closeSize, height: Metrics.Row.closeSize))
    // The row has its own look in a window that isn't key.
    dimsWhenInactive = false
  }

  func show(_ systemImage: String, help: String, shortcut: [String] = [], identifier: String) {
    glyph = Self.glyph(systemImage)
    self.help = help
    self.shortcut = shortcut
    setAccessibilityIdentifier(identifier)
  }

  private static func glyph(_ systemImage: String) -> Glyph {
    .symbol(systemImage, size: glyphSize, weight: .bold)
  }
}

// MARK: A Today tab

/// A Today tab: favicon, title, the speaker while it plays or is muted, and
/// the close button on hover.
final class TabCell: TabListTitleCell {
  struct Content {
    let tab: any ClairTab
    let isActive: Bool
    let isWindowKey: Bool
    var isIncognito = false
    /// Whether it can be renamed and its menu offers the pin items: not in
    /// incognito and guest windows (add-pinned-tabs-and-favorites).
    var canPin = false
    /// The tab's Peek, whose favicon the row shows as a badge (add-peek D4).
    var peek: (any ClairTab)?
    /// The Spaces "Move to Space" lists: every other one, or none with one
    /// Space (add-spaces D7).
    var moveTargets: [any ClairSpace] = []
    /// The rename in progress on this row, if any (tab-names spec).
    var rename: RowRename?
    weak var actions: (any WindowActions)?

    /// What the row reads: the tab's custom name, or its title.
    var shownTitle: String { tab.name.flatMap { $0.isEmpty ? nil : $0 } ?? tab.title }
  }

  private var content: Content?
  private let icon = PageIconView()
  private let speaker = SpeakerButtonView()
  private let badge = PeekBadgeView()
  private lazy var speakerProgress = SpringProgress(self) { [weak self] in self?.box.needsLayout = true }

  required init(frame: NSRect) {
    super.init(frame: frame)
    for view in [icon, speaker, titleLabel, badge, button] { box.addSubview(view) }
    titleLabel.setAccessibilityIdentifier("clair.tabTitle")
    box.setAccessibilityIdentifier("clair.tabRow")
    speaker.isShown = false
    badge.isHidden = true
    button.show(
      "xmark",
      help: String(localized: "Close tab", bundle: #bundle, comment: "Tooltip of the × on a tab's row in the sidebar."),
      shortcut: ["⌘", "W"], identifier: "clair.tabClose")
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .tab(let content) = content else { return }
    self.content = content
    let tab = content.tab, tabID = tab.tabID
    let actions = content.actions
    icon.icon =
      if tab.isLoading && tab.favicon == nil {
        .spinner
      } else if content.isIncognito && tab.isNewTabPage {
        // Chromium gives the incognito new tab its goggles as a favicon.
        .incognito
      } else if let favicon = tab.favicon {
        .favicon(favicon)
      } else {
        .globe(size: PageIconView.symbolSize)
      }
    showTitle(
      content.shownTitle,
      rename: content.rename.map { rename in
        RenameField.Content(
          rename: rename, text: content.shownTitle, placeholder: tab.title, current: tab.name
        ) { [weak actions] change in actions?.endRenaming(.tab(tabID), change: change) }
      })
    // The speaker comes and goes with the sound, the title making room.
    let showsSpeaker = tab.isAudible || tab.isMuted
    speaker.isShown = showsSpeaker
    speaker.setMuted(tab.isMuted, animated: isSameRow && window != nil)
    speaker.onClick = { [weak actions] in actions?.setMuted(!tab.isMuted, tab: tabID) }
    speakerProgress.go(to: showsSpeaker ? 1 : 0, animated: isSameRow && window != nil)
    badge.isHidden = content.peek == nil
    if let peek = content.peek { badge.show(peek) }
    button.onClick = { [weak actions] in actions?.close(tab: tabID) }
    // The name, or the full title and the hint (design D18, tab-names spec).
    box.tooltip =
      content.canPin
      ? PinsLogic.tooltip(title: tab.title, name: tab.name) : (tab.title.isEmpty ? nil : tab.title)
    box.setAccessibilityLabel(content.shownTitle)
    box.setAccessibilitySelected(content.isActive)
    box.onAccessibilityPress = { [weak actions] in actions?.activate(tab: tabID) }
    hoverChanged()
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: content.isActive, isHovered: box.isHovered, isWindowKey: content.isWindowKey)
    // A double-click's field leaves the button, as Arc's; Rename…'s takes its
    // room.
    button.isHidden = !box.isHovered || content.rename?.selectsAll == true
    box.needsLayout = true
  }

  override func layoutRow() {
    super.layoutRow()
    let size = Metrics.Row.iconSize
    icon.frame = NSRect(x: Metrics.Row.horizontalPadding, y: rowMiddle - size / 2, width: size, height: size)
    // The speaker keeps the same visible gap from the favicon and from the
    // title as the title has from the favicon without it (10 pt drawn to
    // drawn): its button pads the glyph by about 4 pt, and the drawn favicon
    // sits 1 pt inside its frame. It grows from nothing, fading in.
    let shown = speakerProgress.value
    let leading = Metrics.Row.speakerLeading * shown
    let room = Metrics.Row.closeSize * shown
    let trailing = Metrics.Row.titleGap + (Metrics.Row.speakerTrailing - Metrics.Row.titleGap) * shown
    let speakerSize = Metrics.Row.closeSize
    let middle = icon.frame.maxX + leading + room / 2
    speaker.frame = NSRect(
      x: pixel(middle - speakerSize / 2), y: rowMiddle - speakerSize / 2, width: speakerSize, height: speakerSize)
    speaker.alphaValue = min(max(shown, 0), 1)
    speaker.isHidden = shown == 0 && !speaker.isShown
    speaker.drawnScale = 0.5 + 0.5 * shown
    layoutTitle(
      from: icon.frame.maxX + leading + room + trailing,
      to: layoutTrailing(badge: badge.isHidden ? nil : badge))
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { speakerProgress.finish() }
  }

  // MARK: Clicks

  /// tab-names: a double-click renames, with the caret where it clicked.
  override func doubleClick(at point: NSPoint) {
    guard let content, content.canPin, box.frame.contains(point) else { return }
    content.actions?.beginRenaming(
      RowRename(
        row: .tab(content.tab.tabID), selectsAll: false,
        caret: RenameField.caret(in: content.shownTitle, at: titleOffset(of: point))))
  }

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let content, box.frame.contains(point) else { return nil }
    let tabID = content.tab.tabID
    return { [weak actions = content.actions] in actions?.close(tab: tabID) }
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return TabMenus.items(
      tab: content.tab, canPin: content.canPin, moveTargets: content.moveTargets, actions: content.actions)
  }
}

/// The tab's speaker, as in Arc: the outline speaker with three waves, or
/// crossed out while muted, 17.5 pt wide in mid-grey on a 26 pt button with a
/// hover background. SF Symbols animates the change.
final class SpeakerButtonView: IconButtonView {
  private let image = NSImageView()
  private var isMuted: Bool?
  /// Whether it shows; while it doesn't, it fades out and takes no clicks.
  var isShown = true
  /// How large the button is drawn, about its middle.
  var drawnScale: CGFloat = 1 {
    didSet {
      guard let layer else { return }
      layer.sublayerTransform = layer.scaling(drawnScale, about: NSPoint(x: bounds.midX, y: bounds.midY))
    }
  }

  init() {
    super.init(glyph: .view(image), size: NSSize(width: Metrics.Row.closeSize, height: Metrics.Row.closeSize))
    image.imageScaling = .scaleNone
    image.imageAlignment = .alignCenter
    // Arc's grey, which measures about 125 on the light pill.
    image.contentTintColor = .primary(opacity: 0.68)
    dimsWhenInactive = false
    setAccessibilityIdentifier("clair.tabSpeaker")
  }

  override func layout() {
    super.layout()
    // The crossed-out speaker is half a point shorter than its size, which is
    // in whole points, so it's moved half a point to sit as the plain
    // speaker does.
    image.frame = bounds.offsetBy(dx: 0, dy: isMuted == true ? 0.5 : 0)
  }

  func setMuted(_ muted: Bool, animated: Bool) {
    guard muted != isMuted else { return }
    let isFirst = isMuted == nil
    isMuted = muted
    needsLayout = true
    help =
      muted
      ? String(
        localized: "Unmute this tab", bundle: #bundle,
        comment: "Tooltip of the crossed-out speaker on a muted tab's row in the sidebar.")
      : String(
        localized: "Mute this tab", bundle: #bundle,
        comment: "Tooltip of the speaker on the row of a tab playing sound, in the sidebar.")
    let symbol = NSImage(systemSymbolName: muted ? "speaker.slash" : "speaker.wave.3", accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium))
    guard let symbol else { return }
    if animated && !isFirst {
      image.setSymbolImage(symbol, contentTransition: .replace.magic(fallback: .replace), options: .speed(1.5))
    } else {
      image.image = symbol
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { isShown ? super.hitTest(point) : nil }
  override func isAccessibilityElement() -> Bool { isShown }
}

/// The favicon of a tab's Peek, at the trailing end of the tab's row
/// (add-peek design D4): the page's favicon on a small rounded tile.
final class PeekBadgeView: ElementView {
  private let tile = PillView()
  private let icon = PageIconView()

  init() {
    super.init(identifier: "clair.peekBadge")
    tile.cornerRadius = 7
    tile.fill = SidebarFill.badgeColor
    icon.faviconSize = Metrics.PeekBadge.faviconSize
    addSubview(tile)
    addSubview(icon)
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ peek: any ClairTab) {
    icon.icon = peek.favicon.map { .favicon($0) } ?? .globe(size: Metrics.PeekBadge.faviconSize)
    setAccessibilityLabel(
      peek.title.isEmpty
      ? String(
        localized: "Peek", bundle: #bundle,
        comment: "What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview.")
      : String(
        localized: "Peek: \(peek.title)", bundle: #bundle,
        comment: """
          What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview. The \
          placeholder is the previewed page's title.
          """))
  }

  override func layout() {
    super.layout()
    tile.frame = bounds
    icon.frame = bounds
  }
}

// MARK: A pinned tab

/// A pinned tab's row: its icon and title, "/" and the current title while
/// navigated away, with its icon turning into Back to Pinned URL under the
/// pointer, and − or × by selection.
final class PinCell: TabListTitleCell {
  struct Content {
    let pin: any ClairPin
    let tab: (any ClairTab)?
    let peek: (any ClairTab)?
    let isActive: Bool
    let isWindowKey: Bool
    var moveTargets: [any ClairSpace] = []
    /// The rename in progress on this row, if any.
    var rename: RowRename?
    weak var actions: (any WindowActions)?
  }

  private var content: Content?
  private let icon = PageIconView()
  private let slash = TextLabel("/", font: Metrics.Row.titleFont, color: .tertiaryLabelColor)
  private let backLabel = TextLabel(
    String(
      localized: "Back to Pinned URL", bundle: #bundle,
      comment: "A pinned tab's icon while the tab is away from its pinned page. Returns to that page."),
    font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
  private let backFill = PillView()
  private let backButton = BackToPinnedURLButton()
  private let badge = PeekBadgeView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    for view in [backFill, icon, slash, titleLabel, backLabel, backButton, badge, button] { box.addSubview(view) }
    titleLabel.setAccessibilityIdentifier("clair.tabTitle")
    box.setAccessibilityIdentifier("clair.pinRow")
    backFill.cornerRadius = 8
    badge.isHidden = true
    backButton.onHover = { [weak self] in self?.hoverChanged() }
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .pin(let content) = content else { return }
    self.content = content
    let pin = content.pin, pinID = pin.pinID, tab = content.tab
    let actions = content.actions
    let title = PinsLogic.title(of: pin, tab: tab)
    let favicon = PinsLogic.icon(of: pin, tab: tab)
    icon.icon = .pin(favicon, isLoading: tab?.isLoading == true, size: Metrics.Row.faviconSize)
    showTitle(
      title,
      rename: content.rename.map { rename in
        RenameField.Content(rename: rename, text: pin.name ?? title, placeholder: pin.title) { [weak actions] change in
          actions?.endRenaming(.pin(pinID), change: change)
        }
      })
    let navigated = PinsLogic.isNavigatedAway(pin)
    backButton.isHidden = !navigated
    backButton.onClick = { [weak actions] in actions?.returnToPinnedURL(pinID) }
    // A renamed pin's says where the icon goes; any other's is the row's own
    // (tab-names spec).
    backButton.tooltip =
      pin.name.flatMap { name in
        name.isEmpty
          ? nil
          : String(
            localized: "\(name)\nBack to Pinned URL", bundle: #bundle,
            comment: """
              Tooltip of a renamed pinned tab's icon while the tab is away from its pinned page, on two \
              lines. The placeholder is the name the user gave the pinned tab; keep the line break.
              """)
      } ?? PinsLogic.tooltip(title: title, name: nil)
    badge.isHidden = content.peek == nil
    if let peek = content.peek { badge.show(peek) }
    let button = PinsLogic.rowButton(isSelected: content.isActive)
    self.button.show(
      button.systemImage, help: button.help, shortcut: button.shortcut,
      identifier: button == .closeKeepingPin ? "clair.pinClose" : "clair.pinRemove")
    self.button.onClick = { [weak actions] in
      if button == .closeKeepingPin {
        actions?.closeKeepingPin(pinID)
      } else {
        actions?.removePin(pinID)
      }
    }
    box.tooltip = PinsLogic.tooltip(title: title, name: pin.name)
    box.setAccessibilityLabel(title)
    box.setAccessibilitySelected(content.isActive)
    box.onAccessibilityPress = { [weak actions] in actions?.openPin(pinID) }
    hoverChanged()
  }

  private var isBackHovered: Bool { !backButton.isHidden && backButton.isHovered }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: content.isActive, isHovered: box.isHovered, isWindowKey: content.isWindowKey)
    // A double-click's field leaves the button, as Arc's; Rename…'s takes its
    // room.
    button.isHidden = !box.isHovered || content.rename?.selectsAll == true
    // D6: the icon turns into Back to Pinned URL under the pointer, covering
    // the "/".
    backFill.fill = isBackHovered ? PinFill.backButtonColor : nil
    slash.isHidden = backButton.isHidden || isBackHovered
    backLabel.isHidden = !isBackHovered
    box.needsLayout = true
  }

  override func layoutRow() {
    super.layoutRow()
    let size = Metrics.Row.iconSize
    icon.frame = NSRect(x: Metrics.Row.horizontalPadding, y: rowMiddle - size / 2, width: size, height: size)
    let end = layoutTrailing(badge: badge.isHidden ? nil : badge)
    guard !backButton.isHidden else {
      layoutTitle(from: icon.frame.maxX + Metrics.Row.titleGap, to: end)
      return
    }
    // Arc's 38 pt button, from 10 pt before the icon to the title.
    let backSize = Metrics.PinnedRow.backButtonSize
    backButton.frame = NSRect(
      x: icon.frame.minX - Metrics.PinnedRow.backButtonLeading, y: rowMiddle - backSize / 2, width: backSize,
      height: backSize)
    backFill.frame = backButton.frame
    let slashSize = slash.intrinsicContentSize
    let start = icon.frame.maxX + Metrics.PinnedRow.slashWidth
    slash.frame = NSRect(
      x: icon.frame.maxX + (Metrics.PinnedRow.slashWidth - slashSize.width) / 2,
      y: pixel(rowMiddle - slashSize.height / 2), width: slashSize.width, height: slashSize.height)
    guard isBackHovered else {
      layoutTitle(from: start, to: end)
      return
    }
    // The title moves up for a line under it.
    let height = backLabel.intrinsicContentSize.height
    let titleHeight = titleLabel.intrinsicContentSize.height
    layoutTitle(from: start, to: end, top: pixel(rowMiddle - (titleHeight + Self.lineGap + height) / 2))
    backLabel.frame = NSRect(
      x: titleLabel.frame.minX, y: titleLabel.frame.maxY + Self.lineGap, width: titleLabel.frame.width,
      height: height)
  }

  /// Between the title and the line under it.
  private static let lineGap: CGFloat = 1

  // MARK: Clicks

  override func doubleClick(at point: NSPoint) {
    guard let content, box.frame.contains(point) else { return }
    let title = PinsLogic.title(of: content.pin, tab: content.tab)
    content.actions?.beginRenaming(
      RowRename(
        row: .pin(content.pin.pinID), selectsAll: false,
        caret: RenameField.caret(in: title, at: titleOffset(of: point))))
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return PinMenus.pinnedItems(
      pin: content.pin, tab: content.tab, moveTargets: content.moveTargets, actions: content.actions)
  }
}

extension PageIconView.Icon {
  /// A pin's icon: its favicon, a spinner while it loads without one, or a
  /// globe, where a favicon would be `size` points.
  static func pin(_ favicon: NSImage?, isLoading: Bool = false, size: CGFloat) -> Self {
    if let favicon { return .favicon(favicon) }
    return isLoading ? .spinner : .globe(size: size * PageIconView.pinGlobeShare)
  }
}

/// Over a navigated-away pinned tab's icon: Back to Pinned URL, with its own
/// hover and tooltip.
final class BackToPinnedURLButton: ElementView {
  var onHover: (() -> Void)?
  var onClick: () -> Void = {}
  var tooltip: String? {
    didSet { if tooltip != oldValue { updateTooltip() } }
  }
  private var isTracking = false
  private lazy var hover = HoverTracker(self) { [weak self] _ in
    self?.onHover?()
    self?.updateTooltip()
  }
  var isHovered: Bool { hover.isHovered }

  init() {
    super.init(.button, identifier: "clair.backToPinnedURL")
    setAccessibilityLabel(
      String(
        localized: "Back to Pinned URL", bundle: #bundle,
        comment: "A pinned tab's icon while the tab is away from its pinned page. Returns to that page."))
    onAccessibilityPress = { [weak self] in self?.onClick() }
  }

  override var mouseDownCanMoveWindow: Bool { false }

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

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self, tooltip: tooltip.map { Tooltip(text: $0) }, delay: Metrics.Row.titleTooltipDelay)
  }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
  }

  override func mouseDragged(with event: NSEvent) {}

  override func mouseUp(with event: NSEvent) {
    guard isTracking else { return }
    isTracking = false
    if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
  }
}

// MARK: The divider and "New Tab"

/// The line between the pinned section and "New Tab", with "↓ Clear" at its
/// trailing end while the pointer is over the sidebar, and "New Tab".
final class BoundaryCell: TabListCell {
  struct Content {
    let showsDivider: Bool
    let showsClear: Bool
    /// Whether the command bar is open for a new tab.
    let isHighlighted: Bool
    /// The Space header's menu, as in Arc (add-tab-folders D10), or nil.
    let menuItems: [MenuBuilder.Entry]?
    weak var actions: (any WindowActions)?
  }

  private var content: Content?
  private let divider = TodayDividerView()
  private let newTab = NewTabRowView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    box.setAccessibilityElement(false)
    pill.isHidden = true
    box.addSubview(divider)
    box.addSubview(newTab)
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .boundary(let content) = content else { return }
    self.content = content
    let actions = content.actions
    divider.isHidden = !content.showsDivider
    divider.onClear = { [weak actions] in actions?.clearToday() }
    divider.setShowsClear(content.showsClear, animated: isSameRow && window != nil)
    newTab.isHighlighted = content.isHighlighted
    newTab.onClick = { [weak actions] in actions?.newTab() }
  }

  override func layoutRow() {
    let width = box.bounds.width
    let height = divider.isHidden ? 0 : Metrics.Divider.height
    divider.frame = NSRect(x: 0, y: 0, width: width, height: Metrics.Divider.height)
    newTab.frame = NSRect(x: 0, y: height, width: width, height: Metrics.Row.pitch)
  }

  /// The table presses "New Tab"; Clear is a button.
  var isNewTabPressed: Bool {
    get { newTab.isPressed }
    set { newTab.isPressed = newValue }
  }

  func isNewTab(at point: NSPoint) -> Bool {
    box.frame.contains(point) && newTab.frame.contains(convert(point, to: box))
  }

  override func updateHover() { newTab.updateHover() }

  override func click(at point: NSPoint) {
    if isNewTab(at: point) { newTab.onClick() }
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    isNewTab(at: point) ? content?.menuItems : nil
  }
}

/// The divider, with Clear.
final class TodayDividerView: ElementView {
  /// Between the line and Clear.
  private static let gap: CGFloat = 6
  private static let inset: CGFloat = 10
  private static let thickness: CGFloat = 0.5

  private let line = PillView()
  private let clear = ClearButtonView()
  private(set) var showsClear = false

  var onClear: () -> Void {
    get { clear.onClick }
    set { clear.onClick = newValue }
  }

  init() {
    super.init(.group, identifier: "clair.todayDivider")
    line.fill = PinFill.dividerColor
    clear.isHidden = true
    addSubview(line)
    addSubview(clear)
  }

  /// Shows Clear, fading, with the line making room.
  func setShowsClear(_ shows: Bool, animated: Bool) {
    guard shows != showsClear else { return }
    showsClear = shows
    clear.isEnabled = shows
    guard animated else {
      clear.isHidden = !shows
      clear.alphaValue = 1
      layoutLine()
      return
    }
    if shows {
      clear.alphaValue = clear.isHidden ? 0 : clear.alphaValue
      clear.isHidden = false
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = IconButtonView.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      clear.animator().alphaValue = shows ? 1 : 0
      line.animator().frame = lineFrame
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, !self.showsClear else { return }
        self.clear.isHidden = true
        self.clear.alphaValue = 1
      }
    }
  }

  private var clearFrame: NSRect {
    let size = clear.intrinsicContentSize
    return NSRect(
      x: bounds.width - Self.inset - size.width, y: pixel((bounds.height - size.height) / 2), width: size.width,
      height: size.height)
  }

  private var lineFrame: NSRect {
    let end = showsClear ? clearFrame.minX - Self.gap : bounds.width - Self.inset
    return NSRect(
      x: Self.inset, y: Metrics.Divider.hairlineY, width: max(0, end - Self.inset), height: Self.thickness)
  }

  private func layoutLine() { line.frame = lineFrame }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    clear.frame = clearFrame
    layoutLine()
  }

  // MARK: Accessibility

  /// The line and Clear.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(showsClear ? lineFrame.union(clearFrame) : lineFrame, to: nil))
  }
}

/// "↓ Clear", a little fainter than the sidebar's other secondary text, and
/// stronger under the pointer.
final class ClearButtonView: IconButtonView {
  private static let gap: CGFloat = 3
  private static let rest = NSColor.secondary(opacity: 0.75)
  private static let hovered = NSColor.primary(opacity: 0.8)

  private let arrow = SymbolView()
  private let label = TextLabel(
    String(
      localized: "Clear", bundle: #bundle,
      comment: "Button at the end of the line above the sidebar's unpinned tabs. Closes those tabs."),
    font: .systemFont(ofSize: 11, weight: .medium), color: ClearButtonView.rest)
  private let content = ClearContentView()

  init() {
    super.init(glyph: .view(content), size: .zero)
    hasHoverBackground = false
    arrow.show("arrow.down", size: 9, weight: .bold)
    arrow.color = Self.rest
    content.addSubview(arrow)
    content.addSubview(label)
    content.onLayout = { [weak self] in self?.place() }
    buttonSize = NSSize(
      width: arrowWidth + Self.gap + label.intrinsicContentSize.width, height: label.intrinsicContentSize.height)
    help = String(
      localized: "Clear unpinned tabs", bundle: #bundle,
      comment: "Tooltip of the sidebar's Clear button, which closes the tabs below the pinned ones.")
    shortcut = ["⇧", "⌘", "K"]
    setAccessibilityIdentifier("clair.clearToday")
  }

  private var arrowWidth: CGFloat { arrow.image?.alignmentRect.width ?? 0 }

  private func place() {
    arrow.place(in: NSRect(x: 0, y: 0, width: arrowWidth, height: content.bounds.height))
    let size = label.intrinsicContentSize
    label.frame = NSRect(x: pixel(arrowWidth + Self.gap), y: 0, width: size.width, height: size.height)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    let color = isHovered ? Self.hovered : Self.rest
    arrow.color = color
    label.textColor = color
  }

  override func accessibilityLabel() -> String? { label.stringValue }

  private final class ClearContentView: NSView {
    var onLayout: (() -> Void)?

    override var isFlipped: Bool { true }

    override func layout() {
      super.layout()
      onLayout?()
    }
  }
}

/// "New Tab", which highlights while the command bar is open for a new tab.
/// The table clicks it.
final class NewTabRowView: ElementView {
  static let title = String(
    localized: "New Tab", bundle: #bundle,
    comment: "The row below the sidebar's pinned tabs, and the item in the sidebar's + menu. Opens a new tab.")
  private static let highlight = NSColor.accent(opacity: 0.18)

  var onClick: () -> Void = {}
  var isHighlighted = false {
    didSet { if isHighlighted != oldValue { updateFill() } }
  }
  /// Whether the button is down on it.
  var isPressed = false {
    didSet { if isPressed != oldValue { alphaValue = isPressed ? IconButtonView.pressedOpacity : 1 } }
  }

  private let pill = PillView()
  private let plus = SymbolView()
  private let label = TextLabel(NewTabRowView.title, font: Metrics.Row.titleFont, color: .secondaryLabelColor)
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateFill() }

  init() {
    super.init(.button, identifier: "clair.newTabRow")
    wantsLayer = true
    setAccessibilityLabel(Self.title)
    onAccessibilityPress = { [weak self] in self?.onClick() }
    pill.cornerRadius = Metrics.Row.cornerRadius
    plus.show("plus", size: 15, weight: .medium)
    for view in [pill, plus, label] { addSubview(view) }
  }

  private func updateFill() {
    pill.fill = isHighlighted ? Self.highlight : hover.isHovered ? SidebarFill.hoverColor : nil
  }

  func updateHover() { hover.update() }

  override func layout() {
    super.layout()
    pill.frame = NSRect(x: 0, y: Metrics.Row.pillInset, width: bounds.width, height: Metrics.Row.pillHeight)
    let icon = NSRect(
      x: Metrics.Row.horizontalPadding, y: pill.frame.midY - Metrics.Row.iconSize / 2, width: Metrics.Row.iconSize,
      height: Metrics.Row.iconSize)
    plus.place(in: icon)
    let size = label.intrinsicContentSize
    label.frame = NSRect(
      x: icon.maxX + Metrics.Row.titleGap, y: pixel(pill.frame.midY - size.height / 2), width: size.width,
      height: size.height)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    needsLayout = true
  }
}
