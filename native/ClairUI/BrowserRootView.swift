// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// A hosting view that asks its superview to lay out again whenever its
/// content's size changes, so an overlay's frame follows its content within
/// the same pass (design D18). Without it, content that grows is centred in
/// the old frame until the next layout, and moves.
class SelfSizingHostingView<Content: View>: NSHostingView<Content> {
  required init(rootView: Content) {
    super.init(rootView: rootView)
    safeAreaRegions = []
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override func invalidateIntrinsicContentSize() {
    super.invalidateIntrinsicContentSize()
    superview?.needsLayout = true
  }

  // SwiftUI lays the hosting view out whenever its content changes; a
  // content height that no longer matches the frame lays the window out
  // again in the same pass.
  override func layout() {
    super.layout()
    if abs(fittingSize.height - bounds.height) > 0.5 {
      superview?.needsLayout = true
    }
  }
}

/// The native window's content view (design D4): one translucent material
/// behind everything, the sidebar at the leading edge, the card with the page,
/// and the overlays above it. Laid out in AppKit, so a resize lays out the
/// page directly.
final class BrowserRootView: NSView {
  /// The strip at the leading edge that reveals a hidden sidebar.
  /// The whole inset at the leading edge reveals it (design D18).
  static let revealStripWidth = WindowLayout.hiddenInset
  /// How long the pointer rests in the leading inset, or beside the window,
  /// before the sidebar reveals: Arc reveals once the pointer has stopped,
  /// 80 ms without a move, so a pointer passing through, or still heading
  /// further out, doesn't reveal it. Measured, Arc reveals 100–117 ms after
  /// the pointer arrives.
  static let revealRest: Duration = .milliseconds(80)
  /// How long a revealed sidebar stays after the pointer leaves it, as in Arc.
  static let concealDelay: Duration = .milliseconds(100)
  /// The area left of the window that counts as the leading inset, as in
  /// Arc: 50 pt, or 250 pt while the pointer was last in the window or is
  /// already in the area, so overshooting the inset still reveals. Measured
  /// in Arc: 250 pt reveals and 260 pt doesn't; arriving from elsewhere, 45 pt
  /// reveals and 100 pt doesn't.
  static let overshootWidth: CGFloat = 50
  static let wideOvershootWidth: CGFloat = 250

  let background = NSVisualEffectView()
  /// The window's material again, between the card and the sidebar, for
  /// while the card is under the docked sidebar, as when a revealed sidebar
  /// docks and the card slides out from under it (design D18).
  let sidebarBackdrop = NSVisualEffectView()
  /// The revealed sidebar's panel: a shadow around a lighter material.
  let revealedPanel = NSView()
  let revealedBackground = NSVisualEffectView()
  /// Over the revealed sidebar's material, so it's less translucent than a
  /// popover (design D18).
  let revealedTint = DynamicFillView(color: SidebarTint.revealed)
  /// Arc's near-black in Dark Mode over the window's and the backdrop's
  /// material, which is grey there; clear in Light Mode (design D18).
  let backgroundTint = DynamicFillView(color: SidebarTint.window)
  let backdropTint = DynamicFillView(color: SidebarTint.window)
  /// The inset above the card, which acts as the window's title bar.
  let topInset = TitleBarAreaView()
  let card = PageCardView()
  /// A split's trailing pane (add-split-view D3); hidden outside a split. The
  /// first card is the leading pane, or the single page.
  let secondCard = PageCardView()
  /// The gap between the panes, with its grabber.
  let splitDivider = SplitDividerView()
  /// Takes tabs dragged onto the page (D8).
  let pageDrop = PageDropView()
  /// Arc's loading capsule in the inset above the card (arc-navigation-feedback D4).
  let loadingIndicator = LoadingIndicatorView()
  let sidebar: NSView
  let resizeHandle = SidebarResizeHandle()
  private let model: BrowserWindowModel

  // Overlays, set by the controller.
  var findHost: NSView? { didSet { replace(oldValue, with: findHost) } }
  /// The link status, while it shows or fades.
  var statusView: CapsuleLabelView? { didSet { replace(oldValue, with: statusView) } }
  /// The toast's message, while one shows: one capsule, updated in place and
  /// out of the window without a toast (migrate-window-to-appkit D15).
  var toast: String? {
    didSet {
      guard toast != oldValue else { return }
      if let toast {
        if let toastView {
          toastView.text = toast
        } else {
          let view = CapsuleLabelView(text: toast, font: CapsuleLabelView.toastFont, identifier: "clair.toast")
          view.clickOutset = Self.toastClickOutset
          toastView = view
          replace(nil, with: view)
        }
      } else if let toastView {
        self.toastView = nil
        replace(toastView, with: nil)
      }
    }
  }
  private(set) var toastView: CapsuleLabelView?
  /// The popup in the focused pane's top-trailing corner, always in the
  /// window and above every other overlay; empty without a notice.
  let noticeView: NoticePopupView
  var commandBarHost: NSView? { didSet { replace(oldValue, with: commandBarHost, scrim: true) } }
  private let commandBarScrim = ClickCatcherView()
  /// Called when the scrim behind the command bar is clicked.
  var onScrimClick: (() -> Void)? {
    get { commandBarScrim.onClick }
    set { commandBarScrim.onClick = newValue }
  }
  /// Called with a press in the sidebar while the command bar shows, before
  /// the sidebar gets it: the scrim doesn't cover the sidebar, as in Arc,
  /// where the first click on a tab or a Space closes the command bar and
  /// selects it.
  var onSidebarPressUnderCommandBar: ((NSEvent) -> Void)?
  /// Watches for those presses while the command bar shows.
  private let commandBarMonitors = EventMonitors()

