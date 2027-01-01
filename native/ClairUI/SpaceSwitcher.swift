// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The footer's Space switcher: one item per Space, in order, the Space's
/// icon or a dot, the current one darker. Absent with one Space. Clicking an
/// item shows its Space; dragging one along the strip moves it there, the
/// items it passes making room for it, and Esc during the drag puts every
/// item back (spaces spec, "Reordering Spaces"). Resting the pointer on one
/// shows its tooltip above it: the Space's name, its profile and its
/// shortcut.
///
/// A row of its items, which touch: each as wide as the others, 34 pt where
/// the footer has room, narrowing down to 8 pt each before anything else in
/// the footer gives way, so eight Spaces fit beside the buttons in the
/// narrowest sidebar. The New Space form's dot after them is always 34 pt.
///
/// The items change with the room: once they would be narrower
/// than 22 pt, the strip turns compact. Every item but one is then a 4 pt
/// dot, its icon too, and the wide one keeps 22 pt, its icon or its 8 pt
/// dot, while the others narrow further. The wide item is the one under the
/// pointer, or else the current Space's.
///
/// The row is the document of a scroll view without scrollers, as wide as
/// the switcher while the Spaces fit: more than fit at their narrowest make
/// it wider, and it scrolls sideways in the switcher's room. A change of the
/// current Space scrolls its item into view.
///
/// Unless Reduce Motion is on, the pointer's coming and going is animated:
/// an item's look in a whole strip, and in a compact one the strip's layout
/// too, as the wide item changes. A change of the current Space fades the
/// items of a whole strip, and shows at once in a compact one. Nothing
/// animates as the strip is resized.
final class SpaceSwitcherView: ElementView {
  static let itemWidth: CGFloat = 34
  static let itemHeight: CGFloat = 32
  /// Items narrow down to this as Spaces are added: a wide item and seven of
  /// these fit in the room the narrowest sidebar's footer leaves between its
  /// buttons. Past it, the strip scrolls.
  static let minimumItemWidth: CGFloat = 8
  static let dotSize: CGFloat = 8
  /// The icon's font size. An emoji is drawn about a quarter larger than
  /// its font size, so 12.5 pt gives icons 15 pt across, as measured
  /// with the recordings' own emoji
  /// (docs/reference/arc-spaces-and-profiles.md).
  static let iconFontSize: CGFloat = 12.5
  /// Items narrower than this make the strip compact: one item
  /// stays `wideItemWidth` wide, and the others show a smaller dot.
  static let compactItemWidth: CGFloat = 22
  /// What the wide item of a compact strip keeps.
  static let wideItemWidth: CGFloat = 22
  static let compactDotSize: CGFloat = 4
  /// How a change of the strip or its items is animated.
  struct Motion {
    var duration: TimeInterval
    let timing: CAMediaTimingFunction
  }
  /// A change of the current Space in a whole strip, and the items that make
  /// room for a dragged one or go back. Tests slow it, and the next.
  static var motion = Motion(duration: 0.18, timing: CAMediaTimingFunction(name: .easeOut))
  /// The wide item of a compact strip following the pointer.
  static var wideMotion = Motion(duration: 0.2, timing: CAMediaTimingFunction(name: .easeOut))
  /// An item of a whole strip, its icon and its fill, as the pointer comes
  /// and as it leaves.
  static let hoverMotion = Motion(duration: 0.25, timing: CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1))
  /// The items' tooltips change at once from one to the next.
  static let tooltipGroup = "clair.spaceSwitcher"

  /// Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private weak var actions: (any SpaceActions)?
  /// Where the items' tooltips show: the app's, but in tests.
  private let tooltips: TooltipCenter
  private var items: [SpacesLogic.SwitcherItem] = []
  private var views: [SpaceSwitcherItemView] = []
  private let scroll = SwitcherScrollView()
  private let strip = SwitcherStripView()
  /// Every item's width: as wide as each other, as wide as the room lets
  /// them be up to their own 34 pt.
  private let itemGuide = NSLayoutGuide()
  /// The dot for the Space the New Space form makes, after the items.
  private let newSpaceDot = SpaceSwitcherItemView(item: nil)
  /// The item being dragged.
  private var dragged: SpaceID?
  /// The item a drop has just moved, and where its drawing was let go, in
  /// the strip: until the Spaces' new order is laid out, the items stay
  /// drawn where the drag left them.
  private var landing: (spaceID: SpaceID, drawnMinX: CGFloat)?
  /// The new order has arrived, and the strip's next layout places it.
  private var landingIsDue = false
  /// The item under the pointer.
  private var hoveredID: SpaceID?
  /// The item that is the wide one in a compact strip: the hovered one, or
  /// else the current Space's, as of the last time it settled.
  private var wideID: SpaceID?
  /// Between a press on an item and its release, the wide item stays.
  private var isPressing = false
  /// Whether the items would be narrower than `compactItemWidth`, as of the
  /// last layout.
  private(set) var isCompact = false
  /// The wide item is to be worked out again, a turn later.
  private var settleScheduled = false
  /// The settling to come also scrolls the current Space's item into view.
  private var settleReveals = false
  /// The strip is being laid out by `slide`, which scrolls by itself.
  private var isSliding = false
  /// The switcher's width as last laid out: another one is a resize.
  private var laidOutWidth: CGFloat = 0

  var isWindowKey = true

  /// The strip's clip view and its document, which is wider when it scrolls.
  var clipView: NSClipView { scroll.contentView }
  var documentView: NSView { strip }

  init(actions: (any SpaceActions)?, tooltips: TooltipCenter = .shared) {
    self.actions = actions
    self.tooltips = tooltips
    super.init(.group, identifier: "clair.spaceSwitcher")
    strip.orientation = .horizontal
    strip.alignment = .centerY
    strip.spacing = 0
    strip.detachesHiddenViews = true
    // As wide as its items, which the footer's room doesn't stretch.
    strip.distribution = .fill
    strip.setHuggingPriority(.control, for: .horizontal)
    strip.translatesAutoresizingMaskIntoConstraints = false
    strip.onLayout = { [weak self] in self?.stripWasLaidOut() }
    newSpaceDot.isHidden = true
    // The dot doesn't narrow.
    newSpaceDot.setContentCompressionResistancePriority(.control, for: .horizontal)
    strip.addArrangedSubview(newSpaceDot)
    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.hasHorizontalScroller = false
    scroll.hasVerticalScroller = false
    scroll.verticalScrollElasticity = .none
    scroll.usesPredominantAxisScrolling = true
    scroll.automaticallyAdjustsContentInsets = false
    scroll.contentView.drawsBackground = false
    scroll.documentView = strip
    // VoiceOver finds the items in the switcher, as before it scrolled.
    scroll.setAccessibilityElement(false)
    addSubview(constrained: scroll)
    addLayoutGuide(itemGuide)
    // The switcher is as wide as its strip while the footer has the room,
    // and the items narrow before the strip grows past it: above the items'
    // own narrowing and the wide item's nearness to the others, below the
    // sidebar's width.
    let hug = widthAnchor.constraint(equalTo: strip.widthAnchor)
    hug.priority = .sidebarWidth - 30
    let clip = scroll.contentView
    NSLayoutConstraint.activate([
      scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
      scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
      // The document, from the clip view's start, as tall as the switcher
      // and never narrower: only past its items' narrowest is it wider.
      strip.leadingAnchor.constraint(equalTo: clip.leadingAnchor), strip.topAnchor.constraint(equalTo: clip.topAnchor),
      strip.heightAnchor.constraint(equalTo: heightAnchor),
      strip.widthAnchor.constraint(greaterThanOrEqualTo: widthAnchor), hug,
      itemGuide.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumItemWidth),
      itemGuide.widthAnchor.constraint(lessThanOrEqualToConstant: Self.itemWidth),
    ])
    setContentHuggingPriority(.required, for: .vertical)
    setContentCompressionResistancePriority(.required, for: .vertical)
    clip.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(stripScrolled), name: NSView.boundsDidChangeNotification, object: clip)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// As tall as an item, as wide as its strip or its room.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.itemHeight) }

  /// Shows `items`, and the New Space form's dot after them.
  func show(_ items: [SpacesLogic.SwitcherItem], newSpaceDot shows: Bool) {
    let oldCurrent = currentID
    let hadItems = !views.isEmpty
    // The strip's layout says whether it's compact, and which item is wide.
    let reordered = items.map(\.spaceID) != self.items.map(\.spaceID)
    if reordered || shows == newSpaceDot.isHidden { needsLayout = true }
    if reordered, landing != nil { landingIsDue = true }
    self.items = items
    // Each Space keeps its view, so a press on it survives an update.
    var reused: [SpaceID: SpaceSwitcherItemView] = [:]
    for view in views { if let id = view.item?.spaceID { reused[id] = view } }
    views = items.map { item in
      let view = reused.removeValue(forKey: item.spaceID) ?? makeItemView(item)
      view.item = item
      return view
    }
    for view in reused.values {
      strip.removeArrangedSubview(view)
      view.removeFromSuperview()
    }
    // In order, the dot last, and only when the order changes: a view taken
    // out of its window loses the press it tracks, and arranging a view
    // again keeps it in its window.
    let order = views + [newSpaceDot]
    if strip.arrangedSubviews != order {
      for (index, view) in order.enumerated() where strip.arrangedSubviews.firstIndex(of: view) != index {
        if view.superview === strip { strip.removeArrangedSubview(view) }
        strip.insertArrangedSubview(view, at: index)
      }
    }
    // VoiceOver reads the items in the subviews' order, which arranging
    // doesn't change: the dot, the first view added, would come first.
    if strip.subviews != order { strip.orderSubviews(order) }
    // Each item as wide as the others, once it's in the strip; the wide one
    // of a compact strip no narrower than its own least.
    for view in views { view.matchWidth(of: itemGuide) }
    newSpaceDot.isHidden = !shows
    if dragged.map({ id in !items.contains { $0.spaceID == id } }) ?? false { endDrag() }
    if let hoveredID, !items.contains(where: { $0.spaceID == hoveredID }) { self.hoveredID = nil }
    let hasWide = wideID.map { id in items.contains { $0.spaceID == id } } ?? true
    if !hasWide || (currentID != oldCurrent && !isPressing) {
      // The strip's next layout shows it, at once.
      wideID = wantedWideID
      needsLayout = true
    }
    // Where the wide item stays the one under the pointer, nothing lays the
    // strip out again, and a current Space out of sight would stay there: a
    // turn later, outside this pass.
    if currentID != oldCurrent, hadItems {
      settleReveals = true
      scheduleSettle()
    }
  }

  private func makeItemView(_ item: SpacesLogic.SwitcherItem) -> SpaceSwitcherItemView {
    let view = SpaceSwitcherItemView(item: item)
    view.tooltips = tooltips
    // Narrower before anything else in the footer gives way, and before the
    // strip grows past the switcher and the sidebar's chosen width; above
    // what centres the footer's middle, which would otherwise tie with it.
    view.setContentCompressionResistancePriority(.sidebarWidth - 100, for: .horizontal)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.animates = { [weak self] in self?.animates ?? false }
    view.onClick = { [weak self, weak view] in
      guard let self, let id = view?.item?.spaceID else { return }
      self.actions?.showSpace(id)
    }
    view.onDrag = { [weak self, weak view] translation in
      guard let id = view?.item?.spaceID else { return }
      self?.drag(id, by: translation)
    }
    view.onDrop = { [weak self, weak view] translation in
      guard let id = view?.item?.spaceID else { return }
      self?.drop(id, at: translation)
    }
    view.onCancel = { [weak self] in self?.endDrag() }
    view.onHover = { [weak self, weak view] isHovered in
      guard let self, let id = view?.item?.spaceID else { return }
      if isHovered {
        self.hoveredID = id
      } else if self.hoveredID == id {
        self.hoveredID = nil
      }
      self.scheduleSettle()
    }
    view.onPress = { [weak self] isPressing in
      guard let self else { return }
      self.isPressing = isPressing
      if !isPressing { self.scheduleSettle() }
    }
    return view
  }

  /// Whether items sharing a strip `width` wide, the New Space form's dot
  /// left out, would be narrower than `compactItemWidth`: from the strip's
  /// room, not from an item's frame, which Auto Layout rounds to the
  /// backing's pixels, a whole point on a 1x display, where 21.7 pt items
  /// would come out 22. Items of exactly 22 pt are whole.
  static func isCompact(stripWidth width: CGFloat, items count: Int) -> Bool {
    guard count > 0, width > 0 else { return false }
    return width / CGFloat(count) < compactItemWidth - 0.001
  }

  /// Works out whether the strip is compact from the switcher's room, which
  /// is its strip's width while the Spaces fit and less when they don't, and
  /// tells the items before they're laid out, without an animation: which
  /// one is wide changes their constraints.
  override func layout() {
    let dot = newSpaceDot.isHidden ? 0 : Self.itemWidth
    isCompact = Self.isCompact(stripWidth: bounds.width - dot, items: views.count)
    applyWide(animated: false)
    super.layout()
    // A resize keeps the current Space's item in view, also when the strip,
    // wider than its room, keeps its own layout.
    if bounds.width != laidOutWidth {
      laidOutWidth = bounds.width
      stripWasLaidOut()
    }
  }

  /// The items' centres along the strip, as laid out: the wide one is wider
  /// than the others in a compact strip, so they aren't evenly apart.
  private var centers: [CGFloat] { views.map(\.frame.midX) }

  // MARK: The wide item

  private var currentID: SpaceID? { items.first(where: \.isCurrent)?.spaceID }

  /// The item under the pointer, or else the current Space's.
  private var wantedWideID: SpaceID? { hoveredID ?? currentID }

  /// Whether a change animates: in a window that shows, without Reduce
  /// Motion.
  private var animates: Bool { window?.isVisible == true && !reducesMotion() }

  private func applyWide(animated: Bool) {
    for view in views {
      view.set(isInCompactStrip: isCompact, isWide: isCompact && view.item?.spaceID == wideID, animated: animated)
    }
  }

  /// Works the wide item out again a turn later, once: the pointer leaves
  /// one item before it enters the next, and the two are one change.
  private func scheduleSettle() {
    guard !settleScheduled else { return }
    settleScheduled = true
    RunLoop.main.perform(inModes: [.common]) { [weak self] in
      MainActor.assumeIsolated { self?.settle() }
    }
  }

  private func settle() {
    settleScheduled = false
    let reveals = settleReveals
    settleReveals = false
    // The wide item stays while a press or a drag lasts.
    guard !isPressing else { return }
    if reveals {
      layoutSubtreeIfNeeded()
      reveal()
    }
    let wanted = wantedWideID
    guard wanted != wideID else { return }
    wideID = wanted
    slide()
  }

  /// Lays the strip out with a new wide item, the items sliding to their
  /// places unless nothing animates. Never from a layout pass.
  private func slide() {
    isSliding = true
    defer { isSliding = false }
    guard animates else {
      applyWide(animated: false)
      layoutSubtreeIfNeeded()
      return
    }
    for view in views { view.animatesLayout = true }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.wideMotion.duration
      context.timingFunction = Self.wideMotion.timing
      context.allowsImplicitAnimation = true
      applyWide(animated: true)
      layoutSubtreeIfNeeded()
    }
    for view in views { view.animatesLayout = false }
  }

  // MARK: Scrolling

  /// The strip has its items' new frames, or the switcher a new width: after
  /// a resize or a change of the Spaces, the current Space's item stays in
  /// view.
  private func stripWasLaidOut() {
    if landingIsDue { land() }
    guard !isSliding else { return }
    reveal()
  }

  /// Scrolls just far enough to show the current Space's item whole, or the
  /// New Space form's dot while it shows.
  private func reveal() {
    let target = newSpaceDot.isHidden ? views.first { $0.item?.isCurrent == true } : newSpaceDot
    guard let target else { return }
    let clip = scroll.contentView
    let visible = clip.bounds
    var x = visible.minX
    if target.frame.minX < x { x = target.frame.minX }
    if target.frame.maxX > x + visible.width { x = target.frame.maxX - visible.width }
    x = min(max(x, 0), max(0, strip.frame.width - visible.width))
    guard abs(x - visible.minX) > 0.01 else { return }
    clip.setBoundsOrigin(NSPoint(x: x, y: visible.minY))
  }

  /// The items moved under the pointer.
  @objc private func stripScrolled() {
    for view in views { view.pointerMayHaveMoved() }
  }

  // MARK: The reorder drag

  /// The item follows the pointer along the strip, no further than its first
  /// and last place, above the others, and the items it has passed slide toward the place it left, so the gap
  /// shows where it would land. With more Spaces than fit, it works only
  /// among the items in sight: it doesn't scroll the strip.
  private func drag(_ spaceID: SpaceID, by translation: CGFloat) {
    landing = nil
    landingIsDue = false
    let translation = withinStrip(translation, for: spaceID)
    let offsets = roomOffsets(for: spaceID, at: translation)
    // Above the others while it moves. Its layer goes up and its drawing
    // moves, not the view: a view taken out of its window, even for a
    // moment, loses the press, and the strip places its views. The others'
    // drawings move the same way, for the same reason.
    for (index, view) in views.enumerated() {
      let isDragged = view.item?.spaceID == spaceID
      view.layer?.zPosition = isDragged ? 1 : 0
      if isDragged {
        view.setDragOffset(translation, animated: false)
      } else {
        view.setDragOffset(offsets.indices.contains(index) ? offsets[index] : 0, animated: animates)
      }
    }
    dragged = spaceID
  }

  /// `translation`, or as much of it as leaves the item inside the strip of
  /// items, whichever way it's laid out.
  private func withinStrip(_ translation: CGFloat, for spaceID: SpaceID) -> CGFloat {
    guard let item = views.first(where: { $0.item?.spaceID == spaceID })?.frame else { return translation }
    let strip = views.reduce(item) { $0.union($1.frame) }
    return min(max(translation, strip.minX - item.minX), strip.maxX - item.maxX)
  }

  /// Where the Space would land if dropped `translation` along the strip,
  /// from the items' centres as laid out, and where it is now.
  private func slots(for spaceID: SpaceID, at translation: CGFloat) -> (from: Int, to: Int)? {
    guard let from = views.firstIndex(where: { $0.item?.spaceID == spaceID }) else { return nil }
    return (from, SpacesLogic.dragTarget(from: from, translation: translation, centers: centers))
  }

  /// How far each item's drawing moves to make room for the dragged one.
  private func roomOffsets(for spaceID: SpaceID, at translation: CGFloat) -> [CGFloat] {
    guard let (from, to) = slots(for: spaceID, at: translation) else { return [] }
    return SpacesLogic.dragOffsets(from: from, to: to, widths: views.map(\.frame.width), centers: centers)
  }

  /// Moves the Space to the slot it's dropped on (`SpacesLogic.dragTarget`),
  /// from the items' centres. The items stay drawn where the drag left them
  /// until the new order is laid out, when the dropped item settles into the
  /// gap and nothing else moves.
  private func drop(_ spaceID: SpaceID, at translation: CGFloat) {
    // The order and the pitch from the same layout: an update may have
    // changed the Spaces since the last one.
    layoutSubtreeIfNeeded()
    let order = items.map(\.spaceID)
    let translation = withinStrip(translation, for: spaceID)
    guard let (from, to) = slots(for: spaceID, at: translation), order.count == views.count, to != from else {
      endDrag()
      return
    }
    // As the last drag step left them, should the release come from
    // somewhere else.
    drag(spaceID, by: translation)
    dragged = nil
    landing = (spaceID, views[from].frame.minX + translation)
    SidebarDragItem.endDrag()
    actions?.moveSpace(spaceID, to: to)
    // A move that changes nothing lays nothing out: the items go back.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
      guard let self, self.landing?.spaceID == spaceID, !self.landingIsDue else { return }
      self.putBack()
    }
  }

  /// The strip has the new order's frames: each item that made room is now
  /// laid out where it was drawn, so its offset goes without a move, and the
  /// dropped item slides from where it was let go into its place.
  private func land() {
    landingIsDue = false
    guard let landing else { return }
    self.landing = nil
    for view in views {
      view.layer?.zPosition = 0
      if view.item?.spaceID == landing.spaceID {
        view.setDragOffset(landing.drawnMinX - view.frame.minX, animated: false)
        view.setDragOffset(0, animated: animates)
      } else {
        // An item whose slide was still under way is drawn short of where
        // it was going: it keeps that place on the screen, and finishes
        // from there.
        let behind = view.shownDragOffset - view.dragOffset
        view.setDragOffset(behind, animated: false)
        view.setDragOffset(0, animated: animates)
      }
    }
  }

  /// Esc, or a drop where the drag began: every item slides back.
  private func endDrag() {
    guard dragged != nil else { return }
    dragged = nil
    putBack()
    // Every sidebar drag says when it ends, which closes the favorites' drop
    // zone if one opened.
    SidebarDragItem.endDrag()
  }

  private func putBack() {
    landing = nil
    landingIsDue = false
    for view in views {
      view.layer?.zPosition = 0
      view.setDragOffset(0, animated: animates)
    }
  }
}

