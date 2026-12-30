// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The page's panes: a split view of two pane items, the single page in the
/// first and a split's trailing pane in the second, which is collapsed while
/// no split shows, so a tab switch between a single page and a split neither
/// makes nor frees views.
///
/// The model is the source. A `ModelEffect` collapses and expands the items
/// as `model.shownSplit` and page full screen change, and moves the divider
/// to the shown split's ratio, outside a layout pass and not while a drag
/// moves it. A drag writes the ratio back: `model.liveSplitRatio` as it
/// moves, and the engine through `onRatioChosen` as it ends. The delegate
/// keeps each page at least 210 points wide and snaps to equal panes near
/// the centre (`SplitLogic`), and as the window resizes, a constraint on the
/// leading pane keeps the ratio, as far as both pages have those 210 points.
final class PanesViewController: NSSplitViewController {
  let model: BrowserWindowModel
  let panes: [PaneViewController]
  let items: [NSSplitViewItem]
  let panesView = PanesSplitView()
  /// Slides the divider to the centre on a double-click, a frame at a time.
  let ratioAnimator = SplitRatioAnimator()
  /// The panes of the split the divider slides to the centre in.
  private var centringPanes: [TabID]?
  /// Called with the ratio the user chose, and the split it's for: as a
  /// drag ends, for each step of VoiceOver's splitter, and when a
  /// double-click has centred the divider.
  var onRatioChosen: ((Double, ShownSplit) -> Void)?
  /// Whether Reduce Motion is on: the system's setting, which tests replace.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  private var effect: ModelEffect?
  /// The leading pane's width at the shown ratio, while a split shows: the
  /// split view's own way of resizing keeps the panes' proportions, whatever
  /// the least width of a page.
  private var leadingWidth: NSLayoutConstraint!
  /// The split whose pages the cards hold, leading pane first, or none.
  private var placedPanes: [TabID] = []
  /// A ratio to apply once the split view has a width.
  private var pendingRatio: Double?
  private var isApplyingPending = false
  /// Whether the divider is being moved to the model's ratio, which isn't
  /// the user's choice.
  private var isApplyingRatio = false
  /// Whether a drag has moved the divider since its press.
  private var dragMoved = false
  /// How many times the divider was moved during the split view's layout,
  /// which it never should be. Read by tests.
  private(set) var positionsSetDuringLayout = 0

