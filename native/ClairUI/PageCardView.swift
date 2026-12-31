// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A pane's card, which holds its page: rounded corners from a masked
/// container, and a soft shadow from the outer layer, since a masked layer
/// can't cast one. The header runs across its top while the window shows it,
/// and the page's surface fills the rest: the page, its DevTools, infobars,
/// new tab page and crashed view.
///
/// While a Peek shows, the surface holds the parent's page, shrunk a little
/// and washed out, under a click catcher that closes the Peek; the Peek's
/// page, with its DevTools, infobars and crashed view, is in the card's
/// `peek`, which the page area places above both panes.
///
/// Laid out by constraints. The card reads nothing from the model: its
/// pane's view controller sets what it shows (`PaneViewController`).
final class PageCardView: NSView {
  static let cornerRadius: CGFloat = 8

  /// Holds the header and the surface, masked to the card's corners: the
  /// group VoiceOver and the runtime suite find a pane by.
  let container = FlippedView()
  /// Where the engine's views go: the page, or the parent page behind a
  /// Peek, and Chromium's tab-modal dialogs centre on it.
  let surface = PageSurfaceView()
  /// The Peek's card and buttons, which the page area puts over the page
  /// area, above both panes.
  let peek = PeekView()

  /// The active tab's page: the Peek's while a Peek shows.
  private(set) weak var pageView: NSView?
  /// The page behind the Peek, while one shows.
  private(set) weak var parentPageView: NSView?
  /// The faded still of a page another window took, over the hidden
  /// placeholder tab.
  let stillView = StillView()
  private(set) weak var devToolsView: NSView?
  private var devToolsLayout = DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false)

  /// Holds the container; its layer's sublayer transform shrinks the whole
  /// card, corners and wash included, behind a Peek, as in Arc, without
  /// resizing the page.
  private let cardScaler = FlippedView()
  /// Washes the parent page out toward the window's background.
  private let wash = DynamicFillView(color: PeekWash.color)
  /// Covers the parent page; a click on it closes the Peek.
  let peekClickCatcher = ClickCatcherView()
  /// Arc's line below the toolbar, over the page's top row.
  private let toolbarLine = DynamicFillView(color: ToolbarFill.line)
  /// The surface's top at the container's, while no header shows.
  private var surfaceAtTop: NSLayoutConstraint!
  /// The surface's top at the header's bottom, while it shows.
  private var surfaceBelowHeader: NSLayoutConstraint?

  /// The toolbar across the card's top, while the window shows it: inside the
  /// container, so a Peek shrinks and washes it with the page. As tall as its
  /// controls make it.
  var toolbar: NSView? {
    didSet {
      guard toolbar !== oldValue else { return }
      surfaceBelowHeader?.isActive = false
      surfaceBelowHeader = nil
      if let oldValue, oldValue.superview === container { oldValue.removeFromSuperview() }
      if let toolbar {
        container.addSubview(constrained: toolbar, positioned: .below, relativeTo: toolbarLine)
        (toolbar as? PageHeaderView)?.line = toolbarLine
        NSLayoutConstraint.activate(Self.header(toolbar, in: container))
        surfaceBelowHeader = surface.topAnchor.constraint(equalTo: toolbar.bottomAnchor)
      }
      updateHeader()
    }
  }
  /// The Peek's own toolbar, across the top of its card.
  var peekToolbar: NSView? {
    get { peek.toolbar }
    set { peek.toolbar = newValue }
  }
  /// Whether the card shows its toolbar.
  var showsToolbar = false {
    didSet { if showsToolbar != oldValue { updateHeader() } }
  }
  /// Whether the Peek shows its own.
  var peekShowsToolbar = false {
    didSet { if peekShowsToolbar != oldValue { updateHeader() } }
  }

  /// The Peek's buttons, beside its top-trailing corner.
  var peekControls: PeekControlsView? {
    get { peek.controls }
    set { peek.controls = newValue }
  }
  /// Called when the Confirm pill should grow over the Peek (true) or beside
  /// the buttons, as the room beside them changes.
  var onConfirmDirectionChange: ((Bool) -> Void)? {
    get { peek.onConfirmDirectionChange }
    set { peek.onConfirmDirectionChange = newValue }
  }

  /// Whether a Peek shows over its parent.
  var isPeeking: Bool { parentPageView != nil }

  /// The 2 pt ring of the focused pane, in the accent colour, and in Dark
  /// Mode the glow around it. Both fade out while a Peek of the pane's shows,
  /// as in Arc.
  var showsFocusRing = false {
    didSet {
      if showsFocusRing != oldValue { updateFocusRing() }
    }
  }
  /// Whether a tab dragged over the pane would replace its page: the ring
  /// says so, behind a Peek of the pane's too.
  var isDropTarget = false {
    didSet {
      if isDropTarget != oldValue { updateFocusRing() }
    }
  }
  /// The focused pane's glow in Dark Mode, a white shadow around the card and
  /// under it.
  let glow = CALayer()
  private static let glowOpacity: Float = 0.46
  private static let glowRadius: CGFloat = 6.5
  /// Whether another page shares the card's tab, which draws the yellow
  /// border around it, but in page full screen.
  var isShared = false {
    didSet { if isShared != oldValue { updateSharedBorder() } }
  }
  /// The border, made when a tab is first shared here. It shrinks with the
  /// card behind a Peek.
  private(set) var sharedBorder: SharedTabBorderView?

  private func updateSharedBorder() {
    SharedTabBorderView.show(
      isShared && !isBare, &sharedBorder, over: container, in: cardScaler, cornerRadius: cornerRadius)
  }

  /// The surface that holds the active page, its DevTools and infobars, and
  /// where Chromium's tab-modal dialogs centre: the Peek's while a Peek
  /// shows.
  var activeContainer: PageSurfaceView { isPeeking ? peek.surface : surface }

  /// The tab's infobars, above the page, while it has any.
  private(set) var infobarView: InfobarsView? {
    didSet { if infobarView !== oldValue { distributeSurfaceViews() } }
  }

  /// Clair's new tab page, over a new tab page's empty web page: directly
  /// above the page, below the infobars and the crashed view, with the page's
  /// frame. The page stays visible beneath it, so it keeps the keyboard.
  var newTabPageView: NSView? {
    didSet { if newTabPageView !== oldValue { distributeSurfaceViews() } }
  }

  /// The crashed-page view, in place of the page.
  private(set) var crashedView: CrashedPageView? {
    didSet { if crashedView !== oldValue { distributeSurfaceViews() } }
  }

  /// Shows `tab`'s infobars and crashed page, or none without a tab, in
  /// views that update in place.
  func showOverlays(of tab: (any ClairTab)?, actions: (any OverlayActions)?) {
    if let tab, !tab.infobars.isEmpty {
      let view = infobarView ?? InfobarsView(actions: actions)
      view.show(tab.infobars, of: tab.tabID)
      infobarView = view
      activeContainer.needsLayout = true
    } else {
      infobarView = nil
    }
    if let tab, tab.isCrashed {
      if let crashedView {
        crashedView.tabID = tab.tabID
      } else {
        crashedView = CrashedPageView(tabID: tab.tabID, actions: actions)
      }
    } else {
      crashedView = nil
    }
  }

  /// Whether the card shows the page alone, as in page full screen: no corners
  /// or shadow.
  var isBare = false {
    didSet {
      guard isBare != oldValue else { return }
      updateAppearance()
      updateHeader()
      updateSharedBorder()
    }
  }

  /// How much of the card's edge shows, its rounded corners and its shadow:
  /// all of it at 1, in its margins, and none at 0, where the card fills the
  /// screen (`CardMargins`).
  var edgeShown: CGFloat = 1 {
    didSet {
      guard edgeShown != oldValue else { return }
      updateAppearance()
      updateSharedBorder()
    }
  }

  /// The card's corners as it shows now.
  private var cornerRadius: CGFloat { isBare ? 0 : Self.cornerRadius * edgeShown }

  /// Where and when the last left press in the card was, which a new Peek
  /// grows from.
  private var lastPress: (point: CGPoint, time: TimeInterval)?
  nonisolated(unsafe) private var pressMonitor: Any?
  /// Where the shown Peek grew from, in the card's coordinates, which it
  /// shrinks back to.
  private var peekOrigin: CGPoint?
  /// The Peek about to close, as it shows, for its card to shrink away with.
  private var peekPicture: CALayer?

  /// The pane the card shows while split, for its accessibility identifier:
  /// `clair.pane.N`, or `clair.card` outside a split.
  var paneIndex: Int? {
    didSet {
      if paneIndex != oldValue {
        container.setAccessibilityIdentifier(paneIndex.map { "clair.pane.\($0)" } ?? "clair.card")
      }
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    container.wantsLayer = true
    container.layer?.masksToBounds = true
    container.layer?.cornerCurve = .continuous
    container.setAccessibilityElement(true)
    container.setAccessibilityRole(.group)
    container.setAccessibilityLabel(
      String(localized: "Page", bundle: #bundle, comment: "VoiceOver label of the card that holds the web page."))
    container.setAccessibilityIdentifier("clair.card")
    stillView.isHidden = true
    glow.shadowColor = .white
    glow.shadowOpacity = Self.glowOpacity
    glow.shadowRadius = Self.glowRadius
    glow.shadowOffset = .zero
    layer?.addSublayer(glow)
    cardScaler.wantsLayer = true
    addSubview(constrained: cardScaler)
    cardScaler.addSubview(constrained: container)
    // In the order they're drawn: the page, the header and its line over
    // the page's top row, then the wash and the click catcher behind a Peek.
    for view in [surface, toolbarLine, wash, peekClickCatcher] {
      container.addSubview(constrained: view)
    }
    surfaceAtTop = surface.topAnchor.constraint(equalTo: container.topAnchor)
    let pins: [NSLayoutConstraint] =
      Self.pin(cardScaler, to: self) + Self.pin(container, to: cardScaler) + Self.pin(wash, to: container)
      + Self.pin(peekClickCatcher, to: container)
    NSLayoutConstraint.activate(
      pins + [
        surfaceAtTop,
        surface.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        surface.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        surface.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        toolbarLine.topAnchor.constraint(equalTo: surface.topAnchor),
        toolbarLine.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        toolbarLine.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        toolbarLine.heightAnchor.constraint(equalToConstant: 1),
      ])
    updatePeekVisibility()
    updateAppearance()
    updateHeader()
    updatePeekBacking()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  deinit {
    if let pressMonitor {
      NSEvent.removeMonitor(pressMonitor)
    }
  }

  override var isFlipped: Bool { true }

  /// The panes' split view wraps each pane in a view of its own, which
  /// clips: the card's shadow, which falls into the gap and the page area's
  /// margins as on `main`, would end at the pane's edge. The split view
  /// turns the clipping back on as a pane expands (seen in a unit test), so
  /// each layout turns it off: the pane's view and the split view's
  /// wrapper around it.
  private func unclipWrapper() {
    guard let pane = superview, let wrapper = pane.superview, wrapper.superview is NSSplitView else { return }
    for view in [pane, wrapper] {
      if view.clipsToBounds { view.clipsToBounds = false }
      if view.layer?.masksToBounds == true { view.layer?.masksToBounds = false }
    }
    // The glow falls on the window around the panes, not on the other pane.
    let depth: CGFloat = glow.isHidden ? 0 : -1
    if let layer = wrapper.layer, layer.zPosition != depth { layer.zPosition = depth }
  }

  /// `view` pinned to `container`'s edges.
  static func pin(_ view: NSView, to container: NSView) -> [NSLayoutConstraint] {
    [
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      view.topAnchor.constraint(equalTo: container.topAnchor),
      view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ]
  }

  /// A header across `container`'s top, as tall as it makes itself.
  static func header(_ view: NSView, in container: NSView) -> [NSLayoutConstraint] {
    [
      view.topAnchor.constraint(equalTo: container.topAnchor),
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ]
  }

  /// Puts a surface's top below its header while it shows, or at its
  /// container's top: the one turned off first, so the two never hold at
  /// once.
  static func place(
    surfaceAtTop: NSLayoutConstraint, belowHeader: NSLayoutConstraint?, showsHeader: Bool
  ) {
    if showsHeader, let belowHeader {
      surfaceAtTop.isActive = false
      belowHeader.isActive = true
    } else {
      belowHeader?.isActive = false
      surfaceAtTop.isActive = true
    }
  }

  /// Shows the header and its line, or hides both and gives the page their
  /// room. Hidden, they leave the accessibility tree, so the sidebar's
  /// controls are the only ones it finds.
  private func updateHeader() {
    let shows = showsToolbar && !isBare
    Self.place(surfaceAtTop: surfaceAtTop, belowHeader: surfaceBelowHeader, showsHeader: shows && toolbar != nil)
    toolbar?.isHidden = !shows
    toolbarLine.isHidden = !shows || toolbar == nil
    peek.showsToolbar = peekShowsToolbar && !isBare
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updatePeekBacking()
    updateFocusRing()
  }

  private func updateFocusRing() {
    container.layer?.borderColor = focusRingColor(peeking: isPeeking)
    container.layer?.borderWidth = showsFocusRing && !isBare ? 2 : 0
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    glow.isHidden = !(showsFocusRing && !isBare && effectiveAppearance.isDark)
    glow.opacity = Float(ringAlpha(peeking: isPeeking) * edgeShown)
    CATransaction.commit()
    needsLayout = true
  }

  /// How much of the ring and its glow shows, behind a Peek or not.
  private func ringAlpha(peeking: Bool) -> CGFloat { peeking && !isDropTarget ? 0 : 1 }

  /// The ring's colour: the accent, or nothing of it behind a Peek. The ring
  /// is the container's border, which is drawn over the wash, so the wash
  /// can't fade it.
  private func focusRingColor(peeking: Bool) -> CGColor? {
    var color: CGColor?
    effectiveAppearance.performAsCurrentDrawingAppearance {
      color = NSColor.controlAccentColor.withAlphaComponent(ringAlpha(peeking: peeking)).cgColor
    }
    return color
  }

  /// Fades the ring and its glow out as a Peek opens, or back in as it
  /// closes.
  private func animateFocusRing(duration: TimeInterval, timing: CAMediaTimingFunction) {
    guard let layer = container.layer, layer.borderWidth > 0 else { return }
    let fade = CABasicAnimation(keyPath: "borderColor")
    fade.fromValue = focusRingColor(peeking: !isPeeking)
    fade.toValue = layer.borderColor
    fade.duration = duration
    fade.timingFunction = timing
    layer.add(fade, forKey: "peekRing")
    guard !glow.isHidden else { return }
    self.fade(glow, from: Float(ringAlpha(peeking: !isPeeking)), to: glow.opacity, duration: duration, timing: timing)
  }

  /// The card is the page's background colour under the page, so before a
  /// page's view arrives, as when a window opens on a new tab page, it
  /// looks like a blank page rather than a dimmed still. The Peek's card is
  /// too (`PeekView`).
  private func updatePeekBacking() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      container.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    }
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if let pressMonitor {
      NSEvent.removeMonitor(pressMonitor)
      self.pressMonitor = nil
    }
    guard window != nil else { return }
    // Records where a press lands without taking it from the page.
    pressMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
      MainActor.assumeIsolated { self?.recordPress(event) }
      return event
    }
  }

  private func recordPress(_ event: NSEvent) {
    guard event.window === window else { return }
    let point = convert(event.locationInWindow, from: nil)
    guard bounds.contains(point) else { return }
    lastPress = (point, event.timestamp)
  }

  private func updateAppearance() {
    updateFocusRing()
    container.layer?.cornerRadius = cornerRadius
    // Dark and tight at the card's edge, and barely lower than the card.
    castShadow(opacity: isBare ? 0 : 0.26 * edgeShown, radius: 3.6, offset: CGSize(width: 0, height: -0.8))
    needsLayout = true
  }

  /// Takes out the pages the card holds that aren't among `kept`, before
  /// the card changes size for what the window shows next: a page that
  /// leaves keeps the size it had, for when it comes back.
  func removePages(notAmong kept: [NSView]) {
    surface.removePage(unlessAmong: kept)
    peek.surface.removePage(unlessAmong: kept)
  }

  /// Shows `view` as the page, replacing the previous one. Chromium owns the
  /// view; the card only places it.
  func show(page view: NSView?) {
    show(page: view, behind: nil)
  }

  /// What the card shows changes from one tab to another, or a Peek opens,
  /// closes or expands.
  private enum Transition {
    case none, open, close, expand
  }

  /// Shows `view` as the active page, over `parent` in a Peek when there is
  /// one. Opening and closing a Peek animate; switching tabs doesn't.
  func show(page view: NSView?, behind parent: NSView?) {
    let oldPage = pageView
    let oldParent = parentPageView
    guard view !== oldPage || parent !== oldParent else { return }
    layer?.removeAnimation(forKey: Self.swellKey)
    let wasPeeking = oldParent != nil
    let oldPeekFrame = peek.card.frame
    let transition: Transition =
      if parent != nil, !wasPeeking, parent === oldPage, view != nil {
        .open
      } else if parent == nil, wasPeeking, view != nil, view === oldParent {
        .close
      } else if parent == nil, wasPeeking, view != nil, view === oldPage {
        .expand
      } else {
        .none
      }
    pageView = view
    parentPageView = parent
    // The card's surface holds the parent behind a Peek, or the page; the
    // Peek's the Peek's page. A page already in place stays: adding it
    // again blanks it for a frame. One another card has taken since, as
    // when a split's panes swap, is that card's now.
    surface.setPage(parent ?? view)
    peek.surface.setPage(parent == nil ? nil : view)
    distributeSurfaceViews()
    updatePeekVisibility()
    needsLayout = true
    // The Peek is the page area's, beside the card's own views.
    (peek.superview ?? self).layoutSubtreeIfNeeded()
    layoutSubtreeIfNeeded()

    switch transition {
    case .open:
      animateOpening()
    case .close:
      animateClosing(from: oldPeekFrame)
    case .expand:
      peekOrigin = nil
      swell()
    case .none:
      peekOrigin = isPeeking ? peekOrigin : nil
    }
    // A closing Peek's is in what shrinks away by now.
    if transition != .close { peekPicture?.removeFromSuperlayer() }
    peekPicture = nil
  }

  /// The Peek is about to close, `page` being its page as it shows, or nil
  /// without a copy of it.
  func peekWillClose(page: NSImage?) {
    guard isPeeking else { return }
    peekPicture?.removeFromSuperlayer()
    let picture = peek.picture(page: page)
    peekPicture = picture
    // Over the page at once, on the screen before the page's view goes: that
    // goes blank as its page does, without waiting for the card to change.
    peek.container.layer?.addSublayer(picture)
    CATransaction.flush()
  }

  /// Puts DevTools, the infobars, the new tab page and the crashed view in
  /// the active surface, the Peek's or the card's, and takes them from the
  /// other.
  private func distributeSurfaceViews() {
    let active = activeContainer
    let other = isPeeking ? surface : peek.surface
    active.setDevTools(devToolsView, layout: devToolsLayout)
    active.setNewTabPage(newTabPageView)
    active.setInfobars(infobarView)
    active.setCrashed(crashedView)
    other.setDevTools(nil, layout: devToolsLayout)
    other.setNewTabPage(nil)
    other.setInfobars(nil)
    other.setCrashed(nil)
  }

  private func updatePeekVisibility() {
    let peeking = isPeeking
    wash.isHidden = !peeking
    peekClickCatcher.isHidden = !peeking
    peek.isShowing = peeking
    updateFocusRing()
    if !peeking {
      cardScaler.layer?.sublayerTransform = CATransform3DIdentity
    }
  }

  /// Shows the faded still, with `image` or as the window's background
  /// alone, or hides it.
  func showStill(_ shows: Bool, image: NSImage?) {
    stillView.image = shows ? image : nil
    stillView.isHidden = !shows
    stillView.setAccessibilityElement(shows)
    // Only in the card while it shows: a hidden view can stay in the
    // accessibility tree. Over the page, under the header and the Peek's
    // wash.
    if shows, stillView.superview == nil {
      container.addSubview(constrained: stillView, positioned: .above, relativeTo: surface)
      NSLayoutConstraint.activate(Self.pin(stillView, to: surface))
    } else if !shows {
      stillView.removeFromSuperview()
    }
  }

  /// Covers `page`, if the card shows it, with `picture` of it, while a
  /// capture scrolls through it, and uncovers any other. Without a picture the
  /// cover is clear, but keeps the user's input from the page all the same.
  func cover(_ page: NSView?, with picture: NSImage?) {
    for surface in [surface, peek.surface] {
      if let page, surface.page === page { surface.showCover(picture) } else { surface.removeCover() }
    }
  }

  /// Whether a cover has the keyboard.
  var coverHasKeyboard: Bool { [surface, peek.surface].contains { $0.cover?.hasKeyboard == true } }

  /// Shows the active tab's docked DevTools, or none.
  func show(devTools view: NSView?, layout: DevToolsLayout) {
    devToolsView = view
    devToolsLayout = layout
    distributeSurfaceViews()
  }

  override func layout() {
    super.layout()
    unclipWrapper()
    // The shadow follows the card, shrunk behind a Peek or not.
    let shadowPath = isBare ? nil : cardShadowPath(peeking: isPeeking)
    layer?.shadowPath = shadowPath
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    glow.frame = bounds
    glow.shadowPath = shadowPath
    CATransaction.commit()
    if isPeeking, let scalerLayer = cardScaler.layer {
      scalerLayer.sublayerTransform = PeekLayout.parentTransform(
        size: cardScaler.bounds.size, anchor: scalerLayer.anchorPoint)
    }
  }

  /// The card's shadow, around the card shrunk behind a Peek or not.
  private func cardShadowPath(peeking: Bool, width: CGFloat? = nil) -> CGPath {
    let card = CGRect(x: 0, y: 0, width: width ?? bounds.width, height: bounds.height)
    let rect = peeking ? PeekLayout.parentFrame(in: card) : card
    return CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
  }

  // MARK: Sliding to another pane's place

  private static let slideKey = "clair.paneSlide"
  private static let slideShadowKey = "clair.paneSlideShadow"

  /// Where the card shows across `view` now: midway through a slide, or its
  /// own frame.
  func shownPlace(in view: NSView) -> (x: CGFloat, width: CGFloat) {
    var place = (x: view.convert(bounds, from: self).minX, width: bounds.width)
    if layer?.animation(forKey: Self.slideKey) != nil,
      let moved = layer?.presentation()?.value(forKeyPath: "transform.translation.x") as? CGFloat
    {
      place.x += moved
    }
    if container.layer?.animation(forKey: Self.slideKey) != nil, let shown = container.layer?.presentation() {
      place.width = shown.bounds.width
    }
    return place
  }

  /// Slides the card from `place` in `view`, where its page was in the other
  /// pane, to its own: the layers alone, so that the page takes its new size
  /// once, clipped or with the card's background beside it on the way.
  /// `isOnTop` puts it over the other pane meanwhile.
  func slide(from place: (x: CGFloat, width: CGFloat), in view: NSView, isOnTop: Bool) {
    guard let layer else { return }
    endSlide()
    let frame = view.convert(bounds, from: self)
    animateSlide(of: layer, "transform.translation.x", from: place.x - frame.minX, to: CGFloat(0))
    // Behind a Peek the card is scaled about its middle, and only moves.
    if abs(place.width - frame.width) >= 1, !isPeeking {
      if let card = container.layer { animateSlide(of: card, "bounds.size.width", from: place.width, to: frame.width) }
      let path = cardShadowPath(peeking: false, width: place.width)
      for caster in [layer, glow] {
        guard let end = caster.shadowPath else { continue }
        animateSlide(of: caster, "shadowPath", from: path, to: end, key: Self.slideShadowKey)
      }
    }
    if isOnTop, let pane = superview?.superview?.layer { animateSlide(of: pane, "zPosition", from: 1, to: 1) }
  }

  /// Puts the card in its place at once, if it slides.
  func endSlide() {
    for layer in [layer, container.layer, glow, superview?.superview?.layer] {
      for key in [Self.slideKey, Self.slideShadowKey] { layer?.removeAnimation(forKey: key) }
    }
  }

  private func animateSlide(of layer: CALayer, _ keyPath: String, from: Any, to: Any, key: String = slideKey) {
    let slide = CABasicAnimation(keyPath: keyPath)
    slide.fromValue = from
    slide.toValue = to
    slide.duration = SplitLogic.slideDuration
    slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
    // A frame can show before the animations begin, and would show their end.
    slide.fillMode = .backwards
    layer.add(slide, forKey: key)
  }

  // MARK: Animation

  private var reduceMotion: Bool {
    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }

  /// The point a new Peek grows from: the last press in the card if it was
  /// recent, as the Shift+click that opened it, or else the card's centre.
  private func growOrigin() -> CGPoint {
    if let lastPress, ProcessInfo.processInfo.systemUptime - lastPress.time < 2 {
      return lastPress.point
    }
    return CGPoint(x: bounds.midX, y: bounds.midY)
  }

  // The grow and shrink transforms take points in the Peek's own top-left
  // coordinates: AppKit places a flipped view's sublayers in them (checked
  // with a 60 fps recording).

  private func animateOpening() {
    let origin = growOrigin()
    peekOrigin = origin
    let card = peek.card
    let views = [card, peek.controls].compactMap { $0 }
    if reduceMotion {
      for view in views { fade(view.layer, from: 0, to: 1, duration: PeekLayout.reducedMotionDuration) }
      fade(wash.layer, from: 0, to: 1, duration: PeekLayout.reducedMotionDuration)
      animateFocusRing(
        duration: PeekLayout.reducedMotionDuration, timing: CAMediaTimingFunction(name: .linear))
      return
    }
    // In the Peek's coordinates, which the page area places over the card.
    let start = peek.convert(origin, from: self)
    // The Peek grows from the click with Arc's ease-out: most of the way at
    // once, then settling; it's opaque within a few frames.
    if let layer = card.layer {
      let grow = CABasicAnimation(keyPath: "transform")
      grow.fromValue = PeekLayout.growTransform(
        from: start, position: layer.position, scale: PeekLayout.startScale)
      grow.toValue = CATransform3DIdentity
      grow.duration = PeekLayout.openDuration
      grow.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
      layer.add(grow, forKey: "peekGrow")
      fade(layer, from: 0, to: 1, duration: 0.05)
    }
    // The buttons ride the Peek's top-trailing corner out, as in Arc.
    if let controls = peek.controls?.layer {
      let corner = CGPoint(x: card.frame.maxX, y: card.frame.minY)
      let shift = 1 - PeekLayout.startScale
      let ride = CABasicAnimation(keyPath: "transform")
      ride.fromValue = CATransform3DMakeTranslation(shift * (start.x - corner.x), shift * (start.y - corner.y), 0)
      ride.toValue = CATransform3DIdentity
      ride.duration = PeekLayout.openDuration
      ride.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
      controls.add(ride, forKey: "peekRide")
      fade(controls, from: 0, to: 1, duration: PeekLayout.openDuration * 0.6)
    }
    // The parent page shrinks and washes out alongside.
    let parentTiming = PeekLayout.timing(PeekLayout.parentTiming)
    fade(wash.layer, from: 0, to: 1, duration: PeekLayout.parentDuration, timing: parentTiming)
    animateFocusRing(duration: PeekLayout.parentDuration, timing: parentTiming)
    if let scaler = cardScaler.layer {
      let shrink = CABasicAnimation(keyPath: "sublayerTransform")
      shrink.fromValue = CATransform3DIdentity
      shrink.toValue = scaler.sublayerTransform
      shrink.duration = PeekLayout.parentDuration
      shrink.timingFunction = parentTiming
      scaler.add(shrink, forKey: "peekParentOpen")
      animateShadow(from: cardShadowPath(peeking: false), duration: PeekLayout.parentDuration, timing: parentTiming)
    }
  }

  /// Moves the card's shadow from `path` to where layout put it.
  private func animateShadow(from path: CGPath, duration: TimeInterval, timing: CAMediaTimingFunction) {
    guard let layer, let target = layer.shadowPath else { return }
    let move = CABasicAnimation(keyPath: "shadowPath")
    move.fromValue = path
    move.toValue = target
    move.duration = duration
    move.timingFunction = timing
    layer.add(move, forKey: "peekShadow")
    glow.add(move, forKey: "peekShadow")
  }

  private func fade(
    _ layer: CALayer?, from: Float, to: Float, duration: TimeInterval,
    timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .linear)
  ) {
    guard let layer else { return }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = from
    fade.toValue = to
    fade.duration = duration
    fade.timingFunction = timing
    layer.add(fade, forKey: "peekFade")
  }

  private static let swellKey = "peekSwell"

  /// Swells the card, its page and shadow with it, and lets it settle, as a
  /// Peek becomes the page it shows.
  func swell() {
    guard !reduceMotion, !isBare, window != nil, let layer else { return }
    let swell = CAKeyframeAnimation(keyPath: "transform")
    let peak = PeekLayout.growTransform(
      from: CGPoint(x: layer.frame.midX, y: layer.frame.midY), position: layer.position, scale: PeekLayout.swellScale)
    swell.values = [CATransform3DIdentity, peak, CATransform3DIdentity]
    swell.keyTimes = [0, NSNumber(value: PeekLayout.swellPeak / PeekLayout.swellDuration), 1]
    swell.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
    swell.duration = PeekLayout.swellDuration
    layer.add(swell, forKey: Self.swellKey)
  }

  /// The Peek's page has gone with its tab, so a picture of its card, or a
  /// plain card where there's none, as when its page closed itself, shrinks
  /// back in its place toward where it grew from, fading out on the way, while
  /// the parent page returns. The ghost card is the Peek's, at the frame the
  /// Peek had, and the ghost wash the card's; both go once the animation ends.
  private func animateClosing(from frame: CGRect) {
    // The Peek grew from a point in the card; the ghost shrinks in the
    // Peek's coordinates, where its frame is.
    let origin = peekOrigin.map { peek.convert($0, from: self) } ?? CGPoint(x: frame.midX, y: frame.midY)
    peekOrigin = nil
    guard !frame.isEmpty else { return }
    let ghost = FlippedView(frame: frame)
    ghost.wantsLayer = true
    ghost.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    ghost.layer?.cornerRadius = PeekLayout.cornerRadius
    ghost.layer?.cornerCurve = .continuous
    ghost.castShadow(opacity: CGFloat(PeekLayout.shadowOpacity), radius: PeekLayout.shadowRadius)
    if let peekPicture { ghost.layer?.addSublayer(peekPicture) }
    peek.addSubview(ghost)
    let wash = DynamicFillView(color: PeekWash.color)
    wash.frame = bounds
    addSubview(wash)
    let parentDuration = reduceMotion ? PeekLayout.reducedMotionDuration : PeekLayout.parentDuration
    let parentTiming = PeekLayout.timing(PeekLayout.parentTiming)
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak ghost, weak wash] in
      MainActor.assumeIsolated {
        ghost?.removeFromSuperview()
        wash?.removeFromSuperview()
      }
    }
    if let layer = ghost.layer {
      layer.opacity = 0
      if reduceMotion {
        fade(layer, from: 1, to: 0, duration: PeekLayout.reducedMotionDuration)
      } else {
        // Opaque for the first third, gone by two thirds of the way.
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.33, 0.66]
        fade.duration = PeekLayout.closeDuration
        // A frame can show before the animations begin, and would show their
        // end: no card.
        fade.fillMode = .backwards
        layer.add(fade, forKey: "peekFade")
        let shrink = CABasicAnimation(keyPath: "transform")
        shrink.fromValue = CATransform3DIdentity
        shrink.toValue = PeekLayout.growTransform(
          from: origin, position: layer.position, scale: PeekLayout.startScale)
        shrink.duration = PeekLayout.closeDuration
        shrink.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
        shrink.fillMode = .backwards
        layer.transform = shrink.toValue as? CATransform3D ?? CATransform3DIdentity
        layer.add(shrink, forKey: "peekShrink")
      }
    }
    if let layer = wash.layer {
      layer.opacity = 0
      fade(layer, from: 1, to: 0, duration: parentDuration, timing: parentTiming)
    }
    animateFocusRing(duration: parentDuration, timing: parentTiming)
    if !reduceMotion, let scaler = cardScaler.layer {
      // The card grows back to its size.
      let grow = CABasicAnimation(keyPath: "sublayerTransform")
      grow.fromValue = PeekLayout.parentTransform(size: cardScaler.bounds.size, anchor: scaler.anchorPoint)
      grow.toValue = CATransform3DIdentity
      grow.duration = parentDuration
      grow.timingFunction = parentTiming
      scaler.add(grow, forKey: "peekParentClose")
      if !isBare {
        animateShadow(from: cardShadowPath(peeking: true), duration: parentDuration, timing: parentTiming)
      }
    }
    CATransaction.commit()
  }
}

