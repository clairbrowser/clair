// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The browser window's content: one translucent material behind everything,
/// the split view of the sidebar and the page, the floating panel the hidden
/// sidebar is revealed in, the edge that resizes it there, and the overlays
/// above them.
///
/// It also keeps the sidebar where the model says: docked in the split
/// view's item, collapsed out of the window, or floating over the page. A
/// `ModelEffect` reads the model and collapses or expands the item, slides
/// the panel in and out, and moves the sidebar between the two, never in a
/// layout pass.
///
/// Its view has the layout guides the overlays pin to: where the cards go,
/// and the focused pane's page, which it moves to the pane the model focuses
/// as it updates its constraints.
final class BrowserRootViewController: NSViewController {
  let model: BrowserWindowModel
  let sidebar: SidebarViewController
  let split: BrowserSplitViewController
  let overlays: WindowOverlaysView
  /// The revealed sidebar's panel: a shadow around a lighter material.
  let revealedPanel = RevealedSidebarPanel()
  /// The grip across the panel's trailing edge, which resizes the revealed
  /// sidebar: shown while the panel rests, and hidden while it's away, slides
  /// or docks.
  let revealedEdge = RevealedSidebarEdge()
  /// How far the press that drags the edge was from the panel's trailing
  /// edge, or nil while none does.
  private var edgePressOffset: CGFloat?
  private(set) var reveal: SidebarRevealController?
  private let background = NSVisualEffectView()
  /// The dark sidebar's colour in Dark Mode over the window's material, which
  /// is grey there; clear in Light Mode.
  private let backgroundTint = DynamicFillView(color: SidebarTint.window)
  /// The panel's leading edge from the window's, which slides it in and out.
  private var panelLeading: NSLayoutConstraint?
  private var panelWidth: NSLayoutConstraint?
  private var sidebarEffect: ModelEffect?
  private var appearanceEffect: ModelEffect?
  /// Which collapse or expansion of the sidebar's item, and which slide of
  /// the panel, is the latest: an earlier one's end changes nothing. Each
  /// kind has its own, so a reveal doesn't cancel the end of a collapse.
  private var itemMotion = 0
  private var panelMotion = 0
  /// Whether the panel holds the sidebar while the item expands beneath it,
  /// as a revealed sidebar docks.
  private var isDocking = false
  /// Whether the panel is in, or on its way in.
  private var panelIsIn = false
  /// Whether a page was in full screen when the sidebar was last placed:
  /// leaving it shows the sidebar at once, as `main` did.
  private var wasPageFullscreen = false
  /// The focused pane's guide on each pane's page, below its header, made
  /// once the cards are in the window's content.
  private var focusedPanePins: [[NSLayoutConstraint]] = []
  private var focusedPane: Int?

  /// Edit > Copy URL (Shift+Cmd+C), which reaches the window through the
  /// responder chain.
  var onCopyURL: (() -> Void)?
  var canCopyURL: () -> Bool = { false }

  var pageArea: PageAreaView { split.pageArea.pageArea }
  /// Where the cards go: the page area's `cardGuide`, on the root, for what
  /// shows over the page area, such as the link status.
  let pageAreaGuide = NSLayoutGuide()
  /// The focused pane's page: its card below the header, or the single
  /// page's, for what shows in its corner, as find and the notice.
  let focusedPaneGuide = NSLayoutGuide()

