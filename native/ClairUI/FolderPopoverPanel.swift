// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What a folder's popover asks the window to do.
@MainActor
protocol FolderPopoverActions: AnyObject {
  func openPin(_ pinID: PinID)
  func showSplit(of tabID: TabID)
  /// Opens the split of `pinID`, which isn't open, with the keyboard in its
  /// page.
  func openSplitPage(_ pinID: PinID)
  func removePin(_ pinID: PinID)
  func closeKeepingPin(_ pinID: PinID)
  func closeSplit(of tabID: TabID)
  func copyLink(ofPin pinID: PinID)
  func copyLinks(ofPins pinIDs: [PinID])
}

extension BrowserWindowController: FolderPopoverActions {}

/// A closed folder's popover's window: a borderless child of the browser
/// window, over the page beside the sidebar, that takes the keyboard for its
/// field and stands for the browser window meanwhile, which stays main and is
/// drawn as key.
final class FolderPopoverPanel: NSPanel, StandsForParentWhileKey {
  /// Esc where the field doesn't take it.
  var onEscape: (() -> Void)?

  init() {
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    becomesKeyOnlyIfNeeded = false
    animationBehavior = .none
    collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
    setAccessibilityIdentifier("clair.folderPopover")
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  override func cancelOperation(_ sender: Any?) {
    onEscape?()
  }
}

/// A closed folder's popover's content: a field over the folder's tabs, on
/// the surface of Clair's popovers. The field takes the keyboard, and sends
/// Up, Down, Return and Esc to the list. It reads the folder from the model
/// as it updates its constraints, so its rows follow the folder's tabs.
final class FolderPopoverView: ElementView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
  static let noMatch = String(
    localized: "No tabs matching that search", bundle: #bundle,
    comment: "A sidebar folder's popover, in place of its tabs, when none matches what was typed in its search field.")

  let model: BrowserWindowModel
  let folderID: FolderID
  private weak var actions: (any FolderPopoverActions)?
  /// It's used: something was typed or deleted, an arrow moved the highlight,
  /// or a row's menu opened.
  var onUse: (() -> Void)?
  var onEscape: (() -> Void)?
  /// A row was chosen and its tab shown.
  var onChoose: (() -> Void)?
  /// The pointer came into the popover, or left it.
  var onPointerInside: ((Bool) -> Void)?
  /// How many tabs the folder has, which the popover's height follows.
  var onTabCountChange: ((Int) -> Void)?

