// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the Space views ask the window to do (add-spaces design D10).
@MainActor
protocol SpaceActions: AnyObject {
  func showSpace(_ spaceID: SpaceID)
  /// The New Space form, in place of the header and the list.
  func beginNewSpace()
  func cancelNewSpace()
  /// `profile` nil uses the profile of the Space the window shows.
  func createSpace(named name: String, icon: String?, profile: ProfileID?)
  /// "New Profile…" in the form's profile popup: the new profile is chosen.
  func newProfileForNewSpace()
  /// Asks first when the Space has tabs (profiles spec, "Changing a Space's
  /// profile").
  func setProfile(_ profileID: ProfileID, forSpace spaceID: SpaceID)
  /// "New Profile…" in Set Profile: creates a profile and gives it to the
  /// Space.
  func newProfile(forSpace spaceID: SpaceID)
  /// Inline renaming and the icon field in the header.
  func beginRenamingSpace()
  func beginChangingSpaceIcon()
  func endEditingSpaceHeader()
  /// The page takes the keyboard if nothing else has, as after Tab in the
  /// Space's name field (migrate-window-to-appkit D19).
  func returnKeyboardToPage()
  func renameSpace(_ spaceID: SpaceID, to name: String)
  func setIcon(_ icon: String?, forSpace spaceID: SpaceID)
  /// Asks first when the Space has tabs.
  func deleteSpace(_ spaceID: SpaceID)
  func moveSpace(_ spaceID: SpaceID, to index: Int)
  func moveTab(_ tab: TabID, toSpace spaceID: SpaceID)
  func manageSpaces()
  /// New Folder: adds an open folder named "Untitled" at the end of the
  /// pinned section, with its name in a field (add-tab-folders D6).
  func newFolder()
}

/// What the Space header is editing, if anything.
enum SpaceHeaderEdit: Equatable {
  case renaming
  case icon
}

/// The current Space's icon and name above the tab list
/// (migrate-sidebar-to-appkit D18): the icon, an emoji 16.5 pt across from
/// 18 pt in, then the name 44 pt in, or the name alone from 16 pt in. Under
/// the pointer, while the Space has pinned tabs or folders, a pill shows, the
/// name slides aside for the chevron, and a click anywhere on it collapses
/// or expands the pinned section; the More
/// button opens its menu, as a right-click does. Rename Space… turns the name
/// into a field, with "Done" where the More button is. A row or tile dropped
/// on it is pinned last, under Arc's band (D7).
///
/// Laid out by constraints (adopt-idiomatic-appkit-window D6): the icon and
/// the name, or its field, in a row whose start slides aside for the
/// chevron, the name cut short before the More button. It reads what it
/// shows in `layout()` (D9); what changes with an animation, or takes the
/// keyboard, follows the model in a `ModelEffect` and the pointer as it
/// moves.
final class SpaceHeaderView: ElementView {
  /// Arc's, recorded at 60 fps: the pill shows and goes at once, while the
  /// name slides aside, and back, in about 85 ms as the chevron fades. The
  /// chevron turns as fast when the pinned section collapses or expands.
  static let chevronSlide: CFTimeInterval = 0.085

  private let model: BrowserWindowModel
  /// The Space sliding out and its pinned items, or nil for the window's.
  private let fixed: (space: (any ClairSpace)?, itemCount: Int)?
  /// The Space it shows: the window's, or the one sliding out.
  private var space: (any ClairSpace)? { fixed.map(\.space) ?? model.shownSpace }
  /// How many pinned items the Space has, pinned tabs and folders.
  private var itemCount = 0
  /// Nil while the header slides out, when it takes no clicks or drops.
  private weak var actions: (any WindowActions)?