  init(model: BrowserWindowModel, sidebar: SidebarViewController, preferences: SidebarPreferences) {
    self.model = model
    self.sidebar = sidebar
    let pageArea = PageAreaViewController(model: model)
    split = BrowserSplitViewController(
      model: model, sidebar: sidebar, pageArea: pageArea, preferences: preferences)
    overlays = WindowOverlaysView(
      model: model, pageArea: pageArea.pageArea, sidebar: sidebar.view, pageAreaGuide: pageAreaGuide,
      focusedPaneGuide: focusedPaneGuide)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let root = WindowRootView()
    view = root
    root.addLayoutGuide(pageAreaGuide)
    root.addLayoutGuide(focusedPaneGuide)
    background.material = .sidebar
    background.blendingMode = .behindWindow
    background.state = .followsWindowActiveState
    addChild(split)
    // In the order they're drawn: the overlays, which let presses through,
    // above the revealed sidebar and its edge, which are above the page.
    for content in [background, backgroundTint, split.view, revealedPanel, revealedEdge, overlays] {
      root.addSubview(constrained: content)
    }
    var constraints: [NSLayoutConstraint] = []
    for content in [background, backgroundTint, split.view, overlays] {
      constraints += [
        content.leadingAnchor.constraint(equalTo: root.leadingAnchor),
        content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        content.topAnchor.constraint(equalTo: root.topAnchor),
        content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
      ]
    }
    // The revealed sidebar, 5 pt in from the window's edges, as wide as the
    // docked one would be: the chosen width, unless the window has no room
    // for it, and never below the sidebar's own.
    let inset = Metrics.Window.revealedInset
    let leading = revealedPanel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: inset)
    let width = revealedPanel.widthAnchor.constraint(equalToConstant: model.sidebar.width)
    width.priority = BrowserSplitViewController.chosenWidthPriority
    let roomy = revealedPanel.widthAnchor.constraint(
      lessThanOrEqualTo: root.widthAnchor, constant: -inset - PageAreaView.minimumWidth)
    roomy.priority = .init(NSLayoutConstraint.Priority.required.rawValue - 1)
    constraints += [
      leading, width, roomy,
      revealedPanel.widthAnchor.constraint(greaterThanOrEqualToConstant: SidebarState.widthRange.lowerBound),
      revealedPanel.topAnchor.constraint(equalTo: root.topAnchor, constant: inset),
      revealedPanel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -inset),
      // The edge, across the panel's trailing edge and as tall as it.
      revealedEdge.centerXAnchor.constraint(equalTo: revealedPanel.trailingAnchor),
      revealedEdge.topAnchor.constraint(equalTo: revealedPanel.topAnchor),
      revealedEdge.bottomAnchor.constraint(equalTo: revealedPanel.bottomAnchor),
    ]
    NSLayoutConstraint.activate(constraints)
    panelLeading = leading
    panelWidth = width
    revealedPanel.isHidden = true
    revealedEdge.isHidden = true
    revealedEdge.onPress = { [weak self] point in self?.pressRevealedEdge(at: point) }
    revealedEdge.onDrag = { [weak self] point in self?.dragRevealedEdge(to: point) }
    revealedEdge.onRelease = { [weak self] in self?.releaseRevealedEdge() }
    revealedEdge.onDoubleClick = { [weak self] in self?.resetRevealedSidebarWidth() }
    revealedEdge.onStep = { [weak self] step in self?.stepRevealedEdge(by: step) }
    revealedEdge.width = { [weak self] in self?.revealedPanel.frame.width ?? 0 }
    leading.constant = awayConstant
    pageArea.onLayout = { [weak self] in self?.pageAreaDidLayOut() }
    sidebar.itemEdgeInWindow = { [weak self] in
      guard let self, self.split.sidebarHost.holdsSidebar else { return nil }
      return self.pageArea.convert(NSPoint.zero, to: nil).x
    }
    let reveal = SidebarRevealController(model: model, view: root) { [weak self] in
      self?.restingPanelFrame ?? .zero
    }
    self.reveal = reveal
    root.onTrackingAreasChanged = { [weak reveal] in reveal?.trackingAreasChanged() }
    root.onWindowChanged = { [weak reveal] window in reveal?.viewMoved(to: window) }
    root.copyURL = { [weak self] in self?.onCopyURL?() }
    root.canCopyURL = { [weak self] in self?.canCopyURL() ?? false }
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.needsUpdateConstraints = true
    appearanceEffect = ModelEffect { [weak self] in self?.updateMaterial() }
    sidebarEffect = ModelEffect { [weak self] in self?.updateSidebar() }
  }

  /// The window controls follow the sidebar's item, whose edge the page
  /// area starts at.
  private func pageAreaDidLayOut() {
    if split.sidebarHost.holdsSidebar { sidebar.placeWindowControls() }
  }

  // MARK: The overlays' guides

  /// The page area's guide, and the focused pane's on the pane the model
  /// focuses: the leading one, but in a split whose trailing pane has the
  /// focus, which is also the one a page in full screen from it fills.
  override func updateViewConstraints() {
    let focused = model.shownSplit?.focusedIndex == 1 ? 1 : 0
    pinGuides()
    if focused != focusedPane, focusedPanePins.count == 2 {
      if let focusedPane { NSLayoutConstraint.deactivate(focusedPanePins[focusedPane]) }
      NSLayoutConstraint.activate(focusedPanePins[focused])
      focusedPane = focused
    }
    super.updateViewConstraints()
  }

  /// Makes the guides' constraints once the cards are in the root view.
  private func pinGuides() {
    let area = pageArea
    guard focusedPanePins.isEmpty, area.card.isDescendant(of: view), area.secondCard.isDescendant(of: view) else {
      return
    }
    func pin(_ guide: NSLayoutGuide, to other: NSLayoutGuide) -> [NSLayoutConstraint] {
      [
        guide.leadingAnchor.constraint(equalTo: other.leadingAnchor),
        guide.trailingAnchor.constraint(equalTo: other.trailingAnchor),
        guide.topAnchor.constraint(equalTo: other.topAnchor),
        guide.bottomAnchor.constraint(equalTo: other.bottomAnchor),
      ]
    }
    NSLayoutConstraint.activate(pin(pageAreaGuide, to: area.cardGuide))
    focusedPanePins = [area.card, area.secondCard].map { card in
      [
        focusedPaneGuide.leadingAnchor.constraint(equalTo: card.leadingAnchor),
        focusedPaneGuide.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        focusedPaneGuide.topAnchor.constraint(equalTo: card.surface.topAnchor),
        focusedPaneGuide.bottomAnchor.constraint(equalTo: card.bottomAnchor),
      ]
    }
  }

  override func viewDidLayout() {
    super.viewDidLayout()
    reveal?.updateTracking()
    // The panel's place changes without its size: its window controls move
    // from here.
    if !split.sidebarHost.holdsSidebar { sidebar.placeWindowControls() }
    if !revealedEdge.isHidden {
      let width = revealedPanel.frame.width
      revealedEdge.update(
        canNarrow: width > revealedEdgePlacement(at: 0).shown,
        canWiden: width < revealedEdgePlacement(at: .greatestFiniteMagnitude).shown)
    }
  }

  /// In full screen there's no desktop behind the window to blend with, and
  /// macOS redraws the behind-window material darker for about a second
  /// whenever the sidebar redraws, as on hover. An opaque fill of the
  /// material's usual colour covers it there. In page full screen the page
  /// covers everything.
  private func updateMaterial() {
    backgroundTint.color = model.isWindowFullscreen ? SidebarTint.fullScreen : SidebarTint.window
    let bare = model.isPageFullscreen
    background.isHidden = bare
    backgroundTint.isHidden = bare
  }

  // MARK: The sidebar's place

  /// The panel's leading constant while it's out of the window, its shadow
  /// included.
  private var awayConstant: CGFloat {
    -(panelWidth?.constant ?? model.sidebar.width) - 2 * Metrics.Window.revealedInset - 20
  }

  /// Where the revealed sidebar rests, in the root view's coordinates.
  private var restingPanelFrame: CGRect {
    let inset = Metrics.Window.revealedInset
    let width = revealedPanel.frame.width > 0 ? revealedPanel.frame.width : model.sidebar.width
    return CGRect(x: inset, y: inset, width: width, height: max(0, view.bounds.height - 2 * inset))
  }

  /// Whether Reduce Motion is on: the system's setting, which tests replace
  /// to run both paths on any Mac.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// Whether the sidebar's motions animate: not before the window shows, nor
  /// in page full screen, nor with Reduce Motion on.
  private var animates: Bool {
    view.window?.isVisible == true && !model.isPageFullscreen && !reducesMotion()
  }

  /// Puts the sidebar where the model says, a turn after it changes.
  private func updateSidebar() {
    let state = model.sidebar
    let pageFullscreen = model.isPageFullscreen
    panelWidth?.constant = state.width
    let docked = !state.isHidden && !pageFullscreen
    let revealed = state.isHidden && state.isRevealed && !pageFullscreen
    // Held out over a window with no tab, it's in its place at once.
    let slidesIn = model.sidebarHold != .noTab
    let animated = animates && !wasPageFullscreen
    wasPageFullscreen = pageFullscreen
    // What the window lays out meanwhile reads the model too: only the
    // sidebar's state above runs this again. Still in this turn.
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      if docked {
        if !self.split.sidebarHost.holdsSidebar {
          self.dock(animated: animated)
        } else {
          self.setCollapsed(false, animated: animated)
        }
      } else {
        self.setCollapsed(true, animated: animated)
        if revealed {
          self.slidePanelIn(animated: animated && slidesIn)
        } else {
          self.slidePanelOut(animated: animated)
        }
      }
    }
  }

  /// Collapses or expands the item with the sidebar in it, which slides
  /// with the item's edge meanwhile at the width it has docked.
  /// Without animation, it also ends a motion under way towards the same
  /// state, as when a page enters full screen while the sidebar collapses.
  private func setCollapsed(_ collapsed: Bool, animated: Bool) {
    guard split.isSidebarCollapsed != collapsed || (!animated && split.isSidebarMoving) else { return }
    itemMotion += 1
    let current = itemMotion
    let host = split.sidebarHost
    let width = collapsed ? host.view.frame.width : split.expandedSidebarWidth
    host.holdSidebarWidth(width > 0 ? width : split.expandedSidebarWidth)
    split.setSidebarCollapsed(collapsed, animated: animated) { [weak self] in
      guard let self, self.itemMotion == current else { return }
      if !collapsed { host.holdSidebarWidth(nil) }
      self.sidebar.placeWindowControls()
    }
  }

  /// A revealed sidebar docks where it is: the item expands beneath the
  /// panel, the page narrowing under it, and the sidebar moves to the item
  /// once it's there.
  private func dock(animated: Bool) {
    guard !isDocking else { return }
    isDocking = true
    revealedEdge.isHidden = true
    if !panelIsIn {
      // Sliding away: it docks where it's revealed, and stops sliding.
      panelIsIn = true
      panelMotion += 1
      movePanel(to: Metrics.Window.revealedInset, animated: animated, completion: nil)
    }
    itemMotion += 1
    let current = itemMotion
    split.setSidebarCollapsed(false, animated: animated) { [weak self] in
      guard let self, self.itemMotion == current else { return }
      self.isDocking = false
      self.hidePanel()
      self.split.sidebarHost.attachSidebar()
      self.view.layoutSubtreeIfNeeded()
      self.sidebar.placeWindowControls()
    }
  }

  /// Moves the sidebar into the panel and slides the panel in: from outside
  /// the window, or, while it slides away, from where it is.
  private func slidePanelIn(animated: Bool) {
    guard !panelIsIn else { return }
    panelIsIn = true
    // A slide away under way ends here, without giving the sidebar back.
    panelMotion += 1
    if split.sidebarHost.holdsSidebar {
      split.sidebarHost.detachSidebar()
      addChild(sidebar)
      revealedPanel.hold(sidebar.view)
    }
    if revealedPanel.isHidden {
      revealedPanel.isHidden = false
      panelLeading?.constant = awayConstant
      view.layoutSubtreeIfNeeded()
    }
    let current = panelMotion
    movePanel(to: Metrics.Window.revealedInset, animated: animated) { [weak self] in
      // The edge shows once the panel rests where its cursor rectangle is.
      guard let self, self.panelMotion == current, self.panelIsIn, !self.isDocking else { return }
      self.revealedEdge.isHidden = false
      self.revealedPanel.updateAllTrackingAreas()
    }
  }

  /// Slides the panel out, and gives the sidebar back to the collapsed item
  /// once it's gone. Without animation, as when a page enters full screen,
  /// it also ends a slide away under way, at once.
  private func slidePanelOut(animated: Bool) {
    let isSliding = !revealedPanel.isHidden && !panelIsIn && !isDocking
    guard panelIsIn || isDocking || (!animated && isSliding) else { return }
    if isDocking {
      // Page full screen while a revealed sidebar docks.
      isDocking = false
    }
    panelIsIn = false
    revealedEdge.isHidden = true
    panelMotion += 1
    let current = panelMotion
    movePanel(to: awayConstant, animated: animated) { [weak self] in
      guard let self, self.panelMotion == current else { return }
      self.hidePanel()
      self.split.sidebarHost.attachSidebar()
      self.sidebar.placeWindowControls()
    }
  }

  private func hidePanel() {
    panelIsIn = false
    revealedPanel.isHidden = true
    revealedEdge.isHidden = true
    panelLeading?.constant = awayConstant
  }

  // MARK: The revealed sidebar's edge

  /// Where the revealed edge goes for a sidebar asked to be `width` wide,
  /// and what that chooses: the docked divider's placement, with the same
  /// limits, in the room the panel has, which is the root's width less the
  /// panel's inset. So the widest it gives is what the panel's own
  /// constraint allows beside the page's minimum, and an edge held there
  /// chooses nothing.
  private func revealedEdgePlacement(at width: CGFloat) -> BrowserSplitViewController.DividerPlacement {
    BrowserSplitViewController.placement(
      forDividerAt: width, chosen: model.sidebar.width, limits: split.sidebarWidthLimits,
      splitWidth: view.bounds.width - Metrics.Window.revealedInset, pageMinimum: PageAreaView.minimumWidth)
  }

  /// Moves the revealed edge to a sidebar `width` wide: the model takes what
  /// that chooses, and the panel's width follows here, as the split view's
  /// delegate sets the docked one's, rather than a turn later.
  private func placeRevealedEdge(at width: CGFloat) {
    let placement = revealedEdgePlacement(at: width)
    split.choose(placement)
    panelWidth?.constant = placement.chosen
  }

  /// A press on the revealed edge, at `point` in the window: the sidebar
  /// stays revealed until its release, wherever the pointer goes.
  func pressRevealedEdge(at point: NSPoint) {
    edgePressOffset = view.convert(point, from: nil).x - revealedPanel.frame.maxX
    reveal?.isHeld = true
  }

  /// The press dragged to `point` in the window: the width the pointer asks
  /// for is its place less where the press was on the edge, less the panel's
  /// inset.
  func dragRevealedEdge(to point: NSPoint) {
    guard let edgePressOffset else { return }
    placeRevealedEdge(at: view.convert(point, from: nil).x - edgePressOffset - Metrics.Window.revealedInset)
  }

  /// The release: a drag that moved stores its width, and the sidebar stays
  /// or slides out by where the pointer now is, against the area around the
  /// panel as the drag left it.
  func releaseRevealedEdge() {
    guard edgePressOffset != nil else { return }
    edgePressOffset = nil
    split.storeMovedWidth()
    view.layoutSubtreeIfNeeded()
    reveal?.isHeld = false
  }

  /// A double-click on the revealed edge: the default width, stored at once.
  func resetRevealedSidebarWidth() {
    split.resetSidebarWidth()
    panelWidth?.constant = model.sidebar.width
  }

  /// One of VoiceOver's steps of the revealed edge, chosen and stored as the
  /// docked splitter's are.
  func stepRevealedEdge(by step: CGFloat) {
    // From the width the panel has now, not the one it last laid out at.
    view.layoutSubtreeIfNeeded()
    placeRevealedEdge(at: revealedPanel.frame.width + step)
    split.storeMovedWidth()
  }

  /// The panel's slide out. Tests lengthen it and the slide in, so a slide
  /// they start is still under way on any machine.
  static var panelSlideDuration: TimeInterval = 0.15
  /// The panel's slide in, fitted to Arc's frame by frame with
  /// `tests/probe/tools/reveal.swift --trace`: quicker than `easeOut` at
  /// first, so half the sidebar shows by its second frame.
  static var panelRevealDuration: TimeInterval = 0.12
  static let panelRevealTiming = CAMediaTimingFunction(controlPoints: 0.25, 0.46, 0.45, 0.94)

  private func movePanel(to constant: CGFloat, animated: Bool, completion: (@MainActor () -> Void)?) {
    guard let panelLeading else { return }
    guard animated else {
      panelLeading.constant = constant
      view.layoutSubtreeIfNeeded()
      completion?()
      return
    }
    let slidesIn = panelIsIn
    WindowMotion.run({ context in
      context.duration = slidesIn ? Self.panelRevealDuration : Self.panelSlideDuration
      context.timingFunction = slidesIn ? Self.panelRevealTiming : CAMediaTimingFunction(name: .easeOut)
      context.allowsImplicitAnimation = true
      panelLeading.animator().constant = constant
      view.layoutSubtreeIfNeeded()
    }) {
      completion?()
    }
  }
}