  private let surface = NSVisualEffectView()
  /// Over the material, so that the page shows through less, as in Arc.
  private let tint = DynamicFillView(
    color: NSColor(name: nil) { appearance in
      (appearance.isDark ? NSColor.windowBackgroundColor : .white).withAlphaComponent(
        Metrics.FolderPopover.tintOpacity)
    })
  /// The magnifying glass before the field, and the line under it.
  private let glyph = NSImageView.symbol("magnifyingglass", size: Metrics.FolderPopover.glyphSize, weight: .medium)
  private let divider = NSBox()
  let field = OverlayTextField()
  private let list = NSView()
  let scrollView = NSScrollView()
  let table = FolderPopoverTableView()
  let emptyLabel = NSTextField.label(
    FolderPopoverView.noMatch, font: .systemFont(ofSize: 13), color: .secondaryLabelColor)
  /// The rows shown: the folder's tabs that match the text.
  private(set) var rows: [FolderPopoverRow] = []
  /// How many tabs the folder has, matching or not.
  private(set) var tabCount = 0
  /// The highlighted row, which Return chooses.
  private(set) var highlighted: Int?
  /// The row under the pointer, which shows its button.
  private var hoveredRow: Int?
  private var text = ""
  /// Whether the next rows highlight their first, as after the text changed.
  private var highlightsFirst = true
  private var folderName: String?
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onPointerInside?($0) }

  init(model: BrowserWindowModel, folderID: FolderID, actions: (any FolderPopoverActions)?) {
    self.model = model
    self.folderID = folderID
    self.actions = actions
    super.init(.group, identifier: "clair.folderPopoverContent")
    // Its layer scales as it grows in and shrinks away.
    wantsLayer = true
    surface.material = .popover
    surface.blendingMode = .behindWindow
    surface.state = .active
    surface.wantsLayer = true
    surface.layer?.cornerRadius = Metrics.FolderPopover.cornerRadius
    surface.layer?.cornerCurve = .continuous
    surface.layer?.masksToBounds = true
    addSubview(constrained: surface)
    surface.addSubview(constrained: tint)
    field.font = Metrics.FolderPopover.fieldFont
    field.delegate = self
    field.setAccessibilityIdentifier("clair.folderPopoverField")
    addSubview(constrained: glyph)
    addSubview(constrained: field)
    divider.boxType = .separator
    addSubview(constrained: divider)
    makeList()
    addSubview(constrained: list)
    let inset = Metrics.FolderPopover.fieldInset
    let fieldMiddle = Metrics.FolderPopover.fieldHeight / 2
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: leadingAnchor), surface.trailingAnchor.constraint(equalTo: trailingAnchor),
      surface.topAnchor.constraint(equalTo: topAnchor), surface.bottomAnchor.constraint(equalTo: bottomAnchor),
      tint.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
      tint.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
      tint.topAnchor.constraint(equalTo: surface.topAnchor),
      tint.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
      glyph.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
      glyph.centerYAnchor.constraint(equalTo: topAnchor, constant: fieldMiddle),
      field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.FolderPopover.fieldLeading),
      field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
      field.centerYAnchor.constraint(equalTo: topAnchor, constant: fieldMiddle),
      divider.leadingAnchor.constraint(equalTo: leadingAnchor), divider.trailingAnchor.constraint(equalTo: trailingAnchor),
      divider.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.FolderPopover.fieldHeight),
      list.leadingAnchor.constraint(equalTo: leadingAnchor), list.trailingAnchor.constraint(equalTo: trailingAnchor),
      list.topAnchor.constraint(
        equalTo: topAnchor, constant: Metrics.FolderPopover.fieldHeight + Metrics.FolderPopover.listGap),
      list.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  /// The rows' table in a scroll view, and the text for no match, in the
  /// list's room.
  private func makeList() {
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tab"))
    column.resizingMask = .autoresizingMask
    table.addTableColumn(column)
    table.headerView = nil
    table.style = .plain
    table.backgroundColor = .clear
    table.selectionHighlightStyle = .none
    table.intercellSpacing = .zero
    table.rowHeight = Metrics.Row.pitch
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.refusesFirstResponder = true
    table.focusRingType = .none
    table.dataSource = self
    table.delegate = self
    scrollView.documentView = table
    scrollView.drawsBackground = false
    scrollView.borderType = .noBorder
    scrollView.hasVerticalScroller = true
    scrollView.hasHorizontalScroller = false
    scrollView.autohidesScrollers = true
    scrollView.verticalScroller?.controlSize = .small
    scrollView.horizontalScrollElasticity = .none
    scrollView.automaticallyAdjustsContentInsets = false
    scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: Metrics.FolderPopover.listBottom, right: 0)
    list.translatesAutoresizingMaskIntoConstraints = false
    list.addSubview(constrained: scrollView)
    list.addSubview(constrained: emptyLabel)
    emptyLabel.alignment = .center
    emptyLabel.isHidden = true
    NSLayoutConstraint.activate([
      scrollView.leadingAnchor.constraint(equalTo: list.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: list.trailingAnchor),
      scrollView.topAnchor.constraint(equalTo: list.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: list.bottomAnchor),
      emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: list.leadingAnchor, constant: 12),
      emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: list.trailingAnchor, constant: -12),
      emptyLabel.centerXAnchor.constraint(equalTo: list.centerXAnchor),
      emptyLabel.topAnchor.constraint(equalTo: list.topAnchor, constant: Metrics.Row.pitch / 2 - 8),
    ])
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  // MARK: The model

  /// The folder's tabs that match the text, from the model.
  override func updateConstraints() {
    if let folder = PinsLogic.allFolders(model.pinnedItems).first(where: { $0.folderID == folderID }) {
      if folder.name != folderName {
        folderName = folder.name
        field.placeholderString = String(
          localized: "Search \(folder.name)…", bundle: #bundle,
          comment: "Placeholder of the search field in a sidebar folder's popover. The folder's name.")
      }
      let all = FolderPopoverList.rows(of: folder, highlighted: model.highlightedTab, tab: model.tab(ofPin:))
      show(FolderPopoverList.filter(all, by: text), tabCount: all.count)
    }
    super.updateConstraints()
  }

  private func show(_ newRows: [FolderPopoverRow], tabCount: Int) {
    let changed = newRows.map(\.shown) != rows.map(\.shown)
    let highlightedID = highlighted.flatMap { rows.indices.contains($0) ? rows[$0].id : nil }
    let oldIndex = highlighted
    rows = newRows
    if highlightsFirst {
      highlightsFirst = false
      highlighted = rows.isEmpty ? nil : 0
    } else if changed {
      highlighted = FolderPopoverList.keptHighlight(id: highlightedID, index: oldIndex, in: rows)
    }
    if changed {
      hoveredRow = nil
      table.reloadData()
    } else {
      refreshVisibleRows()
    }
    scrollView.setHidden(rows.isEmpty)
    emptyLabel.setHidden(!rows.isEmpty)
    if tabCount != self.tabCount {
      self.tabCount = tabCount
      let report = onTabCountChange
      ModelEffect.untracked { report?(tabCount) }
    }
  }

  // MARK: The field

  func controlTextDidChange(_ notification: Notification) {
    onUse?()
    // The list hears of the text once an input method has committed it.
    guard !field.hasMarkedText else { return }
    text = field.text
    highlightsFirst = true
    needsUpdateConstraints = true
    updateConstraintsForSubtreeIfNeeded()
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    guard !textView.hasMarkedText() else { return false }
    let event = NSApp.currentEvent
    let keyDown = event?.type == .keyDown ? event : nil
    // An arrow moves the highlight with or without modifiers.
    if let arrow = keyDown.flatMap({ CommandBarKey.arrow(keyCode: $0.keyCode) }) {
      return perform(.moveSelection(arrow))
    }
    let action = CommandBarKey.action(
      for: selector, arrow: nil, modifiers: keyDown?.modifierFlags ?? [], isRepeat: keyDown?.isARepeat ?? false,
      fieldIsEmpty: textView.string.isEmpty)
    return perform(action)
  }

  /// Does what a key in the field says; false lets the field have it.
  @discardableResult
  func perform(_ action: CommandBarKey) -> Bool {
    switch action {
    case .moveSelection(let delta):
      onUse?()
      moveHighlight(by: delta)
    case .submit:
      if let highlighted { choose(highlighted) }
    case .cancel:
      onEscape?()
    case .acceptKeyword, .nothing:
      break
    case .selectAll:
      field.currentEditor()?.selectAll(nil)
    case .leaveKeywordMode, .deleteSelected, .pass:
      return false
    }
    return true
  }

  /// Gives the field the keyboard.
  func takeKeyboard() {
    window?.makeFirstResponder(field)
  }

  // MARK: The rows

  func moveHighlight(by delta: Int) {
    setHighlight(FolderPopoverList.move(highlighted, by: delta, count: rows.count))
    if let highlighted { table.scrollRowToVisible(highlighted) }
  }

  private func setHighlight(_ index: Int?) {
    guard index != highlighted else { return }
    highlighted = index
    refreshVisibleRows()
  }

  /// Shows the tab of row `index`, and closes the popover.
  func choose(_ index: Int) {
    guard rows.indices.contains(index) else { return }
    switch rows[index].choice {
    case .openPin(let pinID): actions?.openPin(pinID)
    case .showSplit(let tabID): actions?.showSplit(of: tabID)
    case .openSplitPage(let pinID): actions?.openSplitPage(pinID)
    }
    onChoose?()
  }

  /// The button of row `index`: what it does in the sidebar, and nothing
  /// else. The field keeps the keyboard and its text.
  func pressButton(_ index: Int) {
    guard rows.indices.contains(index) else { return }
    switch rows[index].buttonAction {
    case .closeKeepingPin(let pinID): actions?.closeKeepingPin(pinID)
    case .removePin(let pinID): actions?.removePin(pinID)
    case .closeSplit(let tabID): actions?.closeSplit(of: tabID)
    }
  }

  func copyLink(_ index: Int) {
    guard rows.indices.contains(index) else { return }
    let pins = rows[index].pins.map(\.pinID)
    if pins.count > 1 {
      actions?.copyLinks(ofPins: pins)
    } else {
      actions?.copyLink(ofPin: rows[index].id)
    }
  }

  private func rowHovered(_ index: Int, isHovered: Bool) {
    if isHovered {
      hoveredRow = index
      setHighlight(index)
    } else if hoveredRow == index {
      hoveredRow = nil
    }
    refreshVisibleRows()
  }

  private func refreshVisibleRows() {
    let visible = table.rows(in: table.visibleRect)
    guard visible.length > 0 else { return }
    for index in visible.location..<(visible.location + visible.length) {
      (table.view(atColumn: 0, row: index, makeIfNecessary: false) as? FolderPopoverRowView)?.show(
        rows[index], isHighlighted: index == highlighted, isHovered: index == hoveredRow)
    }
  }

  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let id = FolderPopoverRowView.reuseIdentifier
    let view = tableView.makeView(withIdentifier: id, owner: nil) as? FolderPopoverRowView ?? FolderPopoverRowView()
    view.identifier = id
    view.onHover = { [weak self, weak view] isHovered in
      guard let self, let view else { return }
      let index = self.table.row(for: view)
      if index >= 0 { self.rowHovered(index, isHovered: isHovered) }
    }
    view.onClick = { [weak self, weak view] in
      guard let self, let view else { return }
      let index = self.table.row(for: view)
      if index >= 0 { self.choose(index) }
    }
    view.onButton = { [weak self, weak view] in
      guard let self, let view else { return }
      let index = self.table.row(for: view)
      if index >= 0 { self.pressButton(index) }
    }
    view.onCopyLink = { [weak self, weak view] in
      guard let self, let view else { return }
      let index = self.table.row(for: view)
      if index >= 0 { self.copyLink(index) }
    }
    view.onMenu = { [weak self] in self?.onUse?() }
    if rows.indices.contains(row) {
      view.show(rows[row], isHighlighted: row == highlighted, isHovered: row == hoveredRow)
    }
    return view
  }
}