  // The sidebar's motion (design D12): how far the sidebar and the card are
  // shown in place (0 hidden, 1 shown), which differ only while a revealed
  // sidebar docks, and how far the hidden sidebar is revealed over the page.
  private var sidebarShown: SpringValue
  private var cardShown: SpringValue
  private var revealed = SpringValue(0, spring: SpringValue.revealSpring)
  private var animationLink: CADisplayLink?

  private var revealTask: Task<Void, Never>?
  /// Whether `revealTask` reveals (rather than conceals) the sidebar.
  private var revealTaskReveals = false
  /// Watch the pointer while the sidebar is hidden and the window is key:
  /// outside the window, the tracking areas say nothing.
  private let overshootMonitors = EventMonitors()
  /// The window's key and close notifications, which start and stop them.
  private var windowObservers: [NSObjectProtocol] = []
  /// Whether the area beside the window is wide: the pointer was last in the
  /// window or in the area.
  private var overshootIsWide = false
  /// Whether the pointer was last in the area beside the window.
  private var pointerIsBesideWindow = false

  init(model: BrowserWindowModel, sidebar: NSView) {
    self.model = model
    self.sidebar = sidebar
    noticeView = NoticePopupView(state: model.notice)
    sidebarShown = SpringValue(model.sidebar.isHidden ? 0 : 1)
    cardShown = SpringValue(model.sidebar.isHidden ? 0 : 1)
    super.init(frame: .zero)
    wantsLayer = true
    background.material = .sidebar
    background.blendingMode = .behindWindow
    background.state = .followsWindowActiveState
    sidebarBackdrop.material = .sidebar
    sidebarBackdrop.blendingMode = .behindWindow
    sidebarBackdrop.state = .followsWindowActiveState
    sidebarBackdrop.isHidden = true
    revealedBackground.material = .popover
    revealedBackground.blendingMode = .withinWindow
    revealedBackground.state = .active
    revealedBackground.wantsLayer = true
    revealedBackground.layer?.cornerRadius = 10
    revealedBackground.layer?.cornerCurve = .continuous
    revealedBackground.layer?.masksToBounds = true
    revealedBackground.layer?.borderWidth = 1
    revealedPanel.wantsLayer = true
    revealedPanel.layer?.shadowColor = NSColor.black.cgColor
    revealedPanel.layer?.shadowOpacity = 0.22
    revealedPanel.layer?.shadowRadius = 8
    revealedPanel.layer?.shadowOffset = CGSize(width: 0, height: -2)
    revealedPanel.addSubview(revealedBackground)
    updateRevealedBorder()
    revealedBackground.addSubview(revealedTint)
    revealedPanel.isHidden = true
    addSubview(background)
    // Above the materials, not inside them, where they'd blend it.
    addSubview(backgroundTint)
    addSubview(topInset)
    // Below both panes, so the leading pane's Peek can draw over the trailing
    // pane without rising above the window's overlays (add-split-view D11).
    for view in [background, backgroundTint, topInset] as [NSView] {
      view.wantsLayer = true
      view.layer?.zPosition = -2
    }
    addSubview(card)
    secondCard.isHidden = true
    addSubview(secondCard)
    splitDivider.isHidden = true
    addSubview(splitDivider)
    addSubview(pageDrop)
    addSubview(loadingIndicator)
    addSubview(sidebarBackdrop)
    addSubview(backdropTint)
    addSubview(revealedPanel)
    addSubview(sidebar)
    addSubview(resizeHandle)
    commandBarScrim.isHidden = true
    commandBarScrim.passesThrough = { [weak self] point in self?.sidebarTakesPress(at: point) ?? false }
    sidebar.setAccessibilityElement(true)
    sidebar.setAccessibilityRole(.group)
    sidebar.setAccessibilityLabel(
      String(
        localized: "Sidebar", bundle: #bundle,
        comment: "The sidebar of tabs: VoiceOver's name for it, and its choice in Settings › General › Location bar."))
    sidebar.setAccessibilityIdentifier("clair.sidebar")
    addSubview(noticeView)
    observeModel()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }

  /// The revealed sidebar's edge: a light hairline, darker in Dark Mode,
  /// where a light one stands out.
  private func updateRevealedBorder() {
    let isDark = effectiveAppearance.isDark
    revealedBackground.layer?.borderColor = NSColor.white.withAlphaComponent(isDark ? 0.12 : 0.35).cgColor
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateRevealedBorder()
  }

  /// Edit > Copy URL (Shift+Cmd+C), which reaches the window through the
  /// responder chain (design D18).
  var onCopyURL: (() -> Void)?
  var canCopyURL: () -> Bool = { false }

  @objc func copyCurrentURL(_ sender: Any?) {
    onCopyURL?()
  }

  private func replace(_ old: NSView?, with new: NSView?, scrim: Bool = false) {
    old?.removeFromSuperview()
    if let new {
      if scrim {
        addSubview(commandBarScrim)
      }
      addSubview(new)
    } else if scrim {
      commandBarScrim.removeFromSuperview()
    }
    commandBarScrim.isHidden = commandBarHost == nil
    updateCommandBarMonitoring()
    needsLayout = true
  }

  // MARK: Presses in the sidebar while the command bar shows

  /// Whether a press at `point`, in this view's coordinates, is the
  /// sidebar's, past the scrim.
  private func sidebarTakesPress(at point: NSPoint) -> Bool {
    !sidebar.isHidden && sidebar.frame.contains(point)
  }