/// An animation group of the window's whose end is certain: its
/// completion runs once, when AppKit's group ends or at a deadline after
/// it should have, whichever comes first. A split view's collapse ends with
/// what Core Animation draws, so a window out of sight might never see it,
/// and a dock or an expansion would stay unfinished.
enum WindowMotion {
  /// Well past AppKit's own 0.25 s, and the panel's 0.15 s. Tests lengthen
  /// it, as they do the panel's slide.
  static var deadline: TimeInterval = 0.6

  static func run(
    _ changes: (NSAnimationContext) -> Void, completion: @escaping @MainActor () -> Void
  ) {
    let end = Once(completion)
    NSAnimationContext.runAnimationGroup(changes) {
      MainActor.assumeIsolated { end.run() }
    }
    // On the run loop, in its common modes: also during a drag or a live
    // resize.
    let timer = Timer(timeInterval: deadline, repeats: false) { _ in
      MainActor.assumeIsolated { end.run() }
    }
    RunLoop.main.add(timer, forMode: .common)
  }

  /// A block that runs the first time it's asked to, and never again.
  @MainActor
  private final class Once {
    private var block: (@MainActor () -> Void)?

    init(_ block: @escaping @MainActor () -> Void) {
      self.block = block
    }

    func run() {
      let block = self.block
      self.block = nil
      block?()
    }
  }
}