  init(model: BrowserWindowModel) {
    self.model = model
    panes = [PaneViewController(index: 0, model: model), PaneViewController(index: 1, model: model)]
    items = panes.map { NSSplitViewItem(viewController: $0) }
    super.init(nibName: nil, bundle: nil)
    for item in items {
      item.canCollapse = true
      item.holdingPriority = .defaultLow
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    // The display link keeps the animator, not the controller.
    ratioAnimator.stop()
  }

  override func loadView() {
    panesView.isVertical = true
    panesView.onDragEnded = { [weak self] in self?.dragEnded() }
    panesView.onDoubleClick = { [weak self] in self?.centreDivider() }
    splitView = panesView
    super.loadView()
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    for item in items { addSplitViewItem(item) }
    // Once they're in the split view, which hides a collapsed item's view.
    items[1].isCollapsed = true
    leadingWidth = panes[0].view.widthAnchor.constraint(equalToConstant: 0)
    // Just above the panes' holding priority, which it stands in for, and
    // below a drag's.
    leadingWidth.priority = .init(NSLayoutConstraint.Priority.defaultLow.rawValue + 1)
    effect = ModelEffect { [weak self] in self?.followModel() }
  }

  /// The cards, leading first.
  var cards: [PageCardView] { panes.map(\.card) }

  // MARK: Following the model

  /// Collapses and expands the items for the shown split and page full
  /// screen, and moves the divider to the split's ratio, a turn after they
  /// change.
  private func followModel() {
    let split = model.shownSplit
    let fullScreen = model.isPageFullscreen
    let ratio = split.map { model.liveRatio(of: $0) ?? $0.ratio }
    let peeks = model.shownPeek != nil
    ModelEffect.untracked { [weak self] in
      self?.place(split: split, fullScreen: fullScreen, ratio: ratio)
      // A Peek covers the divider with the page area.
      self?.panesView.isCovered = peeks
    }
  }

  /// Gives the panes the shape of what the model shows now, rather than a
  /// turn later: before the cards take other pages, which would otherwise
  /// go in at the last pages' sizes first, and Chromium draws a page at
  /// each size it's given. Never in a layout pass.
  func placeForModel() {
    guard isViewLoaded, !panesView.isInLayout else { return }
    let split = model.shownSplit
    place(
      split: split, fullScreen: model.isPageFullscreen, ratio: split.map { model.liveRatio(of: $0) ?? $0.ratio })
    panesView.isCovered = model.shownPeek != nil
  }

  /// Both panes with the gap between them while a split shows; the single
  /// page alone; in page full screen, the focused pane's page alone, the
  /// trailing one's included.
  private func place(split: ShownSplit?, fullScreen: Bool, ratio: Double?) {
    let both = split != nil && !fullScreen
    let leadingCollapsed = fullScreen && split?.focusedIndex == 1
    let trailingCollapsed = !both && !leadingCollapsed
    // A pane about to collapse gives its width to the other first: the
    // split view gives a pane that expands the width it had as it
    // collapsed, above the window's own size, which would widen a window
    // made narrower meanwhile (measured in a unit test).
    if !both { leadingWidth.isActive = false }
    if !items[0].isCollapsed, !items[1].isCollapsed, leadingCollapsed || trailingCollapsed {
      setPosition(leadingCollapsed ? 0 : panesView.bounds.width)
    }
    // The one expanding first, so both are never collapsed at once.
    for (item, collapsed) in [(items[0], leadingCollapsed), (items[1], trailingCollapsed)].sorted(by: { !$0.1 && $1.1 })
    where item.isCollapsed != collapsed {
      item.isCollapsed = collapsed
    }
    panesView.showsGap = both
    // A slide to the centre belongs to its split, shown with both panes:
    // another split, none, or page full screen stops it where it is, and
    // the new state's ratio applies.
    if ratioAnimator.isRunning, !both || split?.paneIDs != centringPanes {
      ratioAnimator.stop()
    }
    if both, let ratio {
      apply(ratio: ratio)
    } else {
      pendingRatio = nil
    }
  }

  /// Moves the divider to `ratio`, unless a drag or the centring moves it,
  /// or the split view has no width yet: then on the turn after its next
  /// layout. The window is laid out first, for the panes' width as the
  /// change that ran this leaves it, such as page full screen's end.
  private func apply(ratio: Double) {
    guard !panesView.isDragging, !ratioAnimator.isRunning else { return }
    (panesView.window?.contentView ?? panesView).layoutSubtreeIfNeeded()
    let width = panesView.bounds.width
    guard width > SplitLogic.gap else {
      pendingRatio = ratio
      return
    }
    pendingRatio = nil
    let position = Self.position(of: ratio, width: width)
    guard let leading = panesView.arrangedSubviews.first, abs(leading.frame.width - position) >= 0.5 else { return }
    setPosition(position)
    panesView.layoutSubtreeIfNeeded()
  }

  /// Where the divider goes for `ratio` in a split view `width` wide: the
  /// gap's centre, after the leading page `SplitLogic.paneFrames` gives,
  /// since each pane holds its half of the gap.
  static func position(of ratio: Double, width: CGFloat) -> CGFloat {
    SplitLogic.dividerFrame(in: CGRect(x: 0, y: 0, width: width, height: 0), ratio: ratio).midX
  }

  /// Moves the divider without the delegate taking it for the user's choice.
  private func setPosition(_ position: CGFloat) {
    if panesView.isInLayout { positionsSetDuringLayout += 1 }
    leadingWidth.constant = position
    isApplyingRatio = true
    panesView.setPosition(position, ofDividerAt: 0)
    isApplyingRatio = false
  }

  /// The leading pane's width for the ratio and the split view's width, before
  /// the panes are laid out, so that a page takes one size for each of the
  /// window's.
  override func viewWillLayout() {
    super.viewWillLayout()
    guard panesView.showsGap, let split = model.shownSplit, panesView.bounds.width > SplitLogic.gap else { return }
    let position = Self.position(of: model.liveRatio(of: split) ?? split.ratio, width: panesView.bounds.width)
    if leadingWidth.constant != position { leadingWidth.constant = position }
    if !leadingWidth.isActive { leadingWidth.isActive = true }
  }

  override func viewDidLayout() {
    super.viewDidLayout()
    // The first ratio needs the split view's width: on the next turn, never
    // in this layout pass.
    guard pendingRatio != nil, !isApplyingPending else { return }
    isApplyingPending = true
    RunLoop.main.perform(inModes: [.common]) { [weak self] in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.isApplyingPending = false
        if let ratio = self.pendingRatio, self.panesView.showsGap { self.apply(ratio: ratio) }
      }
    }
  }

