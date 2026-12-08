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

/// The current Space's icon and name above the tab list, as in Arc
/// (migrate-sidebar-to-appkit D18): the icon 26 pt across from 16 pt in, then
/// the name, or the name alone. Under the pointer, while the Space has pinned
/// tabs or folders, a pill shows, the name slides aside for the chevron, and
/// a click anywhere on it collapses or expands the pinned section; the More
/// button opens its menu, as a right-click does. Rename Space… turns the name
/// into a field, with "Done" where the More button is. A row or tile dropped
/// on it is pinned last, under Arc's band (D7).
final class SpaceHeaderView: ElementView {
  /// Arc's, recorded at 60 fps: the pill shows and goes at once, while the
  /// name slides aside, and back, in about 85 ms as the chevron fades. The
  /// chevron turns as fast when the pinned section collapses or expands.
  static let chevronSlide: CFTimeInterval = 0.085

  private let model: BrowserWindowModel
  /// The Space sliding out and its pinned items, or nil for the window's.
  private let fixed: (space: (any ClairSpace)?, itemCount: Int)?
  /// The Space it shows: the window's, or the one sliding out.
  private var space: (any ClairSpace)?
  /// How many pinned items the Space has, pinned tabs and folders.
  private var itemCount = 0
  /// Nil while the header slides out, when it takes no clicks or drops.
  private weak var actions: (any SidebarActions)?

  private let pill = PillView()
  private let band = PillView()
  private let strip = SpaceHeaderStrip()
  private let icon = IconPickerView()
  private let iconFrame = DashedSquareView(cornerRadius: 6, dash: 3, gap: 2)
  private let nameLabel = TextLabel(font: Metrics.SpaceHeader.nameFont, color: .secondaryLabelColor)
  private let chevron = ChevronButton()
  private let more = IconMenuButtonView(
    glyph: .symbol("ellipsis", size: Metrics.SpaceHeader.moreGlyphSize, weight: .bold),
    size: NSSize(width: Metrics.SpaceHeader.moreSize, height: Metrics.SpaceHeader.moreSize))
  private var field: SpaceNameField?
  private var done: TextButton?
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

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
  /// Whether a press on the header may collapse or expand on release.
  private var isTracking = false