/// The popover's table: it never takes the keyboard, which stays in the
/// field, and its rows take their own clicks.
final class FolderPopoverTableView: NSTableView {
  override var acceptsFirstResponder: Bool { false }
  override func validateProposedFirstResponder(_ responder: NSResponder, for event: NSEvent?) -> Bool { true }
}

/// A row of the popover: the tab's icon and title in the sidebar's row's
/// pill, highlighted while it's the one Return chooses, and the tab's button
/// under the pointer. A split has an icon for each page and both titles, with a
/// line between them, unless it has a name. VoiceOver reads it as its title, with its button
/// inside.
final class FolderPopoverRowView: ElementView {
  static let reuseIdentifier = NSUserInterfaceItemIdentifier("clair.folderPopoverRow")

  var onHover: ((Bool) -> Void)?
  var onClick: (() -> Void)?
  var onButton: (() -> Void)?
  var onCopyLink: (() -> Void)?
  /// Its menu opens.
  var onMenu: (() -> Void)?

  /// Between two icons, which are as far apart as their size and this.
  private static let iconGap: CGFloat = 2
  /// The line between two titles, in the middle of the gap between them.
  private static let lineSize = NSSize(width: 1, height: 12)
  private static let lineGap: CGFloat = 6

  private let pill = PillView()
  private let icons = NSStackView()
  private(set) var iconViews: [PageIconView] = []
  /// The titles, side by side in the room between the icons and the button.
  private let titles = NSStackView()
  private(set) var titleLabels: [NSTextField] = []
  /// What the row shows, which its menu is for.
  private var pageCount = 1
  let button = RowButton()
  private(set) var isHighlighted = false
  private var isPressed = false
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover?($0) }

  init() {
    super.init(.group, identifier: "clair.folderPopoverRow")
    pill.cornerRadius = Metrics.Row.cornerRadius
    icons.distribution = .fill
    icons.spacing = Self.iconGap
    titles.spacing = Self.lineGap
    // The titles share its width, and the last takes what's over.
    titles.distribution = .fill
    addSubview(constrained: pill)
    addSubview(constrained: icons)
    addSubview(constrained: titles)
    addSubview(constrained: button)
    button.isHidden = true
    button.onClick = { [weak self] in self?.onButton?() }
    let inset = Metrics.FolderPopover.rowInset
    // Up to the row's end, or to the button while it shows.
    titlesToEnd = titles.trailingAnchor.constraint(
      equalTo: pill.trailingAnchor, constant: -Metrics.Row.horizontalPadding)
    titlesToButton = titles.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -4)
    NSLayoutConstraint.activate([
      pill.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
      pill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
      pill.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.Row.pillInset),
      pill.heightAnchor.constraint(equalToConstant: Metrics.Row.pillHeight),
      icons.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: Metrics.Row.horizontalPadding),
      icons.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
      titles.leadingAnchor.constraint(equalTo: icons.trailingAnchor, constant: Metrics.Row.titleGap),
      titles.centerYAnchor.constraint(equalTo: pill.centerYAnchor), titlesToEnd,
      button.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -Metrics.Row.closeTrailing),
      button.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
    ])
  }

  private var titlesToEnd: NSLayoutConstraint!
  private var titlesToButton: NSLayoutConstraint!

  /// An icon view for each of the row's pages.
  private func makeIcons(_ count: Int) {
    guard iconViews.count != count else { return }
    for view in iconViews { view.removeFromSuperview() }
    iconViews = (0..<count).map { _ in
      let icon = PageIconView()
      icon.adaptsFavicon = true
      icons.addArrangedSubview(icon)
      NSLayoutConstraint.activate([
        icon.widthAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
        icon.heightAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
      ])
      return icon
    }
  }

  /// A label for each of the row's titles, with a line between two. Each has
  /// the room it needs, and where they don't fit, the longer is cut first,
  /// down to an equal share.
  private func makeTitles(_ count: Int) {
    guard titleLabels.count != count else { return }
    for view in titles.arrangedSubviews { view.removeFromSuperview() }
    titleLabels = []
    for index in 0..<count {
      if index > 0 {
        let line = PillView()
        line.fill = PinFill.dividerColor
        titles.addArrangedSubview(line)
        NSLayoutConstraint.activate([
          line.widthAnchor.constraint(equalToConstant: Self.lineSize.width),
          line.heightAnchor.constraint(equalToConstant: Self.lineSize.height),
        ])
      }
      let label = NSTextField.label(font: Metrics.Row.titleFont, isElement: false, takesClicks: false)
      label.setContentHuggingPriority(.init(751), for: .horizontal)
      titles.addArrangedSubview(label)
      titleLabels.append(label)
      let taken = CGFloat(count - 1) * (Self.lineSize.width + 2 * Self.lineGap)
      label.widthAnchor.constraint(
        greaterThanOrEqualTo: titles.widthAnchor, multiplier: 1 / CGFloat(count), constant: -taken / CGFloat(count)
      ).withPriority(.init(600)).isActive = true
    }
    // What the titles leave.
    let rest = NSView()
    rest.setContentHuggingPriority(.init(1), for: .horizontal)
    rest.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    titles.addArrangedSubview(rest)
    if let last = titleLabels.last { titles.setCustomSpacing(0, after: last) }
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Shows `row`, highlighted or not, with its button while the pointer is
  /// on it.
  func show(_ row: FolderPopoverRow, isHighlighted: Bool, isHovered: Bool) {
    self.isHighlighted = isHighlighted
    pageCount = row.pins.count
    makeIcons(row.icons.count)
    for (view, icon) in zip(iconViews, row.icons) {
      view.icon = .pin(
        icon.image, isLoading: icon.isLoading,
        placeholder: .globe(size: Metrics.Row.faviconSize * PageIconView.pinGlobeShare))
    }
    makeTitles(row.titles.count)
    for (label, title) in zip(titleLabels, row.titles) where label.stringValue != title { label.stringValue = title }
    if accessibilityLabel() != row.title { setAccessibilityLabel(row.title) }
    pill.showRow(isActive: false, isHovered: isHighlighted)
    button.show(
      row.button.systemImage, help: row.button.help,
      identifier: row.button == .closeKeepingPin ? "clair.folderPopoverClose" : "clair.folderPopoverRemove")
    button.setHidden(!isHovered)
    // Off first, so the two never hold at once.
    let (off, on) = isHovered ? (titlesToEnd!, titlesToButton!) : (titlesToButton!, titlesToEnd!)
    if off.isActive { off.isActive = false }
    if !on.isActive { on.isActive = true }
    setAccessibilitySelected(isHighlighted)
    onAccessibilityPress = { [weak self] in self?.onClick?() }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  // MARK: Clicks

  override func mouseDown(with event: NSEvent) {
    isPressed = true
  }

  override func mouseUp(with event: NSEvent) {
    defer { isPressed = false }
    guard isPressed, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    onClick?()
  }

  /// The row's menu: Copy Link, as the tab's in the sidebar has, or a split's
  /// Copy Links, for all its pages.
  override func menu(for event: NSEvent) -> NSMenu? {
    onMenu?()
    let menu = NSMenu()
    let title = pageCount > 1 ? PinsLogic.copyLinksTitle : PinsLogic.copyLinkTitle
    let item = NSMenuItem(title: title, action: #selector(copyLink), keyEquivalent: "")
    item.target = self
    menu.addItem(item)
    return menu
  }

  @objc private func copyLink() {
    onCopyLink?()
  }
}

extension NSLayoutConstraint {
  /// The constraint at `priority`.
  fileprivate func withPriority(_ priority: NSLayoutConstraint.Priority) -> NSLayoutConstraint {
    self.priority = priority
    return self
  }
}

/// Shows a folder's popover for its controller: a new panel each time, a
/// child of the browser window, beside the sidebar and centred on the row,
/// which takes the keyboard and fades in, and gives the browser window the
/// keyboard back as it goes.
@MainActor
final class FolderPopoverPresenter: FolderPopoverPresenting {
  private let model: BrowserWindowModel
  private weak var controller: FolderPopoverController?
  private weak var actions: (any FolderPopoverActions)?
  /// The browser window's key state changed, as its panel took the keyboard
  /// or gave it back.
  var onKeyChange: (() -> Void)?
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The panel showing, if any.
  private(set) var panel: FolderPopoverPanel?
  private(set) var view: FolderPopoverView?
  /// The showing panel's growing in, while it lasts.
  private(set) var appearing: FolderPopoverAnimation?
  /// A panel closed, to show the next popover in.
  private var spare: FolderPopoverPanel?
  /// The panel on the screen, transparent, while the pointer rests on a
  /// folder's row (`preparePopover(beside:)`).
  private(set) var prepared: FolderPopoverPanel?
  /// The panels shrinking away, each closed as its animation ends.
  private(set) var leaving: [FolderPopoverAnimation] = []
  private weak var parentWindow: NSWindow?
  /// The row it shows beside, in screen coordinates, and the sidebar's
  /// trailing edge, as it showed.
  private var rowFrame = NSRect.zero
  private var sidebarTrailing: CGFloat = 0
  private var monitor: Any?
  /// Passes keys to the panel until it has the keyboard.
  private var keyMonitor: Any?
  /// The window whose keys `keyMonitor` passes on: a popover shrinking away
  /// stops only its own, not those of one shown or gone since.
  private weak var keysPassedFrom: NSWindow?
  private var observers: [any NSObjectProtocol] = []
  /// The panel's own, which go with it.
  private var panelObservers: [any NSObjectProtocol] = []
  /// How many menus are open: none of the popover's shows meanwhile.
  private(set) var openMenus = 0

  init(model: BrowserWindowModel, controller: FolderPopoverController, actions: (any FolderPopoverActions)?) {
    self.model = model
    self.controller = controller
    self.actions = actions
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.openMenus += 1
          // A row's own menu, which a press in the popover opens, keeps it.
          let isRowMenu = self.panel.map { NSApp.currentEvent?.window === $0 } ?? false
          if !isRowMenu { self.controller?.dismiss() }
        }
      })
    observers.append(
      center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.openMenus = max(0, self.openMenus - 1)
        }
      })
  }

  isolated deinit {
    (observers + panelObservers).forEach(NotificationCenter.default.removeObserver)
    if let monitor { NSEvent.removeMonitor(monitor) }
    if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
  }

  /// Whether a menu is open, other than a row's in the popover.
  var isMenuOpen: Bool { openMenus > 0 }

  /// Whether the popover's panel has the keyboard.
  var isKey: Bool { panel?.isKeyWindow ?? false }

  func showPopover(of folderID: FolderID, beside row: NSView) {
    guard let parent = row.window, let controller else { return }
    // Whether a popover still has the keyboard, the one showing or one
    // shrinking away: it moves from there at once, as the browser window
    // doesn't take part.
    let popoverHasKeyboard = panel?.isKeyWindow == true || leaving.contains { $0.panel.isKeyWindow }
    stopPassingKeys()
    removePanel()
    let view = FolderPopoverView(model: model, folderID: folderID, actions: actions)
    view.onUse = { [weak controller] in controller?.hold() }
    view.onEscape = { [weak controller] in controller?.escape() }
    view.onChoose = { [weak controller] in controller?.dismiss() }
    view.onPointerInside = { [weak controller] isInside in controller?.pointerInPopoverChanged(isInside) }
    view.onTabCountChange = { [weak self] count in self?.place(tabCount: count) }
    let panel = prepared ?? spare ?? FolderPopoverPanel()
    if prepared == nil { spare = nil }
    prepared = nil
    panel.ignoresMouseEvents = false
    panel.alphaValue = 1
    panel.onEscape = { [weak controller] in controller?.escape() }
    panel.contentView = view
    // Light or dark as the browser window, as an incognito window is dark
    // whatever the system's appearance.
    panel.appearance = parent.effectiveAppearance
    self.panel = panel
    self.view = view
    parentWindow = parent
    rowFrame = parent.convertToScreen(row.convert(row.bounds, to: nil))
    sidebarTrailing = Self.sidebarTrailing(of: row, in: parent)
    view.layoutSubtreeIfNeeded()
    place(tabCount: view.tabCount)
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      panelObservers.append(
        NotificationCenter.default.addObserver(forName: name, object: panel, queue: nil) { [weak self] _ in
          MainActor.assumeIsolated { self?.onKeyChange?() }
        })
    }
    model.folderPopoverFolder = folderID
    watchClicks()
    // Grows in from the row, transparent and small before it's on the
    // screen, and takes the keyboard once it has grown: the browser window
    // giving the keyboard up holds back what the screen shows by a third of
    // a second, as the engine takes it in, which would swallow the
    // animation. A key pressed meanwhile goes to the field at once. With
    // Reduce Motion it shows and takes the keyboard at once.
    if reducesMotion() {
      if panel.parent !== parent { parent.addChildWindow(panel, ordered: .above) }
      takeKeyboard()
      return
    }
    let animation = FolderPopoverAnimation(panel: panel, view: view, anchor: anchor(in: panel), showing: true, from: 0)
    animation.onEnd = { [weak self, weak animation] in
      guard let self, self.appearing === animation else { return }
      self.appearing = nil
      self.takeKeyboard()
    }
    appearing = animation
    panel.alphaValue = 0
    if panel.parent !== parent { parent.addChildWindow(panel, ordered: .above) }
    animation.start()
    if popoverHasKeyboard {
      takeKeyboard()
    } else {
      passKeys(from: parent, to: panel, withShortcuts: false) { [weak self] in self?.takeKeyboard() }
    }
  }

  /// Gives the showing panel the keyboard, with its field the first
  /// responder.
  private func takeKeyboard() {
    stopPassingKeys()
    guard let panel, let view else { return }
    panel.makeKeyAndOrderFront(nil)
    view.takeKeyboard()
  }

  /// Until the keyboard moves from `from` to `to`, a key pressed in `from`
  /// moves it at once, by `move`, and goes to `to`: typing as the popover
  /// grows in still searches, and typing as it shrinks away reaches the
  /// page. A shortcut with Command or Control goes on as it would, moving
  /// the keyboard first only `withShortcuts`.
  private func passKeys(from: NSWindow, to: NSWindow, withShortcuts: Bool, move: @escaping () -> Void) {
    stopPassingKeys()
    keysPassedFrom = from
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak from, weak to] event in
      let isShortcut = !event.modifierFlags.intersection([.command, .control]).isEmpty
      // A key typed by a test may come without its window: the key one's.
      let isFrom = event.window == nil || event.window === from
      let target = MainActor.assumeIsolated { () -> NSWindow? in
        guard let self, let from, let to, from.isKeyWindow, isFrom, !isShortcut || withShortcuts else { return nil }
        self.stopPassingKeys()
        move()
        return to
      }
      guard let target, !isShortcut else { return event }
      target.sendEvent(event)
      return nil
    }
  }

  private func stopPassingKeys() {
    if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    keyMonitor = nil
    keysPassedFrom = nil
  }

  /// Where the popover grows from and shrinks to: its leading edge, level
  /// with the folder's row, in its content's flipped coordinates.
  private func anchor(in panel: NSWindow) -> CGPoint {
    let frame = panel.frame
    return CGPoint(x: 0, y: min(max(frame.maxY - rowFrame.midY, 0), frame.height))
  }

  /// Puts a panel on the screen beside `row`, transparent and letting
  /// clicks through, while the pointer rests there, for the popover to show
  /// in: a window ordered in as the rest ends reaches the screen a tenth of
  /// a second late, which swallows the start of its growing in.
  func preparePopover(beside row: NSView) {
    guard let parent = row.window else { return }
    let panel = prepared ?? spare ?? FolderPopoverPanel()
    if prepared == nil { spare = nil }
    prepared = panel
    panel.alphaValue = 0
    panel.ignoresMouseEvents = true
    let rowFrame = parent.convertToScreen(row.convert(row.bounds, to: nil))
    let trailing = Self.sidebarTrailing(of: row, in: parent)
    panel.setFrame(
      Self.frame(row: rowFrame, sidebarTrailing: trailing, parent: parent, tabCount: 1), display: false)
    if panel.parent !== parent {
      panel.parent?.removeChildWindow(panel)
      parent.addChildWindow(panel, ordered: .above)
    }
  }

  var isPointerBetweenRowAndPopover: Bool {
    guard let panel else { return false }
    // Inclusive of its edges: the pointer on the popover's or the row's edge
    // is between them too.
    let between = Metrics.FolderPopover.between(row: rowFrame, popover: panel.frame).insetBy(dx: -1, dy: -1)
    return between.contains(NSEvent.mouseLocation)
  }

  func cancelPreparation() {
    guard let prepared else { return }
    self.prepared = nil
    close(prepared)
  }

  /// The panel's frame for a folder of `tabCount` tabs, worked out as it
  /// shows and as the folder's tabs change. Set by hand, as the
  /// tooltip's: a window's frame.
  private func place(tabCount: Int) {
    guard let panel, let parent = parentWindow else { return }
    let frame = Self.frame(row: rowFrame, sidebarTrailing: sidebarTrailing, parent: parent, tabCount: tabCount)
    if panel.frame != frame { panel.setFrame(frame, display: true) }
  }

  private static func frame(row: NSRect, sidebarTrailing: CGFloat, parent: NSWindow, tabCount: Int) -> NSRect {
    let screen = (parent.screen ?? NSScreen.main)?.visibleFrame ?? .infinite
    return Metrics.FolderPopover.frame(
      row: row, sidebarTrailing: sidebarTrailing, window: parent.frame, screen: screen, tabCount: tabCount)
  }

  /// The trailing edge, on the screen, of the sidebar that holds `row`.
  private static func sidebarTrailing(of row: NSView, in parent: NSWindow) -> CGFloat {
    let sidebar = Self.sidebar(around: row) ?? row
    return parent.convertToScreen(sidebar.convert(sidebar.bounds, to: nil)).maxX
  }

  /// The sidebar that holds `view`, whose trailing edge the popover is
  /// beside, docked or revealed.
  private static func sidebar(around view: NSView) -> NSView? {
    var current = view.superview
    while let shown = current {
      if shown is SidebarRootView { return shown }
      current = shown.superview
    }
    return nil
  }

  /// A press outside the popover closes it, and goes on to what it pressed.
  /// One in the browser window gives it the keyboard back first, also while
  /// the popover shrinks away: AppKit would take the press for the click that
  /// brings the window forward, which a sidebar row doesn't act on.
  private func watchClicks() {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
      [weak self] event in
      MainActor.assumeIsolated {
        guard let self else { return }
        if let panel = self.panel {
          guard event.window !== panel else { return }
          self.controller?.dismiss()
        }
        guard event.type == .leftMouseDown, let parent = self.parentWindow, event.window === parent else { return }
        self.leaving.forEach { Self.giveKeyboardBack(from: $0.panel, to: parent) }
      }
      return event
    }
  }

  /// Stops watching once no popover shows or shrinks away.
  private func stopWatchingClicks() {
    guard panel == nil, leaving.isEmpty else { return }
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
  }

  func hidePopover() {
    defer { stopWatchingClicks() }
    stopPassingKeys()
    model.folderPopoverFolder = nil
    guard let panel else { return }
    stopObservingPanel()
    let parent = parentWindow
    self.panel = nil
    let view = self.view
    self.view = nil
    let shown = appearing?.shown ?? 1
    appearing?.stop()
    appearing = nil
    guard !reducesMotion(), panel.isVisible, let view else {
      Self.giveKeyboardBack(from: panel, to: parent)
      close(panel)
      return
    }
    // Shrinks back from where its growing in got to, and then gives the
    // browser window the keyboard back, for the reason it takes it late.
    let animation = FolderPopoverAnimation(
      panel: panel, view: view, anchor: anchor(in: panel), showing: false, from: shown)
    animation.onEnd = { [weak self, weak animation] in
      Self.giveKeyboardBack(from: panel, to: parent)
      Self.close(panel)
      guard let self else { return }
      self.spare = panel
      self.leaving.removeAll { $0 === animation }
      self.stopWatchingClicks()
      // Its own keys, not another popover's, shown or gone since.
      if self.keysPassedFrom === panel { self.stopPassingKeys() }
    }
    leaving.append(animation)
    animation.start()
    if panel.isKeyWindow, let parent {
      passKeys(from: panel, to: parent, withShortcuts: true) { Self.giveKeyboardBack(from: panel, to: parent) }
    }
  }

  /// The browser window takes the keyboard back from `panel`, if it still
  /// has it, which gives it to the view that had it.
  private static func giveKeyboardBack(from panel: NSWindow, to parent: NSWindow?) {
    if panel.isKeyWindow, let parent, parent.isVisible { parent.makeKey() }
  }

  private func stopObservingPanel() {
    panelObservers.forEach(NotificationCenter.default.removeObserver)
    panelObservers = []
  }

  private func removePanel() {
    stopObservingPanel()
    appearing?.stop()
    appearing = nil
    if let panel { close(panel) }
    panel = nil
    view = nil
  }

  /// Closes `panel`, and keeps it to show the next popover in.
  private func close(_ panel: FolderPopoverPanel) {
    Self.close(panel)
    spare = panel
  }

  private static func close(_ panel: FolderPopoverPanel) {
    panel.parent?.removeChildWindow(panel)
    panel.orderOut(nil)
    panel.contentView = nil
  }
}