  private func updateCommandBarMonitoring() {
    guard commandBarHost != nil else {
      commandBarMonitors.removeAll()
      return
    }
    guard commandBarMonitors.isEmpty else { return }
    commandBarMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
        [weak self] event in
        self?.pressBegan(event)
        return event
      })
  }

  /// Tells the controller about a press the sidebar is about to get while
  /// the command bar shows. The command bar itself, and anything else above
  /// the sidebar, keep theirs.
  func pressBegan(_ event: NSEvent) {
    guard commandBarHost != nil, window != nil, event.window === window, let superview else { return }
    let point = superview.convert(event.locationInWindow, from: nil)
    guard let hit = hitTest(point), hit.isDescendant(of: sidebar) else { return }
    onSidebarPressUnderCommandBar?(event)
  }

  /// Lays out again whenever what the layout reads changes, and springs the
  /// sidebar towards its new place.
  private func observeModel() {
    withObservationTracking {
      _ = model.sidebar
      _ = model.isPageFullscreen
      _ = model.find
      _ = model.statusText
      _ = model.toast
      _ = model.exclusiveAccessNotice
      _ = model.notice.notice
      _ = model.isWindowFullscreen
      _ = model.commandBar
      _ = model.isSidebarPopoverOpen
      _ = model.showsPageHeader
      _ = model.shownSplit
      _ = model.liveSplitRatio
      _ = model.pageDrop
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self else { return }
        self.sidebarPopoverStateChanged()
        self.updateSidebarTargets()
        self.needsLayout = true
        self.observeModel()
      }
    }
  }

  /// A popover that held a revealed sidebar has closed: conceal it if the
  /// pointer has left (arc-site-control-center design D8).
  private func sidebarPopoverStateChanged() {
    let isOpen = model.isSidebarPopoverOpen
    if sidebarPopoverWasOpen, !isOpen {
      checkPointer()
    }
    sidebarPopoverWasOpen = isOpen
  }

  /// Moves the sidebar's springs to the model's state; in page full screen,
  /// or before the window shows, they jump there.
  private func updateSidebarTargets() {
    let shownTarget: CGFloat = model.sidebar.isHidden ? 0 : 1
    let revealedTarget: CGFloat = model.sidebar.isHidden && model.sidebar.isRevealed ? 1 : 0
    guard window?.isVisible == true, !model.isPageFullscreen else {
      sidebarShown.jump(to: shownTarget)
      cardShown.jump(to: shownTarget)
      revealed.jump(to: revealedTarget)
      return
    }
    // Showing a revealed sidebar docks it where it is: it takes the docked
    // place at once (5 pt from where it floats), and only the card moves.
    if shownTarget == 1, sidebarShown.target == 0, revealed.value > 0.5 {
      sidebarShown.jump(to: 1)
      revealed.jump(to: 0)
    }
    let now = CACurrentMediaTime()
    sidebarShown.animate(to: shownTarget, at: now)
    cardShown.animate(to: shownTarget, at: now)
    revealed.animate(to: revealedTarget, at: now)
    if sidebarShown.isMoving || cardShown.isMoving || revealed.isMoving {
      startAnimating()
    }
  }

  private func startAnimating() {
    guard animationLink == nil else { return }
    let link = displayLink(target: self, selector: #selector(animationStep))
    link.add(to: .main, forMode: .common)
    animationLink = link
  }

  @objc private func animationStep(_ link: CADisplayLink) {
    let now = CACurrentMediaTime()
    let moving = [sidebarShown.step(at: now), cardShown.step(at: now), revealed.step(at: now)].contains(true)
    // Lay out now rather than on the next pass, so the page resizes in step.
    needsLayout = true
    layoutSubtreeIfNeeded()
    if !moving {
      link.invalidate()
      animationLink = nil
    }
  }

  var currentLayout: WindowLayout {
    if model.isPageFullscreen {
      return WindowLayout(size: bounds.size, sidebar: model.sidebar, isPageFullscreen: true)
    }
    return WindowLayout.blended(
      size: bounds.size, width: model.sidebar.width, sidebarShown: sidebarShown.value, cardShown: cardShown.value)
  }

  /// Where the hidden sidebar is while it floats over the page.
  var revealedSidebarFrame: CGRect {
    WindowLayout.revealedSidebar(size: bounds.size, width: model.sidebar.width, revealed: revealed.value)
  }

  override func layout() {
    super.layout()
    // Catch up with a model change whose observation hasn't run yet; a target
    // the springs already have changes nothing.
    updateSidebarTargets()
    background.frame = bounds
    // In full screen there's no desktop behind the window to blend with, and
    // macOS redraws the behind-window material darker for about a second
    // whenever the sidebar redraws, as on hover (design D18). An opaque fill
    // of the material's usual colour covers it there.
    backgroundTint.color = model.isWindowFullscreen ? SidebarTint.fullScreen : SidebarTint.window
    backdropTint.color = backgroundTint.color
    backgroundTint.frame = bounds
    let layout = currentLayout
    layoutPanes(area: layout.card)
    topInset.frame = layout.topInset(windowWidth: bounds.width)
    topInset.isHidden = topInset.frame.isEmpty
    // The floating sidebar while it's revealed or sliding away; the one in
    // place once that is further in, as when Cmd+S shows a revealed sidebar.
    let floating = revealedSidebarFrame
    let floats = !model.isPageFullscreen && revealed.value > 0 && floating.minX > layout.sidebar.minX
    let sidebarFrame = floats ? floating : layout.sidebar
    sidebar.frame = sidebarFrame
    // A hidden sidebar only moves off the window; hiding the view would also
    // take it out of the accessibility tree (issue #93).
    sidebar.isHidden = model.isPageFullscreen
    revealedPanel.isHidden = !floats
    let cardUnderSidebar = !floats && !model.isPageFullscreen && layout.sidebar.maxX > 0
      && layout.card.minX < layout.sidebar.maxX
    sidebarBackdrop.isHidden = !cardUnderSidebar
    sidebarBackdrop.frame = layout.sidebar
    backdropTint.frame = layout.sidebar
    backdropTint.isHidden = sidebarBackdrop.isHidden
    revealedPanel.frame = floating
    revealedPanel.layer?.shadowPath = CGPath(
      roundedRect: revealedPanel.bounds, cornerWidth: 10, cornerHeight: 10, transform: nil)
    revealedBackground.frame = revealedPanel.bounds
    revealedTint.frame = revealedBackground.bounds
    for pane in [card, secondCard] {
      pane.isBare = model.isPageFullscreen
      pane.showsToolbar = model.showsPageHeader
    }
    // Centred on the card, or the focused pane, 3 pt below the window's top
    // with the card 10 pt in.
    let activePane = focusedCard.frame
    loadingIndicator.isHidden = model.isPageFullscreen
    loadingIndicator.frame = CGRect(
      x: (split == nil ? layout.card : activePane).midX - LoadingIndicatorModel.trackWidth / 2 - 4,
      y: layout.card.minY - WindowLayout.shownInset + LoadingIndicatorModel.topOffset,
      width: LoadingIndicatorModel.trackWidth + 8, height: LoadingIndicatorModel.height)
    resizeHandle.isHidden = model.sidebar.isHidden || model.isPageFullscreen
    resizeHandle.frame = CGRect(x: layout.sidebar.maxX - 3, y: 0, width: 6, height: bounds.height)
    if let controls = window as? any ClairWindowControls {
      WindowControlsPlacement(sidebar: sidebarFrame, isPageFullscreen: model.isPageFullscreen).apply(to: controls)
      readWindowControls(sidebar: sidebarFrame)
    }
    layoutOverlays(card: layout.card)
    updateRevealTracking()
  }

  // MARK: Split view (add-split-view design D3, D8)

  /// The split the window lays out, if any.
  private var split: ShownSplit? {
    model.isPageFullscreen ? nil : model.shownSplit
  }

  /// The card of the focused pane, or the single page's. In page full
  /// screen the focused pane's page fills the window from its own card.
  var focusedCard: PageCardView {
    model.shownSplit?.focusedIndex == 1 ? secondCard : card
  }

  /// The card showing `tabID`: a pane's while split, its Peek's parent's for
  /// a Peek, or the single page's.
  func card(showing tabID: TabID) -> PageCardView {
    guard let split = model.shownSplit else { return card }
    let paneID = model.allTabs.first { $0.tabID == tabID }.map { $0.peekParentID != ClairTabIDNone ? $0.peekParentID : $0.tabID }
    return split.index(of: paneID ?? tabID) == 1 ? secondCard : card
  }

  /// The page area the panes share, as the last layout placed it.
  private(set) var pageArea: CGRect = .zero

  private func layoutPanes(area: CGRect) {
    pageArea = area
    pageDrop.frame = area
    if let split {
      let ratio = model.liveRatio(of: split) ?? split.ratio
      let panes = SplitLogic.paneFrames(in: area, ratio: ratio)
      card.frame = panes[0]
      secondCard.frame = panes[1]
      card.isHidden = false
      secondCard.isHidden = false
      // A Peek covers the divider with the page area.
      splitDivider.isHidden = card.isPeeking || secondCard.isPeeking
      splitDivider.frame = SplitLogic.dividerFrame(in: area, ratio: ratio)
      splitDivider.areaMinX = area.minX
      card.showsFocusRing = split.focusedIndex == 0
      secondCard.showsFocusRing = split.focusedIndex == 1
      card.peekButtonCount = 2
      secondCard.peekButtonCount = 2
      card.paneIndex = 0
      secondCard.paneIndex = 1
      // A Peek covers the page area, over the other pane (D11): the leading
      // pane's goes over the trailing pane, which is above it otherwise. Both
      // stay below the find field, the notice and the command bar.
      for pane in [card, secondCard] {
        pane.peekArea = pane.isPeeking ? area.offsetBy(dx: -pane.frame.minX, dy: -pane.frame.minY) : nil
      }
      card.layer?.zPosition = 0
      secondCard.layer?.zPosition = card.isPeeking ? -1 : 0
    } else if model.isPageFullscreen, model.shownSplit?.focusedIndex == 1 {
      // The trailing pane's page in page full screen fills the window from
      // its card; the leading pane's hides.
      secondCard.frame = area
      secondCard.isHidden = false
      card.isHidden = true
      splitDivider.isHidden = true
      for pane in [card, secondCard] {
        pane.showsFocusRing = false
        pane.peekButtonCount = 3
        pane.paneIndex = nil
        pane.peekArea = nil
        pane.layer?.zPosition = 0
      }
    } else {
      // A tab dragged over a single page slides it to the other half (D8).
      let frame: CGRect =
        if case .half(let side) = model.pageDrop {
          SplitLogic.slidFrame(in: area, dropSide: side)
        } else {
          area
        }
      if card.frame != frame, !card.frame.isEmpty, model.pageDrop != nil || slidForDrop {
        NSAnimationContext.runAnimationGroup { context in
          context.duration = SplitLogic.slideDuration
          context.timingFunction = CAMediaTimingFunction(name: .easeOut)
          card.animator().frame = frame
        }
      } else {
        card.frame = frame
      }
      slidForDrop = model.pageDrop != nil
      card.isHidden = false
      secondCard.isHidden = true
      splitDivider.isHidden = true
      card.showsFocusRing = false
      card.peekButtonCount = 3
      card.paneIndex = nil
      card.peekArea = nil
      card.layer?.zPosition = 0
      secondCard.layer?.zPosition = 0
    }
  }

  /// Whether the page was last slid aside for a drag, so it slides back.
  private var slidForDrop = false

  /// A Peek of either pane takes clicks over the page area, above the other
  /// pane (D11).
  override func hitTest(_ point: NSPoint) -> NSView? {
    if split != nil, commandBarHost == nil {
      for pane in [card, secondCard] where pane.isPeeking {
        if let hit = pane.hitTest(point), hit !== pane {
          return hit
        }
      }
    }
    return super.hitTest(point)
  }

  /// The toast's bottom edge above the page area's: 16 pt, and the 20 pt
  /// that the SwiftUI toast's hosting view had below it, as measured on
  /// `main` (migrate-window-to-appkit D15, as built). That view took the
  /// clicks 20 pt above and below the toast too.
  static let toastBottom: CGFloat = 36
  static let toastClickOutset: CGFloat = 20

  private func layoutOverlays(card: CGRect) {
    func fit(_ view: NSView?, maxWidth: CGFloat) -> CGSize {
      guard let view else { return .zero }
      let size = view.fittingSize
      return CGSize(width: min(size.width, maxWidth), height: size.height)
    }
    // add-split-view D3: find, the notice and the command bar follow the
    // focused pane; the toasts the page area.
    let focused = focusedCard
    let pane = split == nil ? card : focused.frame
    if let findHost {
      let size = fit(findHost, maxWidth: pane.width - 20)
      // Below the toolbar while it shows (add-page-toolbar D7).
      findHost.frame = CGRect(
        x: pane.maxX - size.width - 10, y: pane.minY + focused.contentTop + 10, width: size.width,
        height: size.height)
    }
    if let statusView {
      // At the Peek's corner while a Peek shows (add-peek design D11), or at
      // the corner of the pane holding the link (add-split-view D13a).
      let holder = self.card(showing: model.statusTabID)
      let holderFrame = split == nil ? card : holder.frame
      let inPeek = holder.isPeeking && model.allTabs.contains {
        $0.tabID == model.statusTabID && $0.peekParentID != ClairTabIDNone
      }
      let page = holder.isPeeking && (split == nil || inPeek) ? convert(holder.activePageFrame, from: holder) : holderFrame
      let size = statusView.size(maxWidth: page.width / 2)
      statusView.frame = CGRect(x: page.minX + 8, y: page.maxY - size.height - 8, width: size.width, height: size.height)
    }
    if let toastView {
      let size = toastView.size(maxWidth: card.width - 40)
      toastView.frame = CGRect(
        x: card.midX - size.width / 2, y: card.maxY - size.height - Self.toastBottom, width: size.width,
        height: size.height)
    }
    // 8 pt inside the card's top-trailing corner, as in Arc; the view has a
    // margin around the popup for its shadow.
    let noticeSize = noticeView.size()
    let margin = NoticePopupView.margin
    noticeView.frame = CGRect(
      x: pane.maxX - 8 + margin - noticeSize.width, y: pane.minY + focused.contentTop + 8 - margin,
      width: noticeSize.width, height: noticeSize.height)
    if noticeView !== subviews.last {
      addSubview(noticeView)
    }
    if let commandBarHost {
      commandBarScrim.frame = bounds
      let width = min(CommandBarView.width, bounds.width - 40)
      commandBarHost.frame.size.width = width
      let height = commandBarHost.fittingSize.height
      // Whole points, so its hairline border stays one crisp pixel.
      // Centred on the focused pane while split, inside the window (D13b).
      let minX = SplitLogic.commandBarMinX(width: width, pane: split == nil ? nil : pane, bounds: bounds)
      commandBarHost.frame = CGRect(
        x: minX.rounded(), y: CommandBarView.top(inWindowHeight: bounds.height),
        width: width.rounded(), height: height)
    }
  }

  // MARK: Window controls (place-traffic-lights-with-appkit D3b)

  /// Reads where AppKit put the close and zoom buttons, as accessibility
  /// reports them, so the top row lines up with them. Re-tiling is
  /// synchronous, so they're already at the place just set; hidden ones are
  /// left alone until they show.
  private func readWindowControls(sidebar: CGRect) {
    // In full screen the buttons live in the title bar's own window, so
    // their frames say nothing about this one.
    guard let window, !model.isPageFullscreen, !window.styleMask.contains(.fullScreen),
      let close = window.standardWindowButton(.closeButton),
      let zoom = window.standardWindowButton(.zoomButton),
      !close.isHidden, !zoom.isHidden
    else { return }
    func topLeft(_ screenRect: CGRect) -> CGRect {
      let rect = window.convertFromScreen(screenRect)
      return CGRect(x: rect.minX, y: window.frame.height - rect.maxY, width: rect.width, height: rect.height)
    }
    let closeFrame = topLeft(close.accessibilityFrame())
    let zoomFrame = topLeft(zoom.accessibilityFrame())
    guard closeFrame.width > 0, zoomFrame.width > 0 else { return }
    let read = WindowControlsMetrics(
      centreY: closeFrame.midY - sidebar.minY, trailingX: zoomFrame.maxX - sidebar.minX)
    if read.differs(from: model.windowControls) {
      model.windowControls = read
      if model.sidebar.width < read.narrowestSidebar {
        model.sidebar.width = read.narrowestSidebar
      }
    }
  }

  // MARK: Hover reveal (design D12)

  private var revealTrackingArea: NSTrackingArea?
  private var sidebarPopoverWasOpen = false

  /// The area that reveals the hidden sidebar, or hides it again once the
  /// pointer leaves; nil while the sidebar shows.
  private var revealTrackingRect: CGRect? {
    guard model.sidebar.isHidden, !model.isPageFullscreen else { return nil }
    return model.sidebar.isRevealed
      ? WindowLayout.revealedSidebar(size: bounds.size, width: model.sidebar.width, revealed: 1).insetBy(dx: -8, dy: -8)
      : CGRect(x: 0, y: 0, width: Self.revealStripWidth, height: bounds.height)
  }

  /// Replaces the tracking area only when its rect changes: a new area starts
  /// with the pointer outside, so rebuilding it on every layout would lose an
  /// entry already under way.
  private func updateRevealTracking() {
    let rect = revealTrackingRect
    guard rect != revealTrackingArea?.rect else { return }
    if let revealTrackingArea {
      removeTrackingArea(revealTrackingArea)
    }
    revealTrackingArea = nil
    guard let rect else {
      updateOvershootMonitoring()
      return
    }
    let area = NSTrackingArea(
      rect: rect, options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow], owner: self)
    addTrackingArea(area)
    revealTrackingArea = area
    updateOvershootMonitoring()
    checkPointer()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let revealTrackingArea {
      removeTrackingArea(revealTrackingArea)
      self.revealTrackingArea = nil
    }
    updateRevealTracking()
  }

  /// A new tracking area doesn't report a pointer already inside it, so look
  /// where the pointer is: inside the area reveals, outside it conceals.
  private func checkPointer() {
    guard let window, let rect = revealTrackingArea?.rect else { return }
    if rect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
      startReveal()
    } else if isInOvershootZone(NSEvent.mouseLocation) {
      // Beside the window's leading edge: still in.
      startReveal()
    } else if model.sidebar.isRevealed {
      startConceal()
    }
  }

  // AppKit can still report an area this view has replaced, such as the
  // strip's exit once the revealed sidebar's area takes over; only the
  // current area counts.
  override func mouseEntered(with event: NSEvent) {
    guard event.trackingArea === revealTrackingArea else { return }
    startReveal()
  }

  // A move in the area starts the rest over. A mouse move carries no
  // tracking area (asking for one throws), so look where the pointer is.
  override func mouseMoved(with event: NSEvent) {
    super.mouseMoved(with: event)
    guard let rect = revealTrackingArea?.rect, rect.contains(convert(event.locationInWindow, from: nil)) else {
      return
    }
    restartReveal()
  }

  override func mouseExited(with event: NSEvent) {
    guard event.trackingArea === revealTrackingArea else { return }
    // Out through the window's left edge, as when the pointer overshoots
    // the strip: the area beside the window still counts, as in Arc. The
    // pointer comes from the window, so the area is wide. Where it left,
    // not where it is by now: a slow exit can still be on the edge, and a
    // fast one already far out.
    overshootIsWide = true
    let exit = window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? NSEvent.mouseLocation
    if isInOvershootZone(exit) {
      pointerIsBesideWindow = true
      startReveal()
    } else {
      startConceal()
    }
  }

  // MARK: Overshoot (Arc's reveal from beside the window)

  /// Whether a point on screen is in the area left of the key window, level
  /// with it. A point on the window's left edge counts: that's where a
  /// pointer leaving through it is last seen.
  private func isInOvershootZone(_ point: NSPoint) -> Bool {
    guard let window, window.isKeyWindow, revealTrackingArea != nil else { return false }
    let frame = window.frame
    let width = overshootIsWide ? Self.wideOvershootWidth : Self.overshootWidth
    return point.x <= frame.minX && point.x >= frame.minX - width
      && point.y >= frame.minY && point.y <= frame.maxY
  }

  /// Follows the pointer only while the sidebar is hidden and the window is
  /// key, so a window in the background costs nothing on mouse moves.
  private func updateOvershootMonitoring() {
    if revealTrackingArea != nil, window?.isKeyWindow == true {
      startOvershoot()
    } else {
      stopOvershoot()
    }
  }

  /// A local monitor, as Arc uses: the key window keeps getting mouse moves
  /// while the pointer is outside it (measured: every move beside the window,
  /// about 8 ms after it, and pages get no extra `mousemove`). The monitor
  /// only runs while the window is key, so Clair is the active app and no
  /// global monitor is needed. Moves only, not drags, as with the strip: a
  /// drag past the edge, such as a text selection, doesn't reveal the sidebar.
  private func startOvershoot() {
    guard overshootMonitors.isEmpty else { return }
    overshootMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
        MainActor.assumeIsolated { self?.overshootPointerMoved() }
        return event
      })
  }

  private func stopOvershoot() {
    overshootMonitors.removeAll()
    overshootIsWide = false
    pointerIsBesideWindow = false
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    windowObservers.forEach(NotificationCenter.default.removeObserver)
    windowObservers = []
    guard let window else { return }
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      windowObservers.append(
        center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { self?.updateOvershootMonitoring() }
        })
    }
    windowObservers.append(
      center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.stopOvershoot() }
      })
    updateOvershootMonitoring()
  }

  private func overshootPointerMoved() {
    guard let window else { return }
    let point = NSEvent.mouseLocation
    if window.frame.contains(point) {
      // In the window, its tracking areas decide; the area beside it widens.
      overshootIsWide = true
      pointerIsBesideWindow = false
      return
    }
    if isInOvershootZone(point) {
      overshootIsWide = true
      pointerIsBesideWindow = true
      restartReveal()
      return
    }
    overshootIsWide = false
    if pointerIsBesideWindow {
      pointerIsBesideWindow = false
      startConceal()
    }
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow == nil {
      stopOvershoot()
      windowObservers.forEach(NotificationCenter.default.removeObserver)
      windowObservers = []
    }
  }

  /// Reveals the sidebar after a short rest. Asking again while that wait is
  /// under way doesn't restart it: the tracking area is rebuilt whenever the
  /// window lays out, which could otherwise put the reveal off for good.
  private func startReveal() {
    guard model.sidebar.isHidden else { return }
    if revealTask != nil, revealTaskReveals { return }
    revealTask?.cancel()
    revealTask = nil
    guard !model.sidebar.isRevealed else { return }
    revealTaskReveals = true
    revealTask = Task { [weak self] in
      try? await Task.sleep(for: Self.revealRest)
      guard !Task.isCancelled, let self else { return }
      self.revealTask = nil
      self.model.sidebar.isRevealed = true
    }
  }

  /// The pointer moved where it reveals the sidebar: wait for it to rest
  /// again. Only moves restart the wait, not layout, which rebuilds the
  /// tracking area and asks `startReveal` again.
  private func restartReveal() {
    guard model.sidebar.isHidden, !model.sidebar.isRevealed else {
      startReveal()
      return
    }
    if revealTask != nil, revealTaskReveals {
      revealTask?.cancel()
      revealTask = nil
    }
    startReveal()
  }

  private func startConceal() {
    guard !model.isSidebarPopoverOpen else { return }
    if revealTask != nil, !revealTaskReveals { return }
    revealTask?.cancel()
    revealTask = nil
    guard model.sidebar.isRevealed else { return }
    revealTaskReveals = false
    revealTask = Task { [weak self] in
      try? await Task.sleep(for: Self.concealDelay)
      guard !Task.isCancelled, let self else { return }
      self.revealTask = nil
      guard !self.model.isSidebarPopoverOpen else { return }
      self.model.sidebar.isRevealed = false
    }
  }
}