  // MARK: The divider

  /// The divider takes no room: its grip is the gap, which the panes hold
  /// half each, for the resize pointer and the drag. None while one page
  /// shows, or while a Peek covers it.
  override func splitView(
    _ splitView: NSSplitView, effectiveRect proposedEffectiveRect: NSRect, forDrawnRect drawnRect: NSRect,
    ofDividerAt dividerIndex: Int
  ) -> NSRect {
    guard panesView.showsGap, !panesView.isCovered else { return .zero }
    return drawnRect.insetBy(dx: -SplitLogic.gap / 2, dy: 0)
  }

  /// No drag collapses a pane; only the model does.
  override func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
    false
  }

  override func splitView(
    _ splitView: NSSplitView, shouldCollapseSubview subview: NSView, forDoubleClickOnDividerAt dividerIndex: Int
  ) -> Bool {
    false
  }

  /// Keeps each page at least 210 points wide, unless the page area is too
  /// narrow for two such pages, when the ratio holds, and snaps to equal
  /// panes within 12 points of the centre, with the trackpad's alignment
  /// feedback (`split-view`, "Resizing the panes"). The model takes the
  /// ratio as the divider moves, and the engine as a drag ends; a step of
  /// VoiceOver's splitter is a choice of its own. The divider the model's
  /// ratio moves chooses nothing.
  override func splitView(
    _ splitView: NSSplitView, constrainSplitPosition proposedPosition: CGFloat, ofSubviewAt dividerIndex: Int
  ) -> CGFloat {
    guard !isApplyingRatio, panesView.showsGap, let split = model.shownSplit else { return proposedPosition }
    ratioAnimator.stop()
    let width = splitView.bounds.width
    let current = model.liveRatio(of: split) ?? split.ratio
    let ratio = SplitLogic.snappedRatio(forDividerAt: proposedPosition, width: width, current: current)
    if ratio == 0.5, current != 0.5 {
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
    if model.liveSplitPanes != split.paneIDs { model.liveSplitPanes = split.paneIDs }
    if model.liveSplitRatio != ratio { model.liveSplitRatio = ratio }
    if ratio != current { dragMoved = true }
    if !panesView.isDragging { dragEnded() }
    let position = Self.position(of: ratio, width: width)
    leadingWidth.constant = position
    return position
  }

  /// A drag that moved the divider stores its ratio.
  private func dragEnded() {
    guard dragMoved else { return }
    dragMoved = false
    guard let split = model.shownSplit, let ratio = model.liveRatio(of: split) else { return }
    onRatioChosen?(ratio, split)
  }

  /// Double-clicking the divider slides it to the centre and keeps equal
  /// panes (`split-view`, "Centring the divider"). At once out of sight and
  /// under Reduce Motion. Another split, or none, or page full screen, or a
  /// drag, stops the slide where it is.
  func centreDivider() {
    guard let split = model.shownSplit, panesView.showsGap else { return }
    let current = model.liveRatio(of: split) ?? split.ratio
    guard current != 0.5 else { return }
    let finish = { [weak self] in
      guard let self else { return }
      self.model.liveSplitPanes = split.paneIDs
      self.model.liveSplitRatio = 0.5
      self.onRatioChosen?(0.5, split)
    }
    guard panesView.window?.isVisible == true, !reducesMotion() else {
      finish()
      apply(ratio: 0.5)
      return
    }
    centringPanes = split.paneIDs
    // Checked again on each frame: the model changes before the placement
    // that follows it, a turn later.
    let shown = SplitLogic.shownRatio(current, width: panesView.bounds.width)
    ratioAnimator.animate(in: panesView, from: shown, to: 0.5) { [weak self] ratio, done in
      guard let self, self.model.shownSplit?.paneIDs == split.paneIDs, self.panesView.showsGap,
        !self.panesView.isDragging, !self.model.isPageFullscreen
      else { return false }
      if done {
        finish()
      } else {
        self.model.liveSplitPanes = split.paneIDs
        self.model.liveSplitRatio = ratio
      }
      // The divider moves now, rather than a turn later from the model, so
      // the pages resize in step.
      self.setPosition(Self.position(of: ratio, width: self.panesView.bounds.width))
      self.panesView.layoutSubtreeIfNeeded()
      return true
    }
  }

  // MARK: Swapping the panes

  /// Tells that the cards hold the pages the model shows. Two panes that
  /// changed places slide there from where they were on the screen, midway
  /// through another swap included, the focused one over the other; anything
  /// else ends a slide under way.
  func pagesPlaced() {
    let old = placedPanes
    placedPanes = panesView.showsGap ? model.shownSplit?.paneIDs ?? [] : []
    guard placedPanes != old else { return }
    guard SplitLogic.isSwap(from: old, to: placedPanes), let split = model.shownSplit,
      panesView.window?.isVisible == true, !reducesMotion()
    else {
      cards.forEach { $0.endSlide() }
      return
    }
    panesView.layoutSubtreeIfNeeded()
    let places = cards.map { $0.shownPlace(in: panesView) }
    for (index, card) in cards.enumerated() {
      card.slide(from: places[1 - index], in: panesView, isOnTop: index == split.focusedIndex)
    }
  }

  /// Drags the divider to `position` as a press would, and lets go: for
  /// tests, which can't run the split view's own tracking. A `setPosition`
  /// outside it stands for VoiceOver's splitter.
  func dragDivider(to position: CGFloat) {
    panesView.isDragging = true
    panesView.setPosition(position, ofDividerAt: 0)
    panesView.isDragging = false
    dragEnded()
  }
}