  /// The window's header, or with `fixed`, that of the Space sliding out.
  init(model: BrowserWindowModel, fixed: (space: (any ClairSpace)?, itemCount: Int)?, actions: (any SidebarActions)?) {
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
    iconFrame.isHidden = true
    nameLabel.setAccessibilityElement(false)
    strip.addSubview(nameLabel)
    chevron.isHidden = true
    chevron.onClick = { [weak self] in self?.toggle() }
    more.help = String(
      localized: "More", bundle: #bundle,
      comment: "Tooltip of the … button beside the Space's name in the sidebar, which opens the Space's menu.")
    more.setAccessibilityIdentifier("clair.spaceMore")
    more.makeMenu = { [weak self] in self.map { MenuBuilder.menu($0.menuItems) } }
    more.isHidden = true
    // Back to front, which is also the order VoiceOver reads them in.
    for view in [band, pill, icon, iconFrame, strip, chevron, more] { addSubview(view) }
    if actions != nil { registerForDraggedTypes([SidebarDragItem.pasteboardType]) }
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  /// Reads what it shows from the model.
  private func update() {
    space = fixed.map(\.space) ?? model.shownSpace
    itemCount = fixed?.itemCount ?? model.pinnedItems.count
    let isShown = space?.spaceID == model.shownSpaceID
    let edit = isShown ? model.spaceHeaderEdit : nil
    let collapsed = isShown ? model.isPinnedSectionCollapsed : false
    // No chevron or hover pill without pinned tabs or folders, as in Arc.
    let offersCollapse = PinsLogic.offersCollapse(pinCount: itemCount, collapsed: collapsed)
    let wasShown = self.isShown
    let wasCollapsed = pinsCollapsed
    self.isShown = isShown
    self.edit = edit
    self.offersCollapse = offersCollapse
    pinsCollapsed = collapsed
    acceptsDrops = actions != nil && isShown && model.showsPins
    more.isWindowKey = model.isWindowKey
    let name = space?.name ?? ""
    nameLabel.stringValue = name
    strip.setAccessibilityValue(name)
    showIcon(edit: edit)
    showField(edit == .renaming)
    // The chevron turns with a collapse or expansion of the Space it shows,
    // and only then, as in Arc.
    chevron.setCollapsed(collapsed, animated: wasShown && isShown && collapsed != wasCollapsed && animates)
    hoverChanged()
  }

  private var animates: Bool { window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private func showIcon(edit: SpaceHeaderEdit?) {
    let shows = edit == .icon || space?.icon != nil
    icon.isHidden = !shows
    icon.icon = space?.icon
    if let space {
      let spaceID = space.spaceID
      icon.onChange = { [weak actions] icon in actions?.setIcon(icon, forSpace: spaceID) }
    }
    // Arc shows a dashed square where the icon goes while the picker is open.
    iconFrame.isHidden = edit != .icon
    if edit == .icon { icon.beginPicking() } else { icon.cancelPicking() }
  }

  /// Shows the name's field, with "Done", or the name.
  private func showField(_ shows: Bool) {
    nameLabel.isHidden = shows
    strip.setAccessibilityElement(!shows)
    guard shows != (field != nil) else { return }
    if shows {
      let field = SpaceNameField(text: space?.name ?? "")
      field.onSubmit = { [weak self] name in self?.commit(name) }
      field.onCancel = { [weak actions] in actions?.endEditingSpaceHeader() }
      field.onTab = { [weak actions] in actions?.returnKeyboardToPage() }
      let done = TextButton(
        String(localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
        font: .systemFont(ofSize: 12, weight: .medium), identifier: "clair.spaceRenameDone")
      done.onClick = { [weak self, weak field] in self?.commit(field?.stringValue ?? "") }
      addSubview(field, positioned: .below, relativeTo: chevron)
      addSubview(done, positioned: .below, relativeTo: chevron)
      self.field = field
      self.done = done
    } else {
      field?.removeFromSuperview()
      done?.removeFromSuperview()
      field = nil
      done = nil
    }
    needsLayout = true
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

  private func hoverChanged() {
    let isHovered = strip.isHovered && actions != nil
    let showsChevron = offersCollapse && edit == nil && (isHovered || pinsCollapsed)
    let showsMore = isHovered && edit == nil && space != nil
    updateFills()
    if showsMore != self.showsMore {
      self.showsMore = showsMore
      fade(more, in: showsMore, duration: IconButtonView.hoverFade, timing: .easeOut)
      // Out of VoiceOver's way while it isn't showing; right-clicking the
      // header offers the same menu.
      more.setAccessibilityElement(showsMore)
    }
    if showsChevron != self.showsChevron {
      self.showsChevron = showsChevron
      fade(chevron, in: showsChevron, duration: Self.chevronSlide, timing: .easeInEaseOut)
      // The name makes room for the chevron as it fades in.
      place(slidingOver: Self.chevronSlide)
    } else {
      needsLayout = true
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
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self, weak view] in
      MainActor.assumeIsolated {
        guard let self, let view, !shows else { return }
        let isShown = view === self.more ? self.showsMore : self.showsChevron
        guard !isShown else { return }
        view.isHidden = true
        view.layer?.removeAnimation(forKey: "fade")
      }
    }
    layer.add(animation, forKey: "fade")
    CATransaction.commit()
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    place(slidingOver: nil)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// Places what the header shows; with a duration, the name and icon slide
  /// to their places.
  private func place(slidingOver duration: CFTimeInterval?) {
    let height = Metrics.SpaceHeader.height
    let width = bounds.width
    band.frame = bounds
    pill.frame = NSRect(x: Metrics.Row.inset, y: 0, width: max(0, width - 2 * Metrics.Row.inset), height: height)
    strip.frame = NSRect(x: 0, y: 0, width: width, height: height)
    chevron.frame = NSRect(x: ChevronButton.leading, y: 0, width: ChevronButton.width, height: height)
    let moreSize = Metrics.SpaceHeader.moreSize
    more.frame = NSRect(
      x: width - Metrics.SpaceHeader.moreTrailing - moreSize, y: (height - moreSize) / 2, width: moreSize,
      height: moreSize)
    var x = showsChevron ? Metrics.SpaceHeader.chevronLeading : Metrics.SpaceHeader.leading
    let end = width - (showsMore ? Metrics.SpaceHeader.trailingWithMore : Metrics.SpaceHeader.trailing)
    let gap = Metrics.SpaceHeader.nameGap
    var slides: [(NSView, NSPoint)] = []
    if !icon.isHidden {
      let size = Metrics.SpaceHeader.iconSize
      icon.setFrameSize(NSSize(width: size, height: size))
      iconFrame.setFrameSize(icon.frame.size)
      let origin = NSPoint(x: x, y: (height - size) / 2)
      slides += [(icon, origin), (iconFrame, origin)]
      x += size + gap
    }
    if let field, let done {
      let size = done.intrinsicContentSize
      done.frame = NSRect(x: end - size.width, y: pixel((height - size.height) / 2), width: size.width, height: size.height)
      let fieldHeight = field.intrinsicContentSize.height
      let alignment = field.alignmentRect(forFrame: NSRect(x: 0, y: 0, width: 100, height: fieldHeight))
      let rect = NSRect(
        x: x, y: pixel((height - alignment.height) / 2), width: max(0, done.frame.minX - gap - x),
        height: alignment.height)
      let frame = field.frame(forAlignmentRect: rect)
      field.setFrameSize(frame.size)
      slides.append((field, frame.origin))
    } else {
      // The name and the room after it, as SwiftUI's stack shares it out.
      let size = nameLabel.intrinsicContentSize
      nameLabel.setFrameSize(NSSize(width: max(0, min(size.width, end - gap - x)), height: size.height))
      slides.append((nameLabel, NSPoint(x: pixel(x), y: pixel((height - size.height) / 2))))
    }
    guard let duration, animates else {
      for (view, origin) in slides { view.setFrameOrigin(origin) }
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      for (view, origin) in slides { view.animator().setFrameOrigin(origin) }
    }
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

  /// While the name's field has the keyboard, as SwiftUI's header said.
  override func isAccessibilityFocused() -> Bool { field?.holdsKeyboard ?? false }

  // MARK: Drops (D7)

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragOperation(sender)
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragOperation(sender)
  }

  private func dragOperation(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard acceptsDrops, SidebarDragItem(sender.draggingPasteboard) != nil else {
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
    guard acceptsDrops, let item = SidebarDragItem(sender.draggingPasteboard) else { return false }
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
private final class SpaceHeaderStrip: ElementView {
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
private final class ChevronButton: IconButtonView {
  /// Where it sits in the header, and how wide it is.
  static let leading: CGFloat = 20
  static let width: CGFloat = 12
  private static let glyphSize: CGFloat = 12.5

  private let arrow = RotatingGlyphView(symbol: "chevron.down", size: ChevronButton.glyphSize, weight: .bold)
  private var isCollapsed = false

  init() {
    super.init(glyph: .view(arrow), size: NSSize(width: ChevronButton.width, height: Metrics.SpaceHeader.height))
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

/// An SF Symbol in the secondary grey that turns about its middle, as
/// SwiftUI's `rotationEffect` turns an image: its shape is turned, then
/// drawn. The turn itself is animated in a layer of its own.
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
  /// as SwiftUI's angles, over `duration` or at once.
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
  /// layers, Core Animation's angles run as SwiftUI's: clockwise as they're
  /// seen.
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

  /// Draws the glyph at its angle: where `SymbolView` would place it, turned.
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
    let frame = SymbolView.frame(of: image, in: bounds, scale: scale)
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
      // The keyboard goes on to the window's first control, as from
      // SwiftUI's field, and the field stays open. With none, which is how
      // the window is, it goes to the page (migrate-window-to-appkit D19).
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

/// A borderless text button, as SwiftUI's on macOS, which is AppKit's: the
/// text in the secondary grey, darker while pressed, at the text's own size,
/// acting on the click that brings its window forward.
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

  /// The text's own size, in whole pixels, as SwiftUI sizes the button.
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
