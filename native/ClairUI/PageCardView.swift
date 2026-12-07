// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The card that holds the active tab's page (design D5): rounded corners from
/// a masked container, and a soft shadow from the outer layer, since a masked
/// layer can't cast one. Docked DevTools fills the container, with the page on
/// top at the bounds DevTools asks for.
///
/// While a Peek shows (add-peek design D4), the container holds the parent's
/// page, shrunk a little and washed out, under a click catcher that closes
/// the Peek; the Peek's page, with its DevTools, infobars and crashed view,
/// sits in a rounded card of its own over it, with its buttons beside it.
final class PageCardView: NSView {
  static let cornerRadius: CGFloat = 8

  /// Holds the page (and DevTools); Chromium's tab-modal dialogs centre on it.
  let container = FlippedView()

  /// The active tab's page: the Peek's while a Peek shows.
  private(set) weak var pageView: NSView?
  /// The page behind the Peek, while one shows.
  private(set) weak var parentPageView: NSView?
  /// Moves the window from the top of the page (drag-window-from-page-top).
  let dragStrip = PageTopDragStrip()
  /// The faded still of a page another window took, over the hidden
  /// placeholder tab (share-tabs-across-windows D2).
  let stillView = StillView()
  private(set) weak var devToolsView: NSView?

  /// Holds the page, and the parent page while a Peek shows: the page stays
  /// in it when a Peek opens or closes, since moving a page's view blanks it
  /// for a frame. Its layer's sublayer transform shrinks the parent page
  /// behind a Peek without resizing it (add-peek design D4).
  private let pageHolder = FlippedView()

  // The Peek (add-peek design D4).
  /// Holds the card's container; its layer's sublayer transform shrinks the
  /// whole card, corners and wash included, behind a Peek, as in Arc, without
  /// resizing the page.
  private let cardScaler = FlippedView()
  /// Washes the parent page out toward the window's background.
  private let wash = DynamicFillView(color: PeekWash.color)
  /// Covers the parent page; a click on it closes the Peek.
  let peekClickCatcher = ClickCatcherView()
  /// The Peek's card: the shadow outside, the masked container inside.
  private let peekCard = NSView()
  let peekContainer = FlippedView()
  /// The toolbar across the card's top, while the window shows it
  /// (add-page-toolbar D2): inside the container, so a Peek shrinks and
  /// washes it with the page (D3).
  var toolbar: NSView? {
    didSet {
      oldValue?.removeFromSuperview()
      if let toolbar { container.addSubview(toolbar, positioned: .below, relativeTo: toolbarLine) }
      needsLayout = true
    }
  }
  /// The Peek's own toolbar, across the top of its card (D3).
  var peekToolbar: NSView? {
    didSet {
      oldValue?.removeFromSuperview()
      if let peekToolbar { peekContainer.addSubview(peekToolbar) }
      needsLayout = true
    }
  }
  /// Whether the card and the Peek show their toolbars.
  var showsToolbar = false {
    didSet {
      if showsToolbar != oldValue { needsLayout = true }
    }
  }
  /// Arc's line below the toolbar, over the page's top row.
  private let toolbarLine = DynamicFillView(color: ToolbarFill.line)
  private let peekToolbarLine = DynamicFillView(color: ToolbarFill.line)

  /// Where the page starts in the card: below the toolbar while it shows
  /// (add-page-toolbar D7). Overlays at the card's top go below it.
  var contentTop: CGFloat { showsToolbar && !isBare ? ToolbarArrangement.height : 0 }

  /// The Peek's buttons, beside its top-trailing corner.
  /// How many buttons the Peek's column holds: Close, Expand and, outside a
  /// split, Open in Split View.
  var peekButtonCount = 3 {
    didSet { if peekButtonCount != oldValue { needsLayout = true } }
  }

  var peekControls: PeekControlsView? {
    didSet {
      oldValue?.removeFromSuperview()
      if let peekControls {
        addSubview(peekControls)
        peekControls.isHidden = !isPeeking
      }
      needsLayout = true
    }
  }

  /// Called when the Confirm pill should grow over the Peek (true) or beside
  /// the buttons, as the room beside them changes.
  var onConfirmDirectionChange: ((Bool) -> Void)?
  private var confirmGrowsTowardPeek = false