  private let pill = PillView()
  private let band = PillView()
  private let strip = SpaceHeaderStrip()
  /// The icon and the name, or the name's field.
  private let titleRow = NSStackView()
  private let iconBox = NSView()
  private let icon = IconPickerView()
  private let iconFrame = DashedSquareView(cornerRadius: 6, dash: 3, gap: 2)
  private let nameLabel = NSTextField.label(
    font: Metrics.SpaceHeader.nameFont, color: .secondaryLabelColor, isElement: false)
  private let chevron = ChevronButton()
  private let more = IconButton(
    glyph: .symbol("ellipsis", size: Metrics.SpaceHeader.moreGlyphSize, weight: .bold),
    size: NSSize(width: Metrics.SpaceHeader.moreSize, height: Metrics.SpaceHeader.moreSize))
  private var field: SpaceNameField?
  private var done: TextButton?
  /// Where the row starts: after the chevron while it shows.
  private var rowStart: NSLayoutConstraint!
  /// Where the row ends at most: before the More button while it shows.
  private var rowEnd: NSLayoutConstraint!
  /// The field and "Done" while renaming.
  private var editConstraints: [NSLayoutConstraint] = []
  private var effect: ModelEffect?

  /// What the header last showed, which its changes animate from.
  private var edit: SpaceHeaderEdit?
  private var offersCollapse = false
  private var pinsCollapsed = false
  private var showsChevron = false
  private var showsMore = false
  private var acceptsDrops = false
  private var isDropTarget = false {
    didSet { if isDropTarget != oldValue { updateFills() } }
  }
  private var isShown = false
  /// Whether the effect has shown a Space, after which a collapse turns the
  /// chevron.
  private var hasShown = false
  /// Whether a press on the header may collapse or expand on release.
  private var isTracking = false
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// The window's header, or with `fixed`, that of the Space sliding out.
  init(model: BrowserWindowModel, fixed: (space: (any ClairSpace)?, itemCount: Int)?, actions: (any WindowActions)?) {
    self.model = model
    self.fixed = fixed
    self.actions = actions
    super.init(.group, identifier: "clair.spaceHeader")
    wantsLayer = true
    pill.cornerRadius = Metrics.Row.cornerRadius
    pill.fill = SidebarFill.hoverColor
    pill.isHidden = true
    band.fill = .controlAccentColor.withAlphaComponent(TabListRowView.bandOpacity)
    band.isHidden = true
    strip.onHover = { [weak self] _ in self?.hoverChanged() }
    icon.setAccessibilityIdentifier("clair.spaceIconField")
    icon.onEnd = { [weak actions] in actions?.endEditingSpaceHeader() }
    icon.isHidden = true
    iconFrame.isHidden = true
    chevron.isHidden = true
    chevron.onClick = { [weak self] in self?.toggle() }
    more.help = String(
      localized: "More", bundle: #bundle,
      comment: "Tooltip of the … button beside the Space's name in the sidebar, which opens the Space's menu.")
    more.setAccessibilityIdentifier("clair.spaceMore")
    more.makeMenu = { [weak self] in self.map { MenuBuilder.menu($0.menuItems) } }
    more.isHidden = true
    makeLayout()
    if actions != nil { registerForDraggedTypes([SidebarDragItem.pasteboardType]) }
  }