/// Catches clicks outside the command bar, without dimming the page.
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

/// The sidebar's trailing edge, dragged to resize it (design D12).
final class SidebarResizeHandle: NSView {
  /// Called with the new width while dragging, and once more when it ends.
  var onResize: ((CGFloat, Bool) -> Void)?
  private var startX: CGFloat = 0
  private var startWidth: CGFloat = 0
  var currentWidth: () -> CGFloat = { SidebarState.defaultWidth }

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .resizeLeftRight)
  }

  override func mouseDown(with event: NSEvent) {
    startX = event.locationInWindow.x
    startWidth = currentWidth()
  }

  override func mouseDragged(with event: NSEvent) {
    onResize?(SidebarState.clamp(startWidth + event.locationInWindow.x - startX), false)
  }

  override func mouseUp(with event: NSEvent) {
    onResize?(SidebarState.clamp(startWidth + event.locationInWindow.x - startX), true)
  }
}

/// Where the window controls go (design D4; place-traffic-lights-with-appkit
/// D3): at Arc's offsets from the sidebar's top-leading corner, wherever the
/// sidebar is, and hidden once it's off the window or a page is in full
/// screen. The window's own title bar layout puts them there.
struct WindowControlsPlacement: Equatable {
  /// The close button's top-leading corner, from the sidebar's. Accessibility
  /// reports the buttons a point up and left of their frames, so this reads
  /// back as Arc's 12, 35 and 58 across and 16 down.
  static let offset = CGPoint(x: 13, y: 17)