/// The switcher's scroll view: it takes no presses of its own, so the room
/// around the items moves the window as the rest of the footer's.
private final class SwitcherScrollView: NSScrollView {
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self || hit === contentView || hit === documentView ? nil : hit
  }
}

/// The switcher's row of items, which says when it has laid them out.
private final class SwitcherStripView: NSStackView {
  var onLayout: () -> Void = {}

  override func layout() {
    super.layout()
    onLayout()
  }
}

/// One item of the switcher: the Space's icon or a dot, darker for the
/// current Space, with a hover fill in a whole strip. A press that moves
/// 4 pt is a drag along the strip, which Esc cancels; one that doesn't is a
/// click.
///
/// It draws three layers, so that each change is one Core Animation animates:
/// the icon in grey, the icon in full colour over it, and the dot. What they
/// show comes from whether its Space is current, whether the pointer is on
/// it, and whether the strip is compact and it is the wide item there.
final class SpaceSwitcherItemView: NSView {
  /// How far a press moves before it's a drag.
  static let dragDistance: CGFloat = 4
  /// How much the icon and the dot show for a Space that isn't current, and
  /// how much colour an icon keeps.
  static let otherOpacity: CGFloat = 0.45
  static let otherSaturation: CGFloat = 0.2
  static let currentDotOpacity: CGFloat = 0.6
  static let otherDotOpacity: CGFloat = 0.3
  /// Another Space's dot under the pointer, in a whole strip.
  static let hoveredDotOpacity: CGFloat = 0.45
  /// How small an icon gets as it turns into a dot.
  static let iconDotScale: CGFloat = 0.3