  private func makeLayout() {
    titleRow.orientation = .horizontal
    titleRow.alignment = .centerY
    titleRow.spacing = Metrics.SpaceHeader.nameGap
    titleRow.detachesHiddenViews = true
    iconBox.isHidden = true
    // The icon and its dashed square are wider than the icon's room in the
    // row, and centred on it. The emoji sits 1 pt above the square's middle,
    // which puts its middle half a point under the name's.
    icon.size = Metrics.SpaceHeader.iconFontSize
    for (view, lift) in [(icon, Metrics.SpaceHeader.iconLift), (iconFrame, 0)] as [(NSView, CGFloat)] {
      iconBox.addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
        view.widthAnchor.constraint(equalToConstant: Metrics.SpaceHeader.iconSize),
        view.topAnchor.constraint(equalTo: iconBox.topAnchor, constant: -lift),
        view.bottomAnchor.constraint(equalTo: iconBox.bottomAnchor, constant: -lift),
      ])
    }
    titleRow.addArrangedSubview(iconBox)
    titleRow.addArrangedSubview(nameLabel)
    titleRow.setCustomSpacing(Metrics.SpaceHeader.iconGap, after: iconBox)
    // The strip reads the name: a label's cell is an element of its own
    // even when the label isn't one.
    nameLabel.cell?.setAccessibilityElement(false)
    // Back to front, which is also the order VoiceOver reads them in: the
    // icon and the name's field before the strip, which reads the name and
    // shows none of the views inside it to VoiceOver, so the row isn't one
    // of them. The strip takes no presses, so the row under it gets them.
    for view in [band, pill, titleRow, strip, chevron, more] as [NSView] { addSubview(constrained: view) }
    let height = Metrics.SpaceHeader.height
    rowStart = titleRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.SpaceHeader.leading)
    rowEnd = titleRow.trailingAnchor.constraint(
      lessThanOrEqualTo: trailingAnchor, constant: -(Metrics.SpaceHeader.trailing + Metrics.SpaceHeader.nameGap))
    // A header narrower than its margins, as a pager not laid out yet, cuts
    // them short rather than fail.
    rowEnd.priority = .init(999)
    let pillEnd = pill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.Row.inset)
    pillEnd.priority = .init(999)
    NSLayoutConstraint.activate([
      band.leadingAnchor.constraint(equalTo: leadingAnchor), band.trailingAnchor.constraint(equalTo: trailingAnchor),
      band.topAnchor.constraint(equalTo: topAnchor), band.bottomAnchor.constraint(equalTo: bottomAnchor),
      pill.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.Row.inset),
      pillEnd, pill.topAnchor.constraint(equalTo: topAnchor), pill.heightAnchor.constraint(equalToConstant: height),
      strip.leadingAnchor.constraint(equalTo: leadingAnchor), strip.trailingAnchor.constraint(equalTo: trailingAnchor),
      strip.topAnchor.constraint(equalTo: topAnchor), strip.heightAnchor.constraint(equalToConstant: height),
      chevron.leadingAnchor.constraint(equalTo: leadingAnchor, constant: ChevronButton.leading),
      chevron.topAnchor.constraint(equalTo: topAnchor),
      more.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.SpaceHeader.moreTrailing),
      more.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
      iconBox.widthAnchor.constraint(equalToConstant: Metrics.SpaceHeader.iconWidth),
      iconBox.heightAnchor.constraint(equalToConstant: Metrics.SpaceHeader.iconSize),
      rowStart, rowEnd, titleRow.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
    ])
  }

  /// The strip and the room under it before the list.
  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: Metrics.SpaceHeader.height + Metrics.SpaceHeader.bottomGap)
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      effect = nil
    } else if effect == nil {
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  /// What the header shows, read where AppKit tracks it: the name, the icon
  /// and the More button's dimming.
  override func layout() {
    let name = space?.name ?? ""
    nameLabel.stringValue = name
    strip.setAccessibilityValue(name)
    icon.icon = space?.icon
    more.isWindowKey = model.isWindowKey
    super.layout()
  }

  /// What changes with an animation or takes the keyboard: the edit, the
  /// pinned section's collapse, and with them the chevron and More.
  private func followModel() {
    let space = space
    let itemCount = fixed?.itemCount ?? model.pinnedItems.count
    let isShown = space?.spaceID == model.shownSpaceID
    let edit = isShown ? model.spaceHeaderEdit : nil
    let collapsed = isShown ? model.isPinnedSectionCollapsed : false
    let acceptsDrops = actions != nil && isShown && model.showsPins
    ModelEffect.untracked { [weak self] in
      self?.show(
        space: space, itemCount: itemCount, isShown: isShown, edit: edit, collapsed: collapsed,
        acceptsDrops: acceptsDrops)
    }
  }

  private func show(
    space: (any ClairSpace)?, itemCount: Int, isShown: Bool, edit: SpaceHeaderEdit?, collapsed: Bool,
    acceptsDrops: Bool
  ) {
    let wasShown = self.isShown && hasShown
    let wasCollapsed = pinsCollapsed
    hasShown = true
    self.itemCount = itemCount
    self.isShown = isShown
    self.edit = edit
    // No chevron or hover pill without pinned tabs or folders, as in Arc.
    offersCollapse = PinsLogic.offersCollapse(pinCount: itemCount, collapsed: collapsed)
    pinsCollapsed = collapsed
    self.acceptsDrops = acceptsDrops
    showIcon(space: space, edit: edit)
    showField(edit == .renaming, name: space?.name ?? "")
    // The chevron turns with a collapse or expansion of the Space it shows,
    // and only then, as in Arc.
    chevron.setCollapsed(collapsed, animated: wasShown && isShown && collapsed != wasCollapsed && animates)
    hoverChanged()
  }

  private var animates: Bool { window != nil && !reducesMotion() }

  private func showIcon(space: (any ClairSpace)?, edit: SpaceHeaderEdit?) {
    iconBox.isHidden = !(edit == .icon || space?.icon != nil)
    icon.isHidden = iconBox.isHidden
    if let space {
      let spaceID = space.spaceID
      icon.onChange = { [weak actions] icon in actions?.setIcon(icon, forSpace: spaceID) }
    }
    // Arc shows a dashed square where the icon goes while the picker is open.
    iconFrame.isHidden = edit != .icon
    if edit == .icon { icon.beginPicking() } else { icon.cancelPicking() }
  }

  /// Shows the name's field, with "Done" where More is, or the name.
  private func showField(_ shows: Bool, name: String) {
    nameLabel.isHidden = shows
    strip.setAccessibilityElement(!shows)
    guard shows != (field != nil) else { return }
    NSLayoutConstraint.deactivate(editConstraints)
    editConstraints = []
    if shows {
      let field = SpaceNameField(text: name)
      field.onSubmit = { [weak self] name in self?.commit(name) }
      field.onCancel = { [weak actions] in actions?.endEditingSpaceHeader() }
      field.onTab = { [weak actions] in actions?.returnKeyboardToPage() }
      let done = TextButton(
        String(localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
        font: .systemFont(ofSize: 12, weight: .medium), identifier: "clair.spaceRenameDone")
      done.onClick = { [weak self, weak field] in self?.commit(field?.stringValue ?? "") }
      // The field takes the room up to Done, and is cut short before it.
      field.setContentHuggingPriority(.init(1), for: .horizontal)
      field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      done.setContentCompressionResistancePriority(.control, for: .horizontal)
      titleRow.addArrangedSubview(field)
      addSubview(constrained: done, positioned: .below, relativeTo: chevron)
      editConstraints = [
        done.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.SpaceHeader.trailing),
        done.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
        titleRow.trailingAnchor.constraint(equalTo: done.leadingAnchor, constant: -Metrics.SpaceHeader.nameGap),
      ]
      NSLayoutConstraint.activate(editConstraints)
      self.field = field
      self.done = done
    } else {
      if let field { titleRow.removeArrangedSubview(field) }
      field?.removeFromSuperview()
      done?.removeFromSuperview()
      field = nil
      done = nil
    }
  }

  /// Keeps `name`, unless it's empty, and ends the edit.
  private func commit(_ name: String) {
    if let space { actions?.renameSpace(space.spaceID, to: name) }
    actions?.endEditingSpaceHeader()
  }

  /// The header's menu (spaces spec, "Space header").
  private var menuItems: [MenuBuilder.Entry] {
    guard let space else { return [] }
    return Self.menuItems(for: space, model: model, actions: actions)
  }

  private func toggle() {
    actions?.togglePinnedSection()
  }

  // MARK: Hover

  /// The chevron and More come and go with the pointer, and the name slides
  /// aside for the chevron.
  private func hoverChanged() {
    let isHovered = strip.isHovered && actions != nil
    let showsChevron = offersCollapse && edit == nil && (isHovered || pinsCollapsed)
    let showsMore = isHovered && edit == nil && space != nil
    updateFills()
    if showsMore != self.showsMore {
      self.showsMore = showsMore
      fade(more, in: showsMore, duration: IconButton.hoverFade, timing: .easeOut)
      // Out of VoiceOver's way while it isn't showing; right-clicking the
      // header offers the same menu.
      more.setAccessibilityElement(showsMore)
    }
    let end = showsMore ? Metrics.SpaceHeader.trailingWithMore : Metrics.SpaceHeader.trailing
    rowEnd.constant = -(end + Metrics.SpaceHeader.nameGap)
    if showsChevron != self.showsChevron {
      self.showsChevron = showsChevron
      fade(chevron, in: showsChevron, duration: Self.chevronSlide, timing: .easeInEaseOut)
      // The name makes room for the chevron as it fades in.
      slideRow(to: showsChevron ? Metrics.SpaceHeader.chevronLeading : Metrics.SpaceHeader.leading)
    }
  }

  /// Moves the row's start, sliding the icon and the name there.
  private func slideRow(to start: CGFloat) {
    guard animates else {
      rowStart.constant = start
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.chevronSlide
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      context.allowsImplicitAnimation = true
      rowStart.constant = start
      layoutSubtreeIfNeeded()
    }
  }

  private func updateFills() {
    pill.isHidden = !(strip.isHovered && actions != nil && edit == nil && offersCollapse && !isDropTarget)
    band.isHidden = !isDropTarget
  }

  /// Fades `view` in or out, and hides it once it's out, unless it came back.
  /// The layer's opacity is animated, and the view's alpha left alone:
  /// AppKit's animator doesn't fade in a view it has just shown, and sets
  /// the layer's opacity again when its alpha changes.
  private func fade(_ view: NSView, in shows: Bool, duration: CFTimeInterval, timing: CAMediaTimingFunctionName) {
    let from = view.isHidden ? 0 : view.layer?.presentation()?.opacity ?? 1
    view.isHidden = false
    guard animates, let layer = view.layer else {
      view.layer?.removeAnimation(forKey: "fade")
      view.isHidden = !shows
      return
    }
    let animation = CABasicAnimation(keyPath: "opacity")
    animation.fromValue = from
    animation.toValue = shows ? 1 : 0
    animation.duration = duration
    animation.timingFunction = CAMediaTimingFunction(name: timing)
    // Out, it stays out until it's hidden.
    animation.fillMode = .forwards
    animation.isRemovedOnCompletion = shows
    layer.add(animation, forKey: "fade")
    guard !shows else { return }
    // Hidden once it's out, by the clock: a window out of sight may never
    // finish the animation (D10).
    let timer = Timer(timeInterval: duration, repeats: false) { [weak self, weak view] _ in
      MainActor.assumeIsolated {
        guard let self, let view else { return }
        let isShown = view === self.more ? self.showsMore : self.showsChevron
        guard !isShown else { return }
        view.isHidden = true
        view.layer?.removeAnimation(forKey: "fade")
      }
    }
    RunLoop.main.add(timer, forMode: .common)
  }

  // MARK: The mouse

  /// Below the strip, the room before the list, which moves the window.
  private func isInGap(_ event: NSEvent) -> Bool {
    convert(event.locationInWindow, from: nil).y >= Metrics.SpaceHeader.height
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The gap moves the window on the click that brings it forward, as the
  /// rest of the sidebar's empty room does; the header waits for the next.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    event.map(isInGap) ?? false
  }

  /// A press on the name, the icon or the room between is the header's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === titleRow || hit === iconBox || hit === nameLabel ? self : hit
  }

  override func mouseDown(with event: NSEvent) {
    isTracking = false
    if isInGap(event) {
      window?.performDrag(with: event)
    } else if event.modifierFlags.contains(.control) {
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    } else {
      // A click anywhere on the header collapses or expands the pinned
      // section, as in Arc.
      isTracking = actions != nil && edit == nil && offersCollapse
    }
  }

  override func mouseDragged(with event: NSEvent) {}

  override func mouseUp(with event: NSEvent) {
    guard isTracking else { return }
    isTracking = false
    let point = convert(event.locationInWindow, from: nil)
    if strip.frame.contains(point) { toggle() }
  }

  /// The header's menu, but not beside its name's field.
  override func menu(for event: NSEvent) -> NSMenu? {
    guard actions != nil, space != nil, edit == nil || isInGap(event) else { return nil }
    return MenuBuilder.menu(menuItems)
  }

  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  /// Focused, for VoiceOver, while the name's field has the keyboard.
  override func isAccessibilityFocused() -> Bool { field?.holdsKeyboard ?? false }

  // MARK: Drops (D7)

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragOperation(sender)
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragOperation(sender)
  }

  private func dragOperation(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard acceptsDrops, let item = SidebarDragItem(sender.draggingPasteboard), !item.holdsFolder,
      model.takesDrop(of: item)
    else {
      isDropTarget = false
      return []
    }
    isDropTarget = true
    // A move, which every sidebar drag allows, draws no badge.
    return sender.draggingSourceOperationMask.contains(.move) ? .move : .generic
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    isDropTarget = false
  }

  override func draggingEnded(_ sender: any NSDraggingInfo) {
    isDropTarget = false
  }

  /// Pinned last, as Pin Tab pins, whether the section is empty or collapsed.
  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    isDropTarget = false
    guard acceptsDrops, let item = SidebarDragItem(sender.draggingPasteboard), !item.holdsFolder,
      model.takesDrop(of: item)
    else { return false }
    actions?.drop(item, on: .pinned(itemCount))
    return true
  }

  /// The header's menu for `space`, which its More button and the sidebar's
  /// own menu offer too (add-tab-folders D10).
  static func menuItems(for space: any ClairSpace, model: BrowserWindowModel, actions: (any SpaceActions)?)
    -> [MenuBuilder.Entry]
  {
    SpacesLogic.headerMenu(spaceCount: model.spaces.spaces.count, hasIcon: space.icon != nil).map { item in
      guard let item else { return .separator }
      guard item.isEnabled else { return .disabled(item.title) }
      if item.command == .setProfile {
        return .submenu(item.title, profileItems(for: space, in: model.spaces, actions: actions))
      }
      return .action(item.title) { [weak actions] in
        switch item.command {
        case .changeIcon: actions?.beginChangingSpaceIcon()
        case .removeIcon: actions?.setIcon(nil, forSpace: space.spaceID)
        case .rename: actions?.beginRenamingSpace()
        case .setProfile: break
        case .newFolder: actions?.newFolder()
        case .manage: actions?.manageSpaces()
        case .delete: actions?.deleteSpace(space.spaceID)
        }
      }
    }
  }

  /// Set Profile's items for `space` (add-profiles D10).
  static func profileItems(for space: any ClairSpace, in spaces: SpacesModel, actions: (any SpaceActions)?)
    -> [MenuBuilder.Entry]
  {
    let spaceID = space.spaceID
    return SpacesLogic.profileMenu(spaces.profiles, checked: space.profileID).map { item in
      guard let item else { return .separator }
      switch item.command {
      case .profile(let profileID):
        let choose: () -> Void = { [weak actions] in actions?.setProfile(profileID, forSpace: spaceID) }
        return item.isChecked ? .checked(item.title, {}) : .action(item.title, choose)
      case .newProfile:
        return .action(item.title) { [weak actions] in actions?.newProfile(forSpace: spaceID) }
      }
    }
  }
}