  /// Whether a Peek shows over its parent.
  var isPeeking: Bool { parentPageView != nil }

  // Split view (add-split-view design D3, D11).
  /// Where the Peek is centred, in the card's coordinates: the whole page
  /// area while the card is one pane of a split, beyond the card itself.
  var peekArea: CGRect? {
    didSet {
      if peekArea != oldValue { needsLayout = true }
    }
  }
  /// The 2 pt ring of the focused pane, in the accent colour.
  var showsFocusRing = false {
    didSet {
      if showsFocusRing != oldValue { updateFocusRing() }
    }
  }
  /// Called as the pointer enters (true) or leaves the card, for the other
  /// pane's header.
  var onHover: ((Bool) -> Void)?
  private var hoverArea: NSTrackingArea?

  /// The view that holds the active page, its DevTools and infobars, and
  /// where Chromium's tab-modal dialogs centre: the Peek's container while a
  /// Peek shows.
  var activeContainer: FlippedView { isPeeking ? peekContainer : pageHolder }

  /// The Peek's frame in the card, or the card's bounds without a Peek; the
  /// link status shows at its bottom-leading corner (add-peek design D11).
  var activePageFrame: CGRect { isPeeking ? peekCard.frame : bounds }

  /// The tab's infobars, above the page, while it has any.
  private(set) var infobarView: InfobarsView? {
    didSet {
      guard infobarView !== oldValue else { return }
      oldValue?.removeFromSuperview()
      if let infobarView { activeContainer.addSubview(infobarView) }
      needsLayout = true
    }
  }

  /// Clair's new tab page, over a new tab page's empty web page
  /// (add-new-tab-page-shortcuts D2): directly above the page, below the
  /// infobars and the crashed view, with the page's frame. The page stays
  /// visible beneath it, so it keeps the keyboard.
  var newTabPageView: NSView? {
    didSet {
      guard newTabPageView !== oldValue else { return }
      oldValue?.removeFromSuperview()
      placeNewTabPage()
      needsLayout = true
    }
  }

  /// The crashed-page view, in place of the page.
  private(set) var crashedView: CrashedPageView? {
    didSet {
      guard crashedView !== oldValue else { return }
      oldValue?.removeFromSuperview()
      if let crashedView { activeContainer.addSubview(crashedView) }
      needsLayout = true
    }
  }

  /// Shows `tab`'s infobars and crashed page, or none without a tab, in
  /// views that update in place (migrate-window-to-appkit D15).
  func showOverlays(of tab: (any ClairTab)?, actions: (any OverlayActions)?) {
    if let tab, !tab.infobars.isEmpty {
      let view = infobarView ?? InfobarsView(actions: actions)
      view.show(tab.infobars, of: tab.tabID)
      infobarView = view
      needsLayout = true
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
  private var devToolsLayout = DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false)

  /// Whether the card shows the page alone, as in page full screen: no corners
  /// or shadow.
  var isBare = false {
    didSet { updateAppearance() }
  }

  /// Where and when the last left press in the card was, which a new Peek
  /// grows from (add-peek design D5).
  private var lastPress: (point: CGPoint, time: TimeInterval)?
  nonisolated(unsafe) private var pressMonitor: Any?
  /// Where the shown Peek grew from, which it shrinks back to.
  private var peekOrigin: CGPoint?

  /// The pane the card shows while split, for its accessibility identifier
  /// (add-split-view D13): `clair.pane.N`, or `clair.card` outside a split.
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
    pageHolder.wantsLayer = true
    container.addSubview(pageHolder)
    container.addSubview(dragStrip)
    container.addSubview(toolbarLine)
    stillView.isHidden = true
    container.addSubview(wash)
    container.addSubview(peekClickCatcher)
    cardScaler.wantsLayer = true
    cardScaler.addSubview(container)
    addSubview(cardScaler)
    peekCard.wantsLayer = true
    peekCard.layer?.masksToBounds = false
    peekCard.layer?.shadowColor = NSColor.black.cgColor
    peekCard.layer?.shadowOpacity = PeekLayout.shadowOpacity
    peekCard.layer?.shadowRadius = PeekLayout.shadowRadius
    peekCard.layer?.shadowOffset = .zero
    peekContainer.wantsLayer = true
    peekContainer.layer?.masksToBounds = true
    peekContainer.layer?.cornerRadius = PeekLayout.cornerRadius
    peekContainer.layer?.cornerCurve = .continuous
    peekContainer.setAccessibilityElement(true)
    peekContainer.setAccessibilityRole(.group)
    peekContainer.setAccessibilityLabel(
      String(
        localized: "Peek", bundle: #bundle,
        comment: "VoiceOver label of a Peek, the preview of a link that opens over the page."))
    peekContainer.setAccessibilityIdentifier("clair.peek")
    peekContainer.addSubview(peekToolbarLine)
    peekCard.addSubview(peekContainer)
    addSubview(peekCard)
    updatePeekVisibility()
    updateAppearance()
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

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updatePeekBacking()
    updateFocusRing()
  }