/// The root view controller's view: it forwards the tracking areas and the
/// window to the reveal, and answers Edit > Copy URL.
final class WindowRootView: NSView {
  var onTrackingAreasChanged: (() -> Void)?
  var onWindowChanged: ((NSWindow?) -> Void)?
  var copyURL: (() -> Void)?
  var canCopyURL: () -> Bool = { false }

  override var isFlipped: Bool { true }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    onTrackingAreasChanged?()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil { onWindowChanged?(window) }
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow == nil { onWindowChanged?(nil) }
  }

  /// Edit > Copy URL (Shift+Cmd+C), which reaches the window through the
  /// responder chain.
  @objc func copyCurrentURL(_ sender: Any?) {
    copyURL?()
  }
}

extension WindowRootView: NSMenuItemValidation {
  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    menuItem.action == #selector(copyCurrentURL(_:)) ? canCopyURL() : true
  }
}

/// The hidden sidebar's panel while it floats over the page: a shadow around
/// a lighter material with a hairline edge, and the sidebar over it.
final class RevealedSidebarPanel: NSView {
  private let background = NSVisualEffectView()
  /// Over the material, so it's less translucent than a popover.
  private let tint = DynamicFillView(color: SidebarTint.revealed)
  static let cornerRadius: CGFloat = 10

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    castShadow(opacity: 0.22, radius: 8, offset: CGSize(width: 0, height: -2))
    background.material = .popover
    background.blendingMode = .withinWindow
    background.state = .active
    background.wantsLayer = true
    background.layer?.cornerRadius = Self.cornerRadius
    background.layer?.cornerCurve = .continuous
    background.layer?.masksToBounds = true
    background.layer?.borderWidth = 1
    addSubview(constrained: background)
    background.addSubview(constrained: tint)
    NSLayoutConstraint.activate(Self.pin(background, to: self) + Self.pin(tint, to: background))
    updateBorder()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Holds the sidebar's view over the material, at the panel's edges.
  func hold(_ sidebar: NSView) {
    addSubview(constrained: sidebar)
    NSLayoutConstraint.activate(Self.pin(sidebar, to: self))
  }