/// Where a page and what goes with it lie, in a card or a Peek: the infobars
/// across the top, and below them the engine's views (the page, and docked
/// DevTools), the new tab page over the page and the crashed view over all of
/// it.
///
/// The engine's views keep their autoresizing masks: Clair never adds a
/// constraint to a view the engine made, and sets their frames here, in
/// `layout()`. Clair's own views are placed by constraints: the infobars
/// against the top, as tall as they make themselves, the crashed view against
/// the room below them, and the new tab page against `pageGuide`, the page's
/// frame, which `layout()` sets from DevTools' placement in that room before
/// the views are laid out.
final class PageSurfaceView: NSView {
  /// The page's frame: the room below the infobars, or the part of it
  /// docked DevTools leaves.
  let pageGuide = NSLayoutGuide()
  /// The room below the infobars.
  private let contentGuide = NSLayoutGuide()
  private(set) weak var page: NSView?
  private(set) weak var devTools: NSView?
  private(set) var devToolsLayout = DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false)
  private(set) var infobarView: InfobarsView?
  private(set) var crashedView: CrashedPageView?
  private(set) var newTabPageView: NSView?
  private(set) var cover: PageCoverView?
  /// The room's top at the surface's, while no infobars show; the
  /// infobars' bottom otherwise.
  private var contentTop: NSLayoutConstraint!
  private var pageConstraints: (leading: NSLayoutConstraint, top: NSLayoutConstraint, width: NSLayoutConstraint,
    height: NSLayoutConstraint)!

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    addLayoutGuide(contentGuide)
    addLayoutGuide(pageGuide)
    contentTop = contentGuide.topAnchor.constraint(equalTo: topAnchor)
    pageConstraints = (
      pageGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
      pageGuide.topAnchor.constraint(equalTo: topAnchor),
      pageGuide.widthAnchor.constraint(equalToConstant: 0),
      pageGuide.heightAnchor.constraint(equalToConstant: 0)
    )
    NSLayoutConstraint.activate([
      contentTop,
      contentGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
      contentGuide.trailingAnchor.constraint(equalTo: trailingAnchor),
      contentGuide.bottomAnchor.constraint(equalTo: bottomAnchor),
      pageConstraints.leading, pageConstraints.top, pageConstraints.width, pageConstraints.height,
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows `view` as the page. The previous page goes, unless another
  /// surface has taken it since; a page already here stays where it is.
  func setPage(_ view: NSView?) {
    if view !== page, let page, page.superview === self { page.removeFromSuperview() }
    page = view
    if let view, view.superview !== self {
      // Under the new tab page, the infobars and the crashed view, above
      // DevTools.
      if let devTools, devTools.superview === self {
        addSubview(view, positioned: .above, relativeTo: devTools)
      } else {
        addSubview(view, positioned: .below, relativeTo: nil)
      }
    }
    needsLayout = true
  }

  /// Takes the page out, unless it's among `kept`. `setPage` still says
  /// what the surface shows.
  func removePage(unlessAmong kept: [NSView]) {
    guard let page, page.superview === self, !kept.contains(where: { $0 === page }) else { return }
    page.removeFromSuperview()
  }

  /// Shows docked DevTools, under the page, or none.
  func setDevTools(_ view: NSView?, layout: DevToolsLayout) {
    devToolsLayout = layout
    if view !== devTools, let devTools, devTools.superview === self { devTools.removeFromSuperview() }
    devTools = view
    if let view, view.superview !== self {
      if let page, page.superview === self {
        addSubview(view, positioned: .below, relativeTo: page)
      } else {
        addSubview(view, positioned: .below, relativeTo: nil)
      }
    }
    needsLayout = true
  }

  /// Shows the new tab page directly above the page, or, before the page
  /// arrives, above DevTools or under everything else.
  func setNewTabPage(_ view: NSView?) {
    if view !== newTabPageView, let old = newTabPageView, old.superview === self { old.removeFromSuperview() }
    newTabPageView = view
    guard let view, view.superview !== self else { return }
    view.translatesAutoresizingMaskIntoConstraints = false
    if let page, page.superview === self {
      addSubview(view, positioned: .above, relativeTo: page)
    } else if let devTools, devTools.superview === self {
      addSubview(view, positioned: .above, relativeTo: devTools)
    } else {
      addSubview(view, positioned: .below, relativeTo: nil)
    }
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: pageGuide.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: pageGuide.trailingAnchor),
      view.topAnchor.constraint(equalTo: pageGuide.topAnchor),
      view.bottomAnchor.constraint(equalTo: pageGuide.bottomAnchor),
    ])
  }

  /// Covers the page, with `picture` of it or clear, in its place. The page
  /// keeps its own view and its size.
  func showCover(_ picture: NSImage?) {
    guard let page, page.superview === self else { return removeCover() }
    if let cover {
      if cover.image !== picture { cover.image = picture }
      return
    }
    let view = PageCoverView(over: page, picture: picture)
    cover = view
    view.translatesAutoresizingMaskIntoConstraints = false
    addSubview(view, positioned: .above, relativeTo: page)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: pageGuide.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: pageGuide.trailingAnchor),
      view.topAnchor.constraint(equalTo: pageGuide.topAnchor),
      view.bottomAnchor.constraint(equalTo: pageGuide.bottomAnchor),
    ])
  }

  func removeCover() {
    cover?.removeFromSuperview()
    cover = nil
  }

  /// Shows the infobars across the top, under the crashed view, or none.
  func setInfobars(_ view: InfobarsView?) {
    if view !== infobarView, let old = infobarView, old.superview === self { old.removeFromSuperview() }
    infobarView = view
    needsLayout = true
    guard let view else {
      contentTop.isActive = true
      return
    }
    guard view.superview !== self else { return }
    contentTop.isActive = false
    if let crashedView, crashedView.superview === self {
      addSubview(constrained: view, positioned: .below, relativeTo: crashedView)
    } else {
      addSubview(constrained: view)
    }
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: topAnchor),
      view.leadingAnchor.constraint(equalTo: leadingAnchor),
      view.trailingAnchor.constraint(equalTo: trailingAnchor),
      view.bottomAnchor.constraint(equalTo: contentGuide.topAnchor),
    ])
  }

  /// Shows the crashed view over everything below the infobars, or none.
  func setCrashed(_ view: CrashedPageView?) {
    if view !== crashedView, let old = crashedView, old.superview === self { old.removeFromSuperview() }
    crashedView = view
    needsLayout = true
    guard let view, view.superview !== self else { return }
    addSubview(constrained: view)
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: contentGuide.topAnchor),
      view.leadingAnchor.constraint(equalTo: contentGuide.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: contentGuide.trailingAnchor),
      view.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor),
    ])
  }

  /// The page's frame is known from the room below the infobars, as the
  /// window's constraints have it, before the views are laid out; the
  /// engine's views take their frames after.
  override func layout() {
    let room = contentGuide.frame
    let content = CGRect(x: 0, y: room.minY, width: bounds.width, height: max(0, room.height))
    let frame: CGRect? =
      devTools == nil
      ? content
      : DevToolsPlacement.pageFrame(in: content.size, layout: devToolsLayout)?.offsetBy(dx: 0, dy: content.minY)
    let guide = frame ?? CGRect(x: 0, y: content.minY, width: 0, height: 0)
    for (constraint, value) in [
      (pageConstraints.leading, guide.minX), (pageConstraints.top, guide.minY),
      (pageConstraints.width, guide.width), (pageConstraints.height, guide.height),
    ] where constraint.constant != value {
      constraint.constant = value
    }
    super.layout()
    devTools?.frame = content
    // Only while it's here: a page another surface took, or one taken out
    // before the card changed size (`removePage(unlessAmong:)`), isn't this
    // surface's to place.
    if let page, page.superview === self {
      page.frame = frame ?? .zero
      page.isHidden = frame == nil || crashedView != nil
    }
    newTabPageView?.isHidden = frame == nil
  }
}