/// The header's top 32 pt: what hovers, and what VoiceOver reads as the
/// Space's name.
final class SpaceHeaderStrip: ElementView {
  var onHover: ((Bool) -> Void)?
  /// The icon buttons keep their hover in a window that isn't key, and so
  /// does the header.
  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover?($0) }
  var isHovered: Bool { hover.isHovered }

  init() {
    super.init(.staticText, identifier: "clair.spaceName")
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
}

/// The chevron that collapses and expands the pinned section: pointing down,
/// or sideways while the section is collapsed.
private final class ChevronButton: IconButton {
  /// Where it sits in the header, and how wide it is.
  static let leading: CGFloat = 20
  static let width: CGFloat = 12
  private static let glyphSize: CGFloat = 12.5

  private let arrow = RotatingGlyphView(symbol: "chevron.down", size: ChevronButton.glyphSize, weight: .bold)
  private var isCollapsed = false

  init() {
    super.init(glyph: .view(arrow), size: NSSize(width: ChevronButton.width, height: Metrics.SpaceHeader.height))
    // Its frame is the header's height: no fill, so no corners to show.
    hasHoverBackground = false
    dimsWhenInactive = false
    setAccessibilityIdentifier("clair.pinnedChevron")
    updateHelp()
  }

  func setCollapsed(_ collapsed: Bool, animated: Bool) {
    guard collapsed != isCollapsed else { return }
    isCollapsed = collapsed
    arrow.setAngle(collapsed ? -.pi / 2 : 0, duration: animated ? SpaceHeaderView.chevronSlide : nil)
    updateHelp()
  }