  /// Nil for the New Space form's Space, which has no item yet.
  var item: SpacesLogic.SwitcherItem? {
    didSet { if item != oldValue { itemChanged(from: oldValue) } }
  }
  /// The switcher's items would be narrower than `compactItemWidth`, which
  /// the switcher says as it's laid out.
  private(set) var isInCompactStrip = false
  /// The one item of a compact strip that keeps `wideItemWidth` and shows
  /// its icon or its large dot.
  private(set) var isWide = false
  /// A small dot, its icon too: every item of a compact strip but the wide
  /// one.
  var isCompact: Bool { isInCompactStrip && !isWide }
  /// As wide as the guide: required for most, preferred for the wide item,
  /// which is also at least `wideItemWidth` and never narrower than the
  /// others.
  private var widthConstraints: (alike: NSLayoutConstraint, atLeastGuide: NSLayoutConstraint,
    nearGuide: NSLayoutConstraint, atLeastWide: NSLayoutConstraint)?
  /// How far along the strip a drag has moved it: its drawing follows the
  /// pointer, while the view keeps its place in the strip.
  private(set) var dragOffset: CGFloat = 0

  /// Moves the drawing along the strip: at once under the pointer, or over
  /// the switcher's motion for an item that makes room or goes back.
  func setDragOffset(_ offset: CGFloat, animated: Bool) {
    // A move at once ends a slide still under way, which would otherwise
    // go on from where the drawing no longer is.
    if !animated {
      for layer in [fill, content] {
        layer.removeAnimation(forKey: "position")
        layer.removeAnimation(forKey: "bounds")
      }
    }
    guard offset != dragOffset else { return }
    dragOffset = offset
    placeLayers(animated ? SpaceSwitcherView.motion : nil)
  }