/// The wash over the parent page behind a Peek: the window's background
/// colour, light grey in Light Mode and dark grey in Dark Mode, part
/// transparent.
enum PeekWash {
  static let color = NSColor(name: "clair.peekWash") { appearance in
    appearance.isDark
      ? NSColor(white: 0.13, alpha: 0.55)
      : NSColor(white: 0.93, alpha: 0.55)
  }
}

/// A still of a page, faded, as Arc shows a tab another window took: the
/// image fills the card from its top, partly see-through over the window's
/// background colour.
final class StillView: NSView {
  /// The image's opacity. Arc's still takes the page's #2B6FD6 to about
  /// #80A4E2 over its light background, which is 60% (measured with
  /// tests/probe/).
  static let imageOpacity: Float = 0.6

  private let imageLayer = CALayer()

  var image: NSImage? {
    didSet {
      imageLayer.contents = image
      imageLayer.isHidden = image == nil
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    imageLayer.contentsGravity = .resizeAspectFill
    imageLayer.masksToBounds = true
    imageLayer.isHidden = true
    imageLayer.opacity = Self.imageOpacity
    layer?.addSublayer(imageLayer)
    // An accessibility element only while it shows (PageCardView.showStill).
    setAccessibilityElement(false)
    setAccessibilityRole(.image)
    setAccessibilityLabel(
      String(
        localized: "Open in another window", bundle: #bundle,
        comment: "VoiceOver label of the still picture of a page shown while that page is open in another window."))
    setAccessibilityIdentifier("clair.still")
    updateBackground()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBackground()
  }

  private func updateBackground() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    // The page's top stays at the card's top when the window's size changed
    // since the copy.
    if let image, image.size.width > 0, bounds.width > 0 {
      let height = bounds.width * image.size.height / image.size.width
      imageLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(height, bounds.height))
    } else {
      imageLayer.frame = bounds
    }
    CATransaction.commit()
  }

  // The still stands for the page: a click goes nowhere else.
  override func hitTest(_ point: NSPoint) -> NSView? {
    isHidden ? nil : super.hitTest(point)
  }
}