/// A folder's popover growing in from its row as it shows, or shrinking back
/// as it goes, as in Arc: the panel's opacity and its content's scale about
/// `anchor`, a frame at a time on the display link, with the window's shadow
/// taken again each frame so it follows the content's shape, which a Core
/// Animation transform alone wouldn't move. Its time starts at its first
/// frame, so work on the main thread before that doesn't cut it short.
@MainActor
final class FolderPopoverAnimation: NSObject {
  let panel: NSWindow
  private let view: NSView
  private let anchor: CGPoint
  private let showing: Bool
  private let from: CGFloat
  private let duration: TimeInterval
  private var started: CFTimeInterval?
  private var link: CADisplayLink?
  /// Ends it should the display stop sending frames, as for a view whose
  /// window closed meanwhile: the link would hold it, and it the window.
  private var deadline: Timer?
  /// Runs once it has ended, not when it's stopped.
  var onEnd: (() -> Void)?
  /// How far the popover shows, from 0, transparent and small, to 1.
  private(set) var shown: CGFloat

  init(panel: NSWindow, view: NSView, anchor: CGPoint, showing: Bool, from: CGFloat) {
    self.panel = panel
    self.view = view
    self.anchor = anchor
    self.showing = showing
    self.from = from
    shown = from
    // What's left of the way, as when it goes before it has fully shown.
    let full = showing ? Metrics.FolderPopover.showDuration : Metrics.FolderPopover.hideDuration
    duration = full * Double(showing ? 1 - from : from)
  }