/// The split view of the panes: the gap between a split's panes, about 10
/// points, is where its divider is, with a grabber that stays faint until
/// the pointer is over it or drags it. The divider itself takes no room, as
/// the window's does: each pane holds half the gap beside its card
/// (`PaneViewController`), and the gap is the divider's grip.
final class PanesSplitView: NSSplitView {
  /// The grabber's colour; it rests at about the colour it always had, and
  /// darkens more under the pointer.
  static let grabberColor = NSColor(name: "clair.splitGrabber") { appearance in
    appearance.isDark ? NSColor(white: 1, alpha: 0.4) : NSColor(white: 0, alpha: 0.3)
  }
  static let grabberSize = CGSize(width: 3, height: 32)
  /// The grabber's opacity while the pointer is elsewhere, and under it.
  static let restingAlpha: Float = 0.25
  static let activeAlpha: Float = 1

  /// Whether the panes have the gap between them: while a split shows.
  var showsGap = false {
    didSet {
      guard showsGap != oldValue else { return }
      grabber.isHidden = !showsGap || isCovered
      needsLayout = true
      window?.invalidateCursorRects(for: self)
    }
  }
  /// Whether a Peek covers the divider, which then neither shows, takes a
  /// press nor is in the accessibility tree, as the Peek covers the page
  /// area.
  var isCovered = false {
    didSet {
      guard isCovered != oldValue else { return }
      grabber.isHidden = !showsGap || isCovered
      window?.invalidateCursorRects(for: self)
    }
  }
  /// Whether a press on the divider is being tracked.
  var isDragging = false
  /// Whether the split view is laying out, when nothing may move the divider.
  private(set) var isInLayout = false
  var onDragEnded: (() -> Void)?
  var onDoubleClick: (() -> Void)?
  /// Whether Reduce Motion is on, which stops the grabber's fade.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private let grabber = CALayer()
  private var hoverArea: NSTrackingArea?
  private var isHovered = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    grabber.cornerRadius = Self.grabberSize.width / 2
    grabber.opacity = Self.restingAlpha
    grabber.isHidden = true
    layer?.addSublayer(grabber)
    updateGrabberColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Each pane holds half the gap beside its card, and the gap is the
  /// divider's grip. A divider as thick as the gap stayed beside a single
  /// page: `NSSplitView` reads its thickness again only when its divider
  /// style changes, and changing the style left the split view's own
  /// constraints in conflict on the hosted runner.
  override var dividerThickness: CGFloat { 0 }