  /// How far along the strip the drawing shows right now: behind
  /// `dragOffset` while a slide is under way.
  var shownDragOffset: CGFloat {
    guard fill.animation(forKey: "position") != nil, let shown = fill.presentation() else { return dragOffset }
    return shown.frame.minX - bounds.minX
  }
  /// Where its tooltip shows.
  var tooltips = TooltipCenter.shared
  /// Whether a change of its own, of its Space or of the pointer, animates:
  /// the switcher answers.
  var animates: () -> Bool = { false }
  /// The layout under way is the switcher's slide, which the layers follow.
  var animatesLayout = false
  var onClick: () -> Void = {}
  var onDrag: (CGFloat) -> Void = { _ in }
  var onDrop: (CGFloat) -> Void = { _ in }
  /// Esc during the drag: the item goes back, and nothing moves.
  var onCancel: () -> Void = {}
  /// The pointer came onto the item, or left it.
  var onHover: (Bool) -> Void = { _ in }
  /// A press on the item began, or ended.
  var onPress: (Bool) -> Void = { _ in }

  static let escapeKey: UInt16 = 53

  /// The hover fill, the item's size.
  let fill = CALayer()
  /// The icon and the dot, which a drag moves together.
  private let content = CALayer()
  let greyIcon = CALayer()
  let colourIcon = CALayer()
  let dot = CALayer()
  /// The icon's box, in points: its text's width in whole pixels, as tall
  /// as an item.
  private var iconSize = CGSize.zero
  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  private var pressStart: NSPoint?
  private var isDragging = false
  /// Watches for Esc while the press that dragged lasts, and until the
  /// release of an Esc it took. The drag is this view's own, not a dragging
  /// session, so nothing else would cancel it.
  private let keyMonitors = EventMonitors()
  /// Between the press and its release.
  private var isInPress = false {
    didSet { if isInPress != oldValue { onPress(isInPress) } }
  }
  /// An Esc this view took is still down: its release is this view's too.
  private var takesEscapeRelease = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { pressChanged() } }
  }

  private var isCurrent: Bool { item?.isCurrent ?? true }
  /// The New Space form's dot doesn't hover.
  private var isHovered: Bool { item != nil && hover.isHovered }

  init(item: SpacesLogic.SwitcherItem?) {
    self.item = item
    super.init(frame: .zero)
    wantsLayer = true
    fill.cornerRadius = Metrics.IconButton.cornerRadius
    fill.cornerCurve = .continuous
    fill.opacity = 0
    layer?.addSublayer(fill)
    layer?.addSublayer(content)
    for layer in [greyIcon, colourIcon, dot] { content.addSublayer(layer) }
    itemChanged(from: nil)
    updateFillColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// 34 × 32 pt, or narrower where the strip has less room.
  override var intrinsicContentSize: NSSize {
    NSSize(width: SpaceSwitcherView.itemWidth, height: SpaceSwitcherView.itemHeight)
  }

  /// The New Space form's dot takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    item == nil ? nil : super.hitTest(point)
  }

  /// Matches the width of the switcher's items, once.
  func matchWidth(of guide: NSLayoutGuide) {
    guard widthConstraints == nil else { return }
    let alike = widthAnchor.constraint(equalTo: guide.widthAnchor)
    let atLeastGuide = widthAnchor.constraint(greaterThanOrEqualTo: guide.widthAnchor)
    let nearGuide = widthAnchor.constraint(equalTo: guide.widthAnchor)
    // Below what keeps the strip in the switcher's room, so the wide item
    // rather keeps its least width than makes the strip scroll; above the
    // items' own narrowing, so it narrows with them down to that width.
    nearGuide.priority = .sidebarWidth - 50
    let atLeastWide = widthAnchor.constraint(greaterThanOrEqualToConstant: SpaceSwitcherView.wideItemWidth)
    widthConstraints = (alike, atLeastGuide, nearGuide, atLeastWide)
    updateWidthConstraints()
  }

  private func updateWidthConstraints() {
    guard let constraints = widthConstraints else { return }
    let wide = [constraints.atLeastGuide, constraints.nearGuide, constraints.atLeastWide]
    if isWide {
      constraints.alike.isActive = false
      NSLayoutConstraint.activate(wide)
    } else {
      NSLayoutConstraint.deactivate(wide)
      constraints.alike.isActive = true
    }
  }

  /// The switcher says whether its strip is compact and whether this item is
  /// the wide one, and whether the change shows at once: it does on a
  /// resize.
  func set(isInCompactStrip: Bool, isWide: Bool, animated: Bool) {
    guard isInCompactStrip != self.isInCompactStrip || isWide != self.isWide else { return }
    self.isInCompactStrip = isInCompactStrip
    if isWide != self.isWide {
      self.isWide = isWide
      updateWidthConstraints()
    }
    updateLook(animated ? SpaceSwitcherView.wideMotion : nil)
  }

  private func itemChanged(from old: SpacesLogic.SwitcherItem?) {
    if old?.icon != item?.icon || old == nil { updateIcons() }
    // A new item shows as it is; one whose Space changed fades to it.
    updateLook(old != nil && animates() ? SpaceSwitcherView.motion : nil)
    updateTooltip()
  }

  // MARK: Drawing

  override func layout() {
    super.layout()
    placeLayers(animatesLayout ? SpaceSwitcherView.wideMotion : nil)
    // A press is about the item's middle, wherever that now is.
    if isPressed, let layer { change(nil) { layer.sublayerTransform = IconButton.contentsTransform(of: layer, true) } }
    // The tooltip sits over the item where it now is.
    updateTooltip()
  }

  /// Changes layers with `motion`, or at once.
  private func change(_ motion: SpaceSwitcherView.Motion?, _ body: () -> Void) {
    CATransaction.begin()
    if let motion {
      CATransaction.setAnimationDuration(motion.duration)
      CATransaction.setAnimationTimingFunction(motion.timing)
    } else {
      CATransaction.setDisableActions(true)
    }
    body()
    CATransaction.commit()
  }

  /// Where a box `width` wide starts, in the middle of the item, which Auto
  /// Layout puts on whole pixels, on the nearest pixel; a box wider than the
  /// item is in its middle as it comes.
  private func left(_ width: CGFloat) -> CGFloat {
    let scale = window?.backingScaleFactor ?? 2
    let left = (bounds.width - width) / 2
    return width <= bounds.width ? (left * scale).rounded() / scale : left
  }

  /// The fill and the drawing in the item's bounds, where a drag has moved
  /// them, and the icon and the dot in their middle.
  private func placeLayers(_ motion: SpaceSwitcherView.Motion?) {
    change(motion) {
      fill.frame = bounds.offsetBy(dx: dragOffset, dy: 0)
      content.frame = bounds.offsetBy(dx: dragOffset, dy: 0)
      for icon in [greyIcon, colourIcon] {
        icon.position = CGPoint(x: left(iconSize.width) + iconSize.width / 2, y: bounds.midY)
      }
      let diameter = dot.bounds.width
      dot.position = CGPoint(x: left(diameter) + diameter / 2, y: bounds.midY)
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateFillColor()
    updateLook(nil)
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    updateIcons()
    placeLayers(nil)
  }

  private func updateFillColor() {
    change(nil) {
      effectiveAppearance.performAsCurrentDrawingAppearance {
        fill.backgroundColor = SidebarFill.hoverColor.cgColor
      }
    }
  }

  /// What the layers show.
  struct Look: Equatable {
    var greyIconOpacity: CGFloat
    var colourIconOpacity: CGFloat
    /// 0 while an icon shows.
    var dotOpacity: CGFloat
    var dotDiameter: CGFloat
    /// How much of the primary colour the dot is.
    var dotInk: CGFloat
    var showsFill: Bool
  }

  var look: Look {
    let showsIcon = item?.icon != nil && !isCompact
    // In a compact strip, the wide item is the one in full colour, the
    // current Space's or the one under the pointer; in a whole one, both. A
    // pressed item is as under the pointer.
    let isPointedAt = isHovered || isPressed
    let isFull = isInCompactStrip ? isWide : isCurrent || isPointedAt
    let dotInk: CGFloat
    if isInCompactStrip {
      dotInk = isWide ? Self.currentDotOpacity : Self.otherDotOpacity
    } else {
      dotInk = isCurrent ? Self.currentDotOpacity : isPointedAt ? Self.hoveredDotOpacity : Self.otherDotOpacity
    }
    return Look(
      greyIconOpacity: showsIcon && !isFull ? Self.otherOpacity : 0, colourIconOpacity: showsIcon && isFull ? 1 : 0,
      dotOpacity: showsIcon ? 0 : 1, dotDiameter: isCompact ? SpaceSwitcherView.compactDotSize : SpaceSwitcherView.dotSize,
      dotInk: dotInk,
      // A compact strip shows the item under the pointer by widening it. A press
      // adds no fill in either.
      showsFill: isHovered && !isInCompactStrip)
  }

  /// Shows the press: all of the item shrinks about its middle as the icon
  /// buttons' fills do, and shows itself as under the pointer.
  private func pressChanged() {
    updateLook(animates() ? SpaceSwitcherView.hoverMotion : nil)
    if let layer { IconButton.shrinkContents(of: layer, isPressed, animated: animates()) }
  }

  /// Shows the item's look, each layer changing with `motion`, or at once.
  private func updateLook(_ motion: SpaceSwitcherView.Motion?) {
    let look = look
    var ink: CGColor?
    effectiveAppearance.performAsCurrentDrawingAppearance {
      ink = NSColor.primary(opacity: look.dotInk).cgColor
    }
    // An icon shrinks towards the dot it turns into, and comes back at its
    // full size: only its fade shows it arrive.
    let showsIcon = look.dotOpacity == 0
    if showsIcon {
      change(nil) {
        // A shrink still under way would keep showing until it ends.
        for icon in [greyIcon, colourIcon] {
          icon.removeAnimation(forKey: "transform")
          icon.transform = CATransform3DIdentity
        }
      }
    }
    change(motion) {
      greyIcon.opacity = Float(look.greyIconOpacity)
      colourIcon.opacity = Float(look.colourIconOpacity)
      if !showsIcon {
        let scale = Self.iconDotScale
        for icon in [greyIcon, colourIcon] { icon.transform = CATransform3DMakeScale(scale, scale, 1) }
      }
      dot.opacity = Float(look.dotOpacity)
      dot.bounds = CGRect(x: 0, y: 0, width: look.dotDiameter, height: look.dotDiameter)
      dot.cornerRadius = look.dotDiameter / 2
      dot.position = CGPoint(x: left(look.dotDiameter) + look.dotDiameter / 2, y: bounds.midY)
      dot.backgroundColor = ink
      fill.opacity = look.showsFill ? 1 : 0
    }
  }

  /// Draws the Space's icon, in grey and in full colour, once per icon and
  /// backing scale.
  private func updateIcons() {
    let scale = window?.backingScaleFactor ?? 2
    let grey = item?.icon.flatMap { Self.image(of: $0, scale: scale, saturation: Self.otherSaturation) }
    let colour = item?.icon.flatMap { Self.image(of: $0, scale: scale, saturation: 1) }
    iconSize = colour?.size ?? .zero
    change(nil) {
      for (layer, image) in [(greyIcon, grey), (colourIcon, colour)] {
        layer.contents = image?.image
        layer.contentsScale = scale
        layer.bounds = CGRect(origin: .zero, size: iconSize)
      }
    }
    placeLayers(nil)
  }

  /// The icon, 15 pt across, in a box as wide as its text, in whole pixels, and as
  /// tall as an item, centred on a line of the system font, which is shorter
  /// than the emoji font's, as text in the footer is. `saturation` below 1
  /// takes some of its colour away.
  static func image(of icon: String, scale: CGFloat, saturation: CGFloat) -> (image: CGImage, size: CGSize)? {
    let font = NSFont.systemFont(ofSize: SpaceSwitcherView.iconFontSize)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: icon, attributes: [.font: font]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    let size = CGSize(width: (width * scale).rounded(.up) / scale, height: SpaceSwitcherView.itemHeight)
    guard size.width > 0,
      let context = CGContext(
        data: nil, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded(.up)),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    let lineHeight = font.ascender - font.descender
    context.textPosition = CGPoint(x: 0, y: (size.height - lineHeight) / 2 - font.descender)
    CTLineDraw(line, context)
    if saturation < 1, let data = context.data {
      // Each pixel moves towards its luminance, as a colour matrix does.
      let pixels = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * context.height)
      for y in 0..<context.height {
        for x in 0..<context.width {
          let offset = y * context.bytesPerRow + x * 4
          let r = CGFloat(pixels[offset]), g = CGFloat(pixels[offset + 1]), b = CGFloat(pixels[offset + 2])
          let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
          for channel in 0..<3 {
            let value = luminance + saturation * (CGFloat(pixels[offset + channel]) - luminance)
            pixels[offset + channel] = UInt8(min(max(value.rounded(), 0), CGFloat(pixels[offset + 3])))
          }
        }
      }
    }
    return context.makeImage().map { ($0, size) }
  }

  // MARK: The tooltip

  /// The item's tooltip: the Space's name, its profile and its shortcut,
  /// above the item where it is on the screen, in the switcher's group.
  var tooltip: Tooltip? {
    guard let item, let window else { return nil }
    return Tooltip(
      text: item.name, shortcut: item.shortcut, chip: item.profileName,
      placement: .above(window.convertToScreen(convert(bounds, to: nil))), group: SpaceSwitcherView.tooltipGroup)
  }

  /// Clair's tooltip, never the system's, which doesn't show in Chromium's
  /// window: given again whenever the item's Space or its place changes.
  private func updateTooltip() {
    tooltips.pointer(isOver: isHovered, self, tooltip: tooltip)
  }

  private func hoverChanged() {
    updateLook(animates() ? SpaceSwitcherView.hoverMotion : nil)
    updateTooltip()
    if item != nil { onHover(hover.isHovered) }
  }

  /// The strip scrolled, which moves the item without laying it out.
  func pointerMayHaveMoved() {
    hover.update()
    updateTooltip()
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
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

  // MARK: The mouse

  override func mouseDown(with event: NSEvent) {
    isInPress = true
    pressStart = event.locationInWindow
    isDragging = false
    isPressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = pressStart else { return }
    let dx = event.locationInWindow.x - start.x
    let dy = event.locationInWindow.y - start.y
    if !isDragging, (dx * dx + dy * dy).squareRoot() >= Self.dragDistance {
      isDragging = true
      isPressed = false
      watchForEscape()
    }
    if isDragging {
      onDrag(dx)
    } else {
      isPressed = bounds.contains(convert(event.locationInWindow, from: nil))
    }
  }

  override func mouseUp(with event: NSEvent) {
    // The press is over, whether Esc cancelled its drag or not, though an
    // Esc still held keeps its release. An item that Esc put back may have
    // left the pointer during the press, and a view keeps its hover while the
    // button is down.
    isInPress = false
    if !takesEscapeRelease { keyMonitors.removeAll() }
    defer { hover.update() }
    guard let start = pressStart else { return }
    pressStart = nil
    isPressed = false
    if isDragging {
      isDragging = false
      onDrop(event.locationInWindow.x - start.x)
    } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
      onClick()
    }
  }

  /// Esc cancels the drag, as it cancels the sidebar's other drags, which
  /// are dragging sessions. The key goes no further, so the page doesn't get
  /// it, and neither does its release.
  private func watchForEscape() {
    guard keyMonitors.isEmpty else { return }
    keyMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
        // Not `self?.handleKey(event) ?? event`, which would pass the Esc it
        // takes on.
        guard let self else { return event }
        return self.handleKey(event)
      })
  }

  /// The key event during the drag's press, or nil for an Esc it takes: a
  /// fresh one in its window while the item is dragged, which cancels the
  /// drag, then that key's repeats and its release, wherever they go and
  /// even once the press is over. Any other Esc is the page's.
  func handleKey(_ event: NSEvent) -> NSEvent? {
    guard event.keyCode == Self.escapeKey else { return event }
    // A fresh Esc means the one taken was let go, maybe in another app,
    // where the monitor doesn't see it.
    if takesEscapeRelease, event.type == .keyDown, !event.isARepeat {
      takesEscapeRelease = false
      if !isInPress { keyMonitors.removeAll() }
    }
    if takesEscapeRelease {
      if event.type == .keyUp {
        takesEscapeRelease = false
        if !isInPress { keyMonitors.removeAll() }
        return nil
      }
      if event.isARepeat { return nil }
    }
    guard event.type == .keyDown, !event.isARepeat, isDragging, event.window == nil || event.window === window
    else { return event }
    takesEscapeRelease = true
    cancelDrag()
    return nil
  }

  /// Puts the item back. The rest of the press, up to its release, does
  /// nothing.
  func cancelDrag() {
    guard isDragging else { return }
    isDragging = false
    pressStart = nil
    isPressed = false
    onCancel()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    updateIcons()
    updateTooltip()
    // A press doesn't outlive the window it began in.
    if window == nil {
      keyMonitors.removeAll()
      takesEscapeRelease = false
      isInPress = false
      cancelDrag()
    }
  }

  // MARK: The keyboard

  /// Full Keyboard Access reaches the item, as it reaches the window's other
  /// buttons, and a click doesn't focus it.
  override var acceptsFirstResponder: Bool {
    item != nil && NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  override var focusRingMaskBounds: NSRect { bounds }

  override func drawFocusRingMask() {
    let radius = Metrics.IconButton.cornerRadius
    NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      onClick()
    } else {
      super.keyDown(with: event)
    }
  }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  override func accessibilityIdentifier() -> String { item?.identifier ?? "clair.space.new" }
  override func isAccessibilitySelected() -> Bool { isCurrent && item != nil }

  override func accessibilityLabel() -> String? {
    item?.name
      ?? String(
        localized: "New Space", bundle: #bundle,
        comment: "What VoiceOver reads for the space switcher's last button, which makes a Space.")
  }

  override func accessibilityPerformPress() -> Bool {
    guard item != nil else { return false }
    onClick()
    return true
  }
}