  /// Has every view in the panel follow where the panel came to rest. AppKit
  /// doesn't ask them to while the pointer is outside the window, as when it
  /// reveals the sidebar from beside it, nor as the pointer then comes in:
  /// they would keep the empty areas they had outside the window, and nothing
  /// in the sidebar would hover. `invalidateCursorRects(for:)` and
  /// `resetCursorRects()` don't make AppKit ask either.
  func updateAllTrackingAreas() {
    func update(_ view: NSView) {
      view.updateTrackingAreas()
      view.subviews.forEach(update)
    }
    update(self)
  }

  private static func pin(_ view: NSView, to container: NSView) -> [NSLayoutConstraint] {
    [
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      view.topAnchor.constraint(equalTo: container.topAnchor),
      view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ]
  }

  override func layout() {
    super.layout()
    layer?.shadowPath = CGPath(
      roundedRect: bounds, cornerWidth: Self.cornerRadius, cornerHeight: Self.cornerRadius, transform: nil)
  }

  /// The edge: a light hairline, darker in Dark Mode, where a light one
  /// stands out.
  private func updateBorder() {
    let isDark = effectiveAppearance.isDark
    background.layer?.borderColor = NSColor.white.withAlphaComponent(isDark ? 0.12 : 0.35).cgColor
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBorder()
  }
}