  /// The grabber is a layer of its own, which fades.
  override func drawDivider(in rect: NSRect) {}

  /// The gap's rectangle, between the cards, or none.
  var dividerRect: CGRect {
    guard showsGap, let leading = arrangedSubviews.first else { return .zero }
    return CGRect(x: leading.frame.maxX - SplitLogic.gap / 2, y: 0, width: SplitLogic.gap, height: bounds.height)
  }

  /// The grabber's opacity now, for tests.
  var grabberAlpha: Float { grabber.opacity }

  /// A covered divider shows no resize pointer.
  override func resetCursorRects() {
    if !isCovered { super.resetCursorRects() }
  }

  /// A covered divider takes no press: it goes to what's under the Peek.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self && isCovered ? nil : hit
  }

  /// The split view tracks the drag inside `mouseDown`, until the release.
  /// A double-click centres the divider; its second press doesn't drag it.
  /// It is taken here because `NSSplitView` asks its delegate about a
  /// double-click only for a pane a drag may collapse, and none may.
  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      onDoubleClick?()
      return
    }
    isDragging = true
    updateGrabber()
    super.mouseDown(with: event)
    isDragging = false
    isHovered = dividerRect.contains(convert(event.locationInWindow, from: nil))
    updateGrabber()
    onDragEnded?()
  }

  override func layout() {
    isInLayout = true
    super.layout()
    isInLayout = false
    let rect = dividerRect
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    grabber.frame = CGRect(
      x: rect.midX - Self.grabberSize.width / 2, y: rect.midY - Self.grabberSize.height / 2,
      width: Self.grabberSize.width, height: Self.grabberSize.height)
    CATransaction.commit()
    trackHover(in: rect)
  }

  /// The pointer over the gap, which moves with the divider rather than
  /// with the view's visible rectangle.
  private func trackHover(in rect: CGRect) {
    guard hoverArea?.rect != rect else { return }
    if let hoverArea { removeTrackingArea(hoverArea) }
    hoverArea = nil
    guard !rect.isEmpty else { return }
    let area = NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
    addTrackingArea(area)
    hoverArea = area
  }

  override func mouseEntered(with event: NSEvent) {
    isHovered = true
    updateGrabber()
  }

  override func mouseExited(with event: NSEvent) {
    isHovered = false
    updateGrabber()
  }

  /// Fades the grabber to its full colour under the pointer or a drag, and
  /// back.
  private func updateGrabber() {
    let alpha = isHovered || isDragging ? Self.activeAlpha : Self.restingAlpha
    guard grabber.opacity != alpha else { return }
    CATransaction.begin()
    CATransaction.setAnimationDuration(reducesMotion() ? 0 : 0.15)
    CATransaction.setDisableActions(reducesMotion())
    grabber.opacity = alpha
    CATransaction.commit()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateGrabberColor()
  }

  private func updateGrabberColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      grabber.backgroundColor = Self.grabberColor.cgColor
      CATransaction.commit()
    }
  }

  // MARK: Accessibility

  /// A split group with its splitter while a split shows; the single page
  /// alone otherwise, which a group of one would only wrap.
  override func isAccessibilityElement() -> Bool { showsGap }

  /// The splitter keeps the divider's identifier and label, which the
  /// runtime suite finds it by; none while one page shows.
  override func accessibilityChildren() -> [Any]? {
    let children = super.accessibilityChildren() ?? []
    return children.compactMap { child in
      guard let splitter = child as? NSAccessibilityElement, splitter.accessibilityRole() == .splitter else {
        return child
      }
      guard showsGap, !isCovered else { return nil }
      splitter.setAccessibilityIdentifier("clair.splitDivider")
      splitter.setAccessibilityLabel(Self.dividerLabel)
      return splitter
    }
  }

  static let dividerLabel = String(
    localized: "Split view divider", bundle: #bundle,
    comment: "VoiceOver label of the bar between the pages of a split view, which you drag to resize them.")
}