  /// What the chevron does, as its tooltip and for VoiceOver.
  private func updateHelp() {
    help =
      isCollapsed
      ? String(
        localized: "Expand Pinned Tabs", bundle: #bundle,
        comment: "Tooltip of the chevron beside the Space's name in the sidebar while its pinned tabs are hidden.")
      : String(
        localized: "Collapse Pinned Tabs", bundle: #bundle,
        comment: "Tooltip of the chevron beside the Space's name in the sidebar while its pinned tabs show.")
  }
}

/// An SF Symbol in the secondary grey that turns about its middle: its shape
/// is turned, then drawn, so it stays as sharp at every angle. The turn
/// itself is animated in a layer of its own.
private final class RotatingGlyphView: NSView {
  private let image: NSImage?
  private let glyph = CALayer()
  private var angle: CGFloat = 0

  init(symbol: String, size: CGFloat, weight: NSFont.Weight) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(glyph)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Turns the glyph to `angle`, anticlockwise as it's seen when negative,
  /// over `duration` or at once.
  func setAngle(_ angle: CGFloat, duration: CFTimeInterval?) {
    let from = self.angle
    self.angle = angle
    guard let duration, window != nil else {
      redraw()
      return
    }
    // The drawing it starts from turns, frame by frame, and gives way to the
    // one it ends at: from one matrix to the other, it would shrink on the
    // way.
    let steps = 12
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in MainActor.assumeIsolated { self?.redraw() } }
    let animation = CAKeyframeAnimation(keyPath: "transform")
    animation.values = (0...steps).map { step in
      NSValue(caTransform3D: turn((angle - from) * CGFloat(step) / CGFloat(steps)))
    }
    animation.duration = duration
    animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    animation.fillMode = .forwards
    animation.isRemovedOnCompletion = false
    glyph.add(animation, forKey: "turn")
    CATransaction.commit()
  }

  /// The layer's turn by `angle` about its middle. In the view's flipped
  /// layers, Core Animation's angles run clockwise as they're seen.
  private func turn(_ angle: CGFloat) -> CATransform3D {
    CATransform3DMakeRotation(angle, 0, 0, 1)
  }

  override func layout() {
    super.layout()
    redraw()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    redraw()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    redraw()
  }

  /// Draws the glyph at its angle: in the middle, as `SymbolDrawing` places a
  /// symbol, turned.
  private func redraw() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    glyph.removeAnimation(forKey: "turn")
    glyph.transform = CATransform3DIdentity
    glyph.frame = bounds
    let scale = window?.backingScaleFactor ?? 2
    glyph.contentsScale = scale
    glyph.contents = drawing(scale: scale)
    CATransaction.commit()
  }

  /// The view's bitmap, with the glyph turned about its middle.
  private func drawing(scale: CGFloat) -> CGImage? {
    guard let image, bounds.width > 0, bounds.height > 0 else { return nil }
    let width = Int((bounds.width * scale).rounded(.up)), height = Int((bounds.height * scale).rounded(.up))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    // Down from the top, as the view runs.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    let frame = SymbolDrawing.rect(of: image, centredIn: bounds, scale: scale)
    let previous = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      context.translateBy(x: frame.midX, y: frame.midY)
      context.rotate(by: angle)
      let rect = CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height)
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      NSColor.secondaryLabelColor.setFill()
      rect.insetBy(dx: -frame.width, dy: -frame.height).fill(using: .sourceIn)
      context.endTransparencyLayer()
    }
    NSGraphicsContext.current = previous
    return context.makeImage()
  }
}