/// `NSEvent` monitors that are removed when the holder goes, however its
/// view is released, as well as when asked. Not tied to the main actor, so its
/// `deinit` can remove them.
nonisolated final class EventMonitors {
  private var monitors: [Any] = []

  var isEmpty: Bool { monitors.isEmpty }

  func add(_ monitor: Any?) {
    if let monitor {
      monitors.append(monitor)
    }
  }

  func removeAll() {
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
  }

  deinit {
    removeAll()
  }
}

/// Catches clicks outside the command bar, without dimming the page.
final class ClickCatcherView: NSView {
  var onClick: (() -> Void)?
  /// Where presses go past it to the views below, in its superview's
  /// coordinates.
  var passesThrough: (NSPoint) -> Bool = { _ in false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    passesThrough(point) ? nil : super.hitTest(point)
  }

  override func mouseDown(with event: NSEvent) {
    onClick?()
  }
}

/// A view filled with a colour that follows the appearance, such as a
/// translucent window background over a material.
final class DynamicFillView: NSView {
  var color: NSColor {
    didSet {
      if color != oldValue { needsDisplay = true }
    }
  }

  init(color: NSColor) {
    self.color = color
    super.init(frame: .zero)
    wantsLayer = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var wantsUpdateLayer: Bool { true }

  override func updateLayer() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = color.cgColor
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }
}