  private func updateFocusRing() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      container.layer?.borderColor = NSColor.controlAccentColor.cgColor
    }
    container.layer?.borderWidth = showsFocusRing && !isBare ? 2 : 0
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let hoverArea { removeTrackingArea(hoverArea) }
    let area = NSTrackingArea(
      rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
    addTrackingArea(area)
    hoverArea = area
  }

  override func mouseEntered(with event: NSEvent) {
    onHover?(true)
  }

  override func mouseExited(with event: NSEvent) {
    onHover?(false)
  }

  /// The Peek and its buttons take clicks beyond the card while it's a
  /// pane of a split, where they show over the page area (D11).
  override func hitTest(_ point: NSPoint) -> NSView? {
    if isPeeking, peekArea != nil, let superview {
      let local = convert(point, from: superview)
      for view in [peekControls, peekCard].compactMap({ $0 }) where !view.isHidden {
        if view.frame.contains(local), let hit = view.hitTest(convert(local, to: view.superview)) {
          return hit
        }
      }
    }
    return super.hitTest(point)
  }

  /// The Peek's card is the page's background colour under the page, so in
  /// the frames between Chromium taking a closing Peek's page away and the
  /// card animating it out, it shows a card, not its bare shadow. The card
  /// is too, so before a page's view arrives, as when a window opens on a
  /// new tab page, it looks like a blank page rather than a dimmed still.
  private func updatePeekBacking() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      peekContainer.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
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
    container.layer?.cornerRadius = isBare ? 0 : Self.cornerRadius
    layer?.shadowOpacity = isBare ? 0 : 0.18
    layer?.shadowRadius = 6
    layer?.shadowOffset = CGSize(width: 0, height: -1)
    layer?.shadowColor = NSColor.black.cgColor
    needsLayout = true
  }

  /// Shows `view` as the page, replacing the previous one. Chromium owns the
  /// view; the card only places it.
  func show(page view: NSView?) {
    show(page: view, behind: nil)
  }

  /// What the card shows changes from one tab to another, or a Peek opens,
  /// closes or expands (add-peek design D5).
  private enum Transition {
    case none, open, close, expand
  }

  /// Shows `view` as the active page, over `parent` in a Peek when there is
  /// one. Opening and closing a Peek animate; switching tabs doesn't.
  func show(page view: NSView?, behind parent: NSView?) {
    let oldPage = pageView
    let oldParent = parentPageView
    guard view !== oldPage || parent !== oldParent else { return }
    let wasPeeking = oldParent != nil
    let oldPeekFrame = peekCard.frame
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

    // A page another card has taken since, as when a split's panes swap, is
    // that card's now (add-split-view D3).
    if oldPage !== view, oldPage !== parent, oldPage?.isDescendant(of: self) == true { oldPage?.removeFromSuperview() }
    if oldParent !== view, oldParent !== parent, oldParent?.isDescendant(of: self) == true {
      oldParent?.removeFromSuperview()
    }
    pageView = view
    parentPageView = parent
    if let parent, parent.superview !== pageHolder {
      pageHolder.addSubview(parent)
    }
    if let view, view.superview !== activeContainer {
      // Under the infobars and the crashed view, above DevTools. A page
      // already in place stays: adding it again blanks it for a frame.
      let surface = activeContainer
      if let devToolsView, devToolsView.superview === surface {
        surface.addSubview(view, positioned: .above, relativeTo: devToolsView)
      } else {
        surface.addSubview(view, positioned: .below, relativeTo: nil)
      }
    }
    moveSurfaceViews()
    updatePeekVisibility()
    needsLayout = true
    layoutSubtreeIfNeeded()

    switch transition {
    case .open:
      animateOpening()
    case .close:
      animateClosing(from: oldPeekFrame)
    case .expand, .none:
      peekOrigin = isPeeking ? peekOrigin : nil
    }
  }

  /// Puts DevTools, the infobars and the crashed view with the active page,
  /// in the order they stack.
  private func moveSurfaceViews() {
    let surface = activeContainer
    if let devToolsView, devToolsView.superview !== surface {
      surface.addSubview(devToolsView, positioned: .below, relativeTo: nil)
    }
    if newTabPageView?.superview !== surface { placeNewTabPage() }
    for view in ([infobarView, crashedView] as [NSView?]).compactMap({ $0 }) where view.superview !== surface {
      surface.addSubview(view)
    }
  }

  /// Puts the new tab page view directly above the active page, or, before
  /// the page arrives, above DevTools or under everything else.
  private func placeNewTabPage() {
    guard let view = newTabPageView else { return }
    let surface = activeContainer
    if let pageView, pageView.superview === surface {
      surface.addSubview(view, positioned: .above, relativeTo: pageView)
    } else if let devToolsView, devToolsView.superview === surface {
      surface.addSubview(view, positioned: .above, relativeTo: devToolsView)
    } else {
      surface.addSubview(view, positioned: .below, relativeTo: nil)
    }
  }

  private func updatePeekVisibility() {
    let peeking = isPeeking
    wash.isHidden = !peeking
    peekClickCatcher.isHidden = !peeking
    peekCard.isHidden = !peeking
    peekControls?.isHidden = !peeking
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
    // accessibility tree. Over the page, under the Peek's wash.
    if shows, stillView.superview == nil {
      container.addSubview(stillView, positioned: .below, relativeTo: toolbar ?? toolbarLine)
    } else if !shows {
      stillView.removeFromSuperview()
    }
    needsLayout = true
  }

  /// Shows the active tab's docked DevTools, or none.
  func show(devTools view: NSView?, layout: DevToolsLayout) {
    if view !== devToolsView {
      if devToolsView?.isDescendant(of: self) == true {
        devToolsView?.removeFromSuperview()
      }
      devToolsView = view
      if let view {
        let surface = activeContainer
        if let pageView, pageView.superview === surface {
          surface.addSubview(view, positioned: .below, relativeTo: pageView)
        } else {
          surface.addSubview(view, positioned: .below, relativeTo: nil)
        }
      }
    }
    devToolsLayout = layout
    needsLayout = true
  }

  override func layout() {
    super.layout()
    cardScaler.frame = bounds
    container.frame = cardScaler.bounds
    layer?.shadowPath = isBare ? nil : cardShadowPath(peeking: isPeeking)
    let top = contentTop
    layoutToolbar(toolbar, line: toolbarLine, in: container.bounds, height: top)
    pageHolder.frame = container.bounds.divided(atDistance: top, from: .minYEdge).remainder
    stillView.frame = pageHolder.frame
    if isPeeking {
      parentPageView?.frame = pageHolder.bounds
      if let scalerLayer = cardScaler.layer {
        scalerLayer.sublayerTransform = PeekLayout.parentTransform(
          size: cardScaler.bounds.size, anchor: scalerLayer.anchorPoint)
      }
      wash.frame = container.bounds
      peekClickCatcher.frame = container.bounds
      let peek = PeekLayout.peekFrame(in: peekArea ?? bounds)
      peekCard.frame = peek
      peekContainer.frame = peekCard.bounds
      peekCard.layer?.shadowPath = CGPath(
        roundedRect: peekCard.bounds, cornerWidth: PeekLayout.cornerRadius, cornerHeight: PeekLayout.cornerRadius,
        transform: nil)
      if let peekControls {
        let buttons = PeekLayout.buttonFrames(beside: peek, count: peekButtonCount)
        let first = buttons[0]
        // Room for the Confirm pill beside the buttons, or, in a window too
        // narrow for it there, over the Peek.
        let room = (peekArea ?? bounds).maxX - first.minX
        let towardPeek = room < PeekLayout.confirmWidth
        let height = buttons[buttons.count - 1].maxY - first.minY
        peekControls.frame =
          towardPeek
          ? CGRect(x: first.maxX - PeekLayout.confirmWidth, y: first.minY, width: PeekLayout.confirmWidth, height: height)
          : CGRect(x: first.minX, y: first.minY, width: room, height: height)
        if towardPeek != confirmGrowsTowardPeek {
          confirmGrowsTowardPeek = towardPeek
          onConfirmDirectionChange?(towardPeek)
        }
        if peekControls !== subviews.last {
          addSubview(peekControls)
        }
      }
      dragStrip.isHidden = true
      let peekTop = peekToolbar == nil ? 0 : top
      layoutToolbar(peekToolbar, line: peekToolbarLine, in: peekContainer.bounds, height: peekTop)
      layoutSurface(in: peekContainer.bounds.divided(atDistance: peekTop, from: .minYEdge).remainder)
    } else {
      layoutSurface(in: pageHolder.bounds)
      if let pageView, !pageView.isHidden {
        // The page's frame is in the holder's coordinates, the strip's in
        // the container's: the strip follows the page below the toolbar.
        var strip = pageView.frame.offsetBy(dx: pageHolder.frame.minX, dy: pageHolder.frame.minY)
        strip.size.height = min(strip.height, PageTopWindowDrag.stripHeight)
        dragStrip.frame = strip
        dragStrip.isHidden = false
      } else {
        dragStrip.isHidden = true
      }
    }
  }

  /// Puts a toolbar across the top of `bounds` with its line below it, over
  /// the page's top row, or hides both. Hidden, they leave the accessibility
  /// tree, so the sidebar's controls are the only ones it finds.
  private func layoutToolbar(_ toolbar: NSView?, line: DynamicFillView, in bounds: CGRect, height: CGFloat) {
    let shows = height > 0 && toolbar != nil
    toolbar?.isHidden = !shows
    line.isHidden = !shows
    guard shows, let toolbar else { return }
    toolbar.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: height)
    line.frame = CGRect(x: bounds.minX, y: bounds.minY + height, width: bounds.width, height: 1)
    if line.superview === peekContainer, line !== peekContainer.subviews.last {
      // Above the Peek's page, its infobars and its crashed view.
      peekContainer.addSubview(toolbar)
      peekContainer.addSubview(line)
    }
  }

  /// The card's shadow, around the card shrunk behind a Peek or not.
  private func cardShadowPath(peeking: Bool) -> CGPath {
    let rect = peeking ? PeekLayout.parentFrame(in: bounds) : bounds
    return CGPath(roundedRect: rect, cornerWidth: Self.cornerRadius, cornerHeight: Self.cornerRadius, transform: nil)
  }

  /// Lays out the active page, its DevTools, infobars and crashed view in
  /// `bounds` of the active container.
  private func layoutSurface(in bounds: CGRect) {
    var card = bounds
    if let infobarView {
      let height = infobarView.height(forWidth: card.width)
      infobarView.frame = CGRect(x: 0, y: 0, width: card.width, height: height)
      card = card.divided(atDistance: height, from: .minYEdge).remainder
    }
    if let crashedView {
      crashedView.frame = card
    }
    if let devToolsView {
      devToolsView.frame = card
      let page = DevToolsPlacement.pageFrame(in: card.size, layout: devToolsLayout)
      pageView?.frame = page?.offsetBy(dx: card.minX, dy: card.minY) ?? .zero
      pageView?.isHidden = page == nil || crashedView != nil
      newTabPageView?.frame = page?.offsetBy(dx: card.minX, dy: card.minY) ?? .zero
      newTabPageView?.isHidden = page == nil
    } else {
      pageView?.frame = card
      pageView?.isHidden = crashedView != nil
      newTabPageView?.frame = card
      newTabPageView?.isHidden = false
    }
  }

  // MARK: Animation (add-peek design D5)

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

  // The grow and shrink transforms take points in this view's own top-left
  // coordinates: AppKit places a flipped view's sublayers in them (checked
  // with a 60 fps recording).

  private func animateOpening() {
    let origin = growOrigin()
    peekOrigin = origin
    let views = [peekCard, peekControls].compactMap { $0 }
    if reduceMotion {
      for view in views { fade(view.layer, from: 0, to: 1, duration: PeekLayout.reducedMotionDuration) }
      fade(wash.layer, from: 0, to: 1, duration: PeekLayout.reducedMotionDuration)
      return
    }
    // The Peek grows from the click with Arc's ease-out: most of the way at
    // once, then settling; it's opaque within a few frames.
    if let layer = peekCard.layer {
      let grow = CABasicAnimation(keyPath: "transform")
      grow.fromValue = PeekLayout.growTransform(
        from: origin, position: layer.position, scale: PeekLayout.startScale)
      grow.toValue = CATransform3DIdentity
      grow.duration = PeekLayout.openDuration
      grow.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
      layer.add(grow, forKey: "peekGrow")
      fade(layer, from: 0, to: 1, duration: 0.05)
    }
    // The buttons ride the Peek's top-trailing corner out, as in Arc.
    if let controls = peekControls?.layer {
      let corner = CGPoint(x: peekCard.frame.maxX, y: peekCard.frame.minY)
      let shift = 1 - PeekLayout.startScale
      let ride = CABasicAnimation(keyPath: "transform")
      ride.fromValue = CATransform3DMakeTranslation(shift * (origin.x - corner.x), shift * (origin.y - corner.y), 0)
      ride.toValue = CATransform3DIdentity
      ride.duration = PeekLayout.openDuration
      ride.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
      controls.add(ride, forKey: "peekRide")
      fade(controls, from: 0, to: 1, duration: PeekLayout.openDuration * 0.6)
    }
    // The parent page shrinks and washes out alongside.
    let parentTiming = PeekLayout.timing(PeekLayout.parentTiming)
    fade(wash.layer, from: 0, to: 1, duration: PeekLayout.parentDuration, timing: parentTiming)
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

  /// The Peek's page has gone with its tab, so a plain card in its place
  /// shrinks back toward where it grew from, fading out on the way, while the
  /// parent page returns, as in Arc.
  private func animateClosing(from frame: CGRect) {
    let origin = peekOrigin ?? CGPoint(x: frame.midX, y: frame.midY)
    peekOrigin = nil
    guard !frame.isEmpty else { return }
    let ghost = NSView(frame: frame)
    ghost.wantsLayer = true
    ghost.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    ghost.layer?.cornerRadius = PeekLayout.cornerRadius
    ghost.layer?.cornerCurve = .continuous
    ghost.layer?.shadowColor = NSColor.black.cgColor
    ghost.layer?.shadowOpacity = PeekLayout.shadowOpacity
    ghost.layer?.shadowRadius = PeekLayout.shadowRadius
    ghost.layer?.shadowOffset = .zero
    addSubview(ghost)
    let wash = DynamicFillView(color: PeekWash.color)
    wash.frame = bounds
    addSubview(wash, positioned: .below, relativeTo: ghost)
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
        layer.add(fade, forKey: "peekFade")
        let shrink = CABasicAnimation(keyPath: "transform")
        shrink.fromValue = CATransform3DIdentity
        shrink.toValue = PeekLayout.growTransform(
          from: origin, position: layer.position, scale: PeekLayout.startScale)
        shrink.duration = PeekLayout.closeDuration
        shrink.timingFunction = PeekLayout.timing(PeekLayout.openTiming)
        layer.transform = shrink.toValue as? CATransform3D ?? CATransform3DIdentity
        layer.add(shrink, forKey: "peekShrink")
      }
    }
    if let layer = wash.layer {
      layer.opacity = 0
      fade(layer, from: 1, to: 0, duration: parentDuration, timing: parentTiming)
    }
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

/// The wash over the parent page behind a Peek: the window's background
/// colour, light grey in Light Mode and dark grey in Dark Mode, part
/// transparent (add-peek design D4).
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