  /// Draws its first state, and follows the display from the next frame.
  func start() {
    apply(from)
    let link = view.displayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    self.link = link
    let deadline = Timer(timeInterval: duration + Self.slack, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated { self?.finishNow() }
    }
    RunLoop.main.add(deadline, forMode: .common)
    self.deadline = deadline
  }

  /// How long past its time it may go before the deadline ends it: well
  /// past a first frame the engine's work holds back.
  private static let slack: TimeInterval = 1

  /// Ends at once, as its last frame would: for tests, which can't time a
  /// frame against the run loop's other work.
  func finishNow() {
    guard link != nil else { return }
    end()
  }

  /// Stops where it is, without ending.
  func stop() {
    link?.invalidate()
    link = nil
    deadline?.invalidate()
    deadline = nil
  }

  @objc private func step(_ link: CADisplayLink) {
    let now = link.timestamp
    let started = self.started ?? now
    self.started = started
    let t = duration > 0 ? (now - started) / duration : 1
    guard t < 1 else {
      end()
      return
    }
    let eased = Metrics.FolderPopover.eased(t, showing: showing)
    apply(from + ((showing ? 1 : 0) - from) * eased)
  }

  private func end() {
    stop()
    apply(showing ? 1 : 0)
    onEnd?()
  }

  private func apply(_ shown: CGFloat) {
    self.shown = shown
    panel.alphaValue = shown
    if let layer = view.layer {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer.sublayerTransform = layer.scaling(Metrics.FolderPopover.scale(shown: shown), about: anchor)
      CATransaction.commit()
    }
    panel.invalidateShadow()
  }
}