/// The fills over the sidebar's materials.
enum SidebarTint {
  /// The dark sidebar: macOS's dark window background, a neutral grey lighter
  /// than Arc's sidebar. Opaque: any translucency lets the desktop behind the
  /// window lighten it. Resolved for Dark Mode here, since it's also mixed
  /// into other colours (`FolderIconView`), whatever the current appearance.
  static let dark = NSColor.windowBackgroundColor.faded(1, in: NSAppearance(named: .darkAqua) ?? .currentDrawing())

  /// Over the window's material: nothing in Light Mode, `dark` in Dark
  /// Mode, including incognito windows.
  static let window = NSColor(name: nil) { appearance in
    appearance.isDark ? dark : .clear
  }

  /// Over the window's material in full screen: `dark` in Dark Mode,
  /// and in Light Mode the material's usual colour, (235, 236, 235) as
  /// measured, made opaque.
  static let fullScreen = NSColor(name: nil) { appearance in
    appearance.isDark ? dark : NSColor(srgbRed: 233 / 255, green: 234 / 255, blue: 233 / 255, alpha: 1)
  }

  /// Over the revealed sidebar's lighter material, so it's less see-through.
  static let revealed = NSColor(name: nil) { appearance in
    appearance.isDark ? dark : NSColor.windowBackgroundColor.withAlphaComponent(0.55)
  }
}

extension NSAppearance {
  var isDark: Bool {
    bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { [.darkAqua, .vibrantDark].contains($0) } ?? false
  }
}