  var origin: CGPoint
  var isHidden: Bool

  init(sidebar: CGRect, isPageFullscreen: Bool) {
    origin = CGPoint(x: sidebar.minX + Self.offset.x, y: sidebar.minY + Self.offset.y)
    isHidden = isPageFullscreen || sidebar.maxX <= 0
  }

  /// Sets what changed, so an unchanged place doesn't lay the title bar out.
  func apply(to controls: any ClairWindowControls) {
    if controls.windowControlsOrigin != origin {
      controls.windowControlsOrigin = origin
    }
    if controls.windowControlsHidden != isHidden {
      controls.windowControlsHidden = isHidden
    }
  }
}

extension NSHostingView {
  /// A hosting view without the title bar's safe area. The window's content
  /// view is full size and Clair lays its views out over all of it (design
  /// D4), so the sidebar's top row shares the traffic lights' line.
  static func edgeToEdge(rootView: Content) -> NSHostingView<Content> {
    let host = NSHostingView(rootView: rootView)
    host.safeAreaRegions = []
    return host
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

/// The fills over the sidebar's materials (design D18).
enum SidebarTint {
  /// Arc's dark sidebar, which measures (16, 19, 25) in a window capture.
  /// Opaque: any translucency lets the desktop behind the window lighten it.
  /// The window draws a colour about a quarter lighter than it's given, so
  /// these values measure as Arc's.
  static let dark = NSColor(srgbRed: 13 / 255, green: 14 / 255, blue: 19 / 255, alpha: 1)

  /// Over the window's material: nothing in Light Mode, Arc's near-black in
  /// Dark Mode, including incognito windows.
  static let window = NSColor(name: nil) { appearance in
    appearance.isDark ? dark : .clear
  }

  /// Over the window's material in full screen: Arc's near-black in Dark
  /// Mode, and in Light Mode the material's usual colour, (235, 236, 235) as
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

extension BrowserRootView: NSMenuItemValidation {
  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    menuItem.action == #selector(copyCurrentURL(_:)) ? canCopyURL() : true
  }
}