/// A pane of the page area: the card, and beside it, while a split shows, its
/// half of the gap between the panes. It keeps the card up to date with the
/// model, which it reads in `viewWillLayout()`, which AppKit runs again when
/// what it read changes: the focused pane's ring, the header, page full
/// screen's bare card, the pane's identifier and the Peek's buttons.
final class PaneViewController: NSViewController {
  let index: Int
  let card = PageCardView()
  private let model: BrowserWindowModel
  /// The card's edge toward the other pane: half the gap in from the
  /// pane's while a split shows.
  private var innerEdge: NSLayoutConstraint?

  init(index: Int, model: BrowserWindowModel) {
    self.index = index
    self.model = model
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let pane = FlippedView()
    pane.addSubview(constrained: card)
    let inner =
      index == 0
      ? card.trailingAnchor.constraint(equalTo: pane.trailingAnchor)
      : card.leadingAnchor.constraint(equalTo: pane.leadingAnchor)
    let outer =
      index == 0
      ? card.leadingAnchor.constraint(equalTo: pane.leadingAnchor)
      : card.trailingAnchor.constraint(equalTo: pane.trailingAnchor)
    NSLayoutConstraint.activate([
      inner, outer,
      card.topAnchor.constraint(equalTo: pane.topAnchor),
      card.bottomAnchor.constraint(equalTo: pane.bottomAnchor),
    ])
    innerEdge = inner
    view = pane
  }

  override func viewWillLayout() {
    super.viewWillLayout()
    let split = model.shownSplit
    let fullScreen = model.isPageFullscreen
    let inSplit = split != nil && !fullScreen
    let half = inSplit ? SplitLogic.gap / 2 : 0
    innerEdge?.constant = index == 0 ? -half : half
    card.isBare = fullScreen
    card.showsToolbar = model.showsPageHeader
    card.peekShowsToolbar = model.headerPolicy.peekShowsToolbar
    // Over a split, the pane a dragged tab would replace has the ring instead.
    let replaced: Int? = if case .pane(let pane) = model.pageDrop { pane } else { nil }
    card.showsFocusRing = inSplit && (replaced ?? split?.focusedIndex) == index
    card.isDropTarget = inSplit && replaced == index
    card.paneIndex = inSplit ? index : nil
    let tabID = model.tabID(inPane: index)
    card.isShared = tabID.map(model.sharedTabIDs.contains) ?? false
    let peek = model.shownPeek
    card.peek.isShared =
      peek.map { !fullScreen && $0.parentID == tabID && model.sharedTabIDs.contains($0.peekID) } ?? false
  }
}