/// The Space's name as a field. It takes the keyboard itself once it's in
/// the window, as a row's rename field does. Return keeps the name, Esc
/// doesn't, and the field stays open while the keyboard is elsewhere.
private final class SpaceNameField: FocusingField, NSTextFieldDelegate {
  var onSubmit: (String) -> Void = { _ in }
  var onCancel: () -> Void = {}
  /// Tab has moved the keyboard on, with the field still open.
  var onTab: () -> Void = {}

  init(text: String) {
    super.init(frame: .zero)
    stringValue = text
    isBordered = false
    drawsBackground = false
    focusRingType = .none
    font = Metrics.SpaceHeader.nameFont
    placeholderString = String(
      localized: "Space name", bundle: #bundle,
      comment: "Placeholder of the field that renames a Space, at the top of the sidebar, while it's empty.")
    lineBreakMode = .byTruncatingTail
    cell?.usesSingleLineMode = true
    delegate = self
    setAccessibilityIdentifier("clair.spaceNameField")
    onWindow = { [weak self] in
      guard let self, let window = self.window, window.makeFirstResponder(self) else { return }
      self.currentEditor()?.selectAll(nil)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)):
      onSubmit(textView.string)
      return true
    case #selector(NSResponder.cancelOperation(_:)):
      onCancel()
      return true
    case #selector(NSResponder.insertTab(_:)):
      // The keyboard goes on to the window's first control, and the field
      // stays open. With none, which is how the window is, it goes to the
      // page (migrate-window-to-appkit D19).
      guard let window else { return false }
      window.makeFirstResponder(nil)
      window.selectNextKeyView(nil)
      onTab()
      return true
    default:
      return false
    }
  }
}

/// A borderless text button, AppKit's own: the text in the secondary grey,
/// darker while pressed, at the text's own size, acting on the click that
/// brings its window forward.
final class TextButton: NSButton {
  var onClick: () -> Void = {}

  init(_ title: String, font: NSFont, identifier: String) {
    super.init(frame: .zero)
    self.title = title
    self.font = font
    isBordered = false
    target = self
    action = #selector(clicked)
    setAccessibilityIdentifier(identifier)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// The text's own size, in whole pixels, without a bezel's room.
  override var intrinsicContentSize: NSSize {
    let size = attributedTitle.size()
    let scale = window?.backingScaleFactor ?? 2
    return NSSize(width: (size.width * scale).rounded(.up) / scale, height: (size.height * scale).rounded(.up) / scale)
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func accessibilityLabel() -> String? { title }
  override func accessibilityTitle() -> String? { nil }

  /// The button's own frame: a control's default is a point larger each side.
  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  @objc private func clicked() { onClick() }
}