/// Lies over a page while it's captured: a picture of it as it was, at full
/// strength and from its top, or clear without one. The page scrolls under it.
///
/// It takes the pointer and, while the page has it, the keyboard. The engine
/// ignores clicks and keys meanwhile, but not what comes another way: Paste, Cut
/// and Undo, which go to the first responder, and an input method's text.
final class PageCoverView: NSView {
  private let imageLayer = CALayer()
  private weak var page: NSView?
  private var responderObservation: NSKeyValueObservation?

  var image: NSImage? {
    didSet { show() }
  }

  init(over page: NSView, picture: NSImage?) {
    self.page = page
    image = picture
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = true
    layer?.addSublayer(imageLayer)
    // The page under it is still the one VoiceOver reads.
    setAccessibilityElement(false)
    show()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  private func show() {
    imageLayer.contents = image
    updateBackground()
    needsLayout = true
  }

  /// Opaque behind a picture: a window made larger meanwhile would show the
  /// page scrolling beside it.
  private func updateBackground() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = image == nil ? nil : NSColor.windowBackgroundColor.cgColor
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBackground()
  }

  /// At the size the page had.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    imageLayer.frame = CGRect(origin: .zero, size: image?.size ?? .zero)
    CATransaction.commit()
  }

  // MARK: The keyboard

  override var acceptsFirstResponder: Bool { true }
  override var canBecomeKeyView: Bool { false }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    responderObservation = window?.observe(\.firstResponder) { [weak self] _, _ in
      // Once whoever gives the page the keyboard is done, as the engine does
      // when its tab is selected.
      RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { self?.takeKeyboardFromPage() } }
    }
    takeKeyboardFromPage()
  }

  private func takeKeyboardFromPage() {
    guard let window, let page, let owner = window.firstResponder as? NSView, owner.isDescendant(of: page) else { return }
    window.makeFirstResponder(self)
  }

  /// Whether it has the keyboard, which goes to the window as the cover does.
  /// The controller then has the engine give it to the page: only the engine
  /// knows its view, which is another's once the page has gone elsewhere.
  var hasKeyboard: Bool { window?.firstResponder === self }

  override func keyDown(with event: NSEvent) {}
  override func keyUp(with event: NSEvent) {}

  // MARK: The pointer

  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func otherMouseDown(with event: NSEvent) {}
  override func scrollWheel(with event: NSEvent) {}
}

/// An NSView whose origin is at the top left, as Chromium's and DevTools'
/// coordinates are.
final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

/// Where the page sits when DevTools is docked: Chromium's
/// ApplyDevToolsContentsResizingStrategy(), in points.
enum DevToolsPlacement {
  /// The least DevTools keeps when the card shrinks, as Chromium's.
  static let minimumDevToolsWidth: CGFloat = 250
  static let minimumDevToolsHeight: CGFloat = 72

  /// The page's frame in a card of `size`, or nil when DevTools hides it.
  static func pageFrame(in size: CGSize, layout: DevToolsLayout) -> CGRect? {
    if layout.hidesPage {
      return nil
    }
    let bounds = layout.pageBounds
    if bounds.size.width <= 0 || bounds.size.height <= 0 {
      return CGRect(origin: .zero, size: size)
    }
    let left = min(bounds.origin.x, size.width)
    let top = min(bounds.origin.y, size.height)
    var width = min(bounds.size.width, size.width)
    var height = min(bounds.size.height, size.height)
    switch layout.dockSide {
    case .right:
      width = min(width, max(0, size.width - minimumDevToolsWidth))
    case .bottom:
      height = min(height, max(0, size.height - minimumDevToolsHeight))
    default:
      break
    }
    return CGRect(x: left, y: top, width: width, height: height)
  }
}
