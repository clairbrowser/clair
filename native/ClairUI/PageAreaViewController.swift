// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The page's item of the window's split view: the panes' split view, and
/// what lies around and over it.
///
/// It keeps what moves where the model says, a turn after it changes, never
/// in a layout pass: the half-page slide under a tab dragged onto the
/// page and the drop zone, from `model.pageDrop`, and the loading
/// indicator, from the active tab's load.
final class PageAreaViewController: NSViewController {
  let model: BrowserWindowModel
  let panes: PanesViewController
  let pageArea: PageAreaView
  /// Whether Reduce Motion is on: the system's setting, which tests replace.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  private var dropEffect: ModelEffect?
  private var loadingEffect: ModelEffect?
  /// The tab the loading indicator last showed, whose load it follows.
  private var loadingTab: TabID?
  /// Which slide is the latest: an earlier one's end changes nothing.
  private var slideMotion = 0
  /// Whether the panes are moving to a half, or back.
  private(set) var isSliding = false

  init(model: BrowserWindowModel) {
    self.model = model
    panes = PanesViewController(model: model)
    pageArea = PageAreaView(model: model, panes: panes)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    addChild(panes)
    view = pageArea
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    dropEffect = ModelEffect { [weak self] in self?.followDrop() }
    loadingEffect = ModelEffect { [weak self] in self?.followLoading() }
  }

  // MARK: A tab dragged onto the page

  /// The drop zone under a dragged tab, and the page's slide to the other
  /// half, a turn after the drag moves.
  private func followDrop() {
    let drop = model.pageDrop
    let inSplit = model.shownSplit != nil
    let fullScreen = model.isPageFullscreen
    ModelEffect.untracked { [weak self] in
      self?.place(drop: drop, inSplit: inSplit, fullScreen: fullScreen)
    }
  }

  /// Over a single page, the page slides to the half the pointer isn't
  /// over, and the zone shows behind it in the freed half; over a split,
  /// the pane under the pointer is the zone, in front of it, and nothing
  /// slides (`split-view`, "Dragging a tab onto the page", "Dropping on a
  /// split page"). A split the drop made, or page full screen, ends the
  /// slide at once.
  private func place(drop: SplitLogic.DropZone?, inSplit: Bool, fullScreen: Bool) {
    var shown = fullScreen ? nil : drop
    var side: SplitSide?
    switch shown {
    case .half(let half):
      if inSplit { shown = nil } else { side = half }
    case .pane:
      if !inSplit { shown = nil }
    case nil:
      break
    }
    pageArea.showDropZone(shown)
    guard pageArea.slideSide != side || isSliding && (inSplit || fullScreen) else { return }
    let animated = !inSplit && !fullScreen && pageArea.window?.isVisible == true && !reducesMotion()
    slideMotion += 1
    let motion = slideMotion
    isSliding = animated
    pageArea.isSlideMoving = animated
    // The pins' constants, animated by their own animator, which lays the
    // window out on each frame, so the panes' split view sizes its panes as
    // they move. Without animation, a group of no duration ends a slide under
    // way where the new one goes.
    WindowMotion.run({ [pageArea] context in
      context.duration = animated ? SplitLogic.slideDuration : 0
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      pageArea.slide(to: side)
    }) { [weak self] in
      guard let self, self.slideMotion == motion else { return }
      self.isSliding = false
      self.pageArea.isSlideMoving = false
      self.pageArea.needsLayout = true
    }
    if !animated { pageArea.layoutSubtreeIfNeeded() }
  }

  // MARK: The loading indicator

  /// Follows the active tab's load: a tab switch shows the new tab's state
  /// at once, without finishing the old one's.
  private func followLoading() {
    let tabID = model.activeTabID
    let isLoading = model.activeTab?.isLoading == true
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      let indicator = self.pageArea.loadingIndicator
      if let shown = self.loadingTab, shown != tabID {
        indicator.tabSwitched(isLoading: isLoading)
      } else {
        indicator.loadingChanged(isLoading)
      }
      self.loadingTab = tabID
    }
  }
}

/// The card's margins from the page area's edges, and how much of its edge
/// shows: its rounded corners and shadow.
struct CardMargins: Equatable {
  var leading: CGFloat
  /// The top, bottom and trailing margins.
  var others: CGFloat
  /// From 1, a card in its margins, to 0, one that fills the screen.
  var edgeShown: CGFloat

  /// With the page area starting `pageAreaEdge` from the window's leading
  /// edge, where the sidebar ends. In a window the card touches the sidebar
  /// and stops at its own margin as the sidebar slides away. In macOS full
  /// screen the card fills the screen once the sidebar has gone, and its
  /// margins and its edge go with the sidebar's last points, so they move
  /// with the slide. A page in full screen has none.
  init(pageAreaEdge: CGFloat, isWindowFullscreen: Bool, isPageFullscreen: Bool) {
    if isPageFullscreen {
      (leading, others, edgeShown) = (0, 0, 0)
    } else if isWindowFullscreen {
      edgeShown = min(1, max(0, pageAreaEdge / SidebarState.widthRange.lowerBound))
      (leading, others) = (0, Metrics.Window.shownInset * edgeShown)
    } else {
      (leading, others) = (max(0, Metrics.Window.hiddenInset - pageAreaEdge), Metrics.Window.shownInset)
      edgeShown = 1
    }
  }
}

/// The page area: the panes, with the inset above them that acts as the
/// window's title bar, the drop target for tabs dragged onto the page and
/// its zone, the Peek over the panes, the strips that drag the window from
/// the top of each pane's page, and the loading indicator.
///
/// Laid out by constraints. `cardGuide` is where the cards go: the page
/// area less the card's margins (`CardMargins`), which depend on where the
/// sidebar leaves the page area in the window. `layout()` sets them from
/// there, before its views are laid out: a constraint that preferred the
/// page area's edge would push the page area itself away from the window's
/// edge. The view reads the model in `updateConstraints()` and `layout()`,
/// which AppKit runs again when what they read changes.
final class PageAreaView: NSView {
  /// The narrowest the page area may be: the card's margin at the trailing
  /// edge and a split's gap, with no room for a page. The sidebar keeps its
  /// width in a narrow window and the page shrinks, so this only keeps the
  /// widest sidebar from asking the smallest window for more than it has.
  static let minimumWidth = Metrics.Window.shownInset + SplitLogic.gap

  /// The inset above the card, which acts as the window's title bar.
  let topInset = TitleBarAreaView()
  /// Where the cards go: the panes, at rest.
  let cardGuide = NSLayoutGuide()
  let panes: PanesViewController
  /// The panes' split view, and the view the controller gives it.
  var panesView: PanesSplitView { panes.panesView }
  private let panesRoot: NSView
  /// The single page, or a split's leading pane.
  let card: PageCardView
  /// A split's trailing pane; collapsed outside a split.
  let secondCard: PageCardView
  /// Takes tabs dragged onto the page.
  let pageDrop = PageDropView()
  /// The half or the pane a dragged tab would land in.
  let dropZone = DropZoneView()
  /// Move the window from the top of the page: the leading card's page and
  /// the trailing card's.
  let dragStrips = [PageTopDragStrip(), PageTopDragStrip()]
  /// Arc's loading capsule in the inset above the card.
  let loadingIndicator = LoadingIndicatorView()
  /// Where the pointer shows each pane's header's controls while the pane
  /// isn't focused: the leading card's and the trailing card's.
  let paneHoverBands = [PaneHoverBand(), PaneHoverBand()]
  /// Called after each layout of the page area, which places the panes.
  var onLayout: (() -> Void)?

  private let model: BrowserWindowModel
  private var insets: (
    leading: NSLayoutConstraint, top: NSLayoutConstraint, bottom: NSLayoutConstraint, trailing: NSLayoutConstraint
  )!
  /// The panes' edges: on the page area's at rest, and one of them half the
  /// page area in while slid to a half.
  private var leadingPin: NSLayoutConstraint!
  private var trailingPin: NSLayoutConstraint!
  /// Whether the pins move, which leaves their constants to the animation.
  var isSlideMoving = false
  /// The drop zone's four places: the two halves behind the panes, and the
  /// two panes in front of them, made once the cards are in the page area.
  private var zonePlaces: [SplitLogic.DropZone: [NSLayoutConstraint]] = [:]
  /// Whether what follows the cards themselves is made: the zone's places
  /// on the panes, the indicator's centres on them and the strip.
  private var followsCards = false
  private var shownZone: SplitLogic.DropZone?
  /// The loading indicator, centred on the card, or a split's focused pane.
  private var indicatorCentres: [NSLayoutConstraint] = []
  private var indicatorCentre = 0
  /// The half the panes are slid to, if any.
  private(set) var slideSide: SplitSide?

  init(model: BrowserWindowModel, panes: PanesViewController) {
    self.model = model
    self.panes = panes
    card = panes.cards[0]
    secondCard = panes.cards[1]
    // Loaded, so its items' views are in it.
    panesRoot = panes.view
    super.init(frame: .zero)
    wantsLayer = true
    addLayoutGuide(cardGuide)
    dropZone.isHidden = true
    // In the order they're drawn: the drop zone behind the panes until it's
    // a pane's, the strips over the panes' pages, the Peeks over both panes,
    // and the indicator in the inset.
    let content = paneHoverBands + [topInset, dropZone, panesRoot] + dragStrips
    for view in content + [pageDrop, card.peek, secondCard.peek, loadingIndicator] {
      addSubview(constrained: view)
    }
    let inset = Metrics.Window.shownInset
    insets = (
      cardGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
      cardGuide.topAnchor.constraint(equalTo: topAnchor, constant: inset),
      cardGuide.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
      cardGuide.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset)
    )
    // Just below required: a slid page's pin is the half of the width the
    // page area had at its last layout, which a window made narrower since
    // can't hold until the next one sets it again; then the pin gives way
    // for that pass, where a required one would conflict with the panes'
    // own widths (seen on a hosted runner).
    leadingPin = panesRoot.leadingAnchor.constraint(equalTo: cardGuide.leadingAnchor)
    trailingPin = panesRoot.trailingAnchor.constraint(equalTo: cardGuide.trailingAnchor)
    for pin in [leadingPin!, trailingPin!] {
      pin.priority = .init(NSLayoutConstraint.Priority.required.rawValue - 1)
    }
    func half(_ side: SplitSide) -> [NSLayoutConstraint] {
      [
        side == .leading
          ? dropZone.leadingAnchor.constraint(equalTo: cardGuide.leadingAnchor)
          : dropZone.trailingAnchor.constraint(equalTo: cardGuide.trailingAnchor),
        dropZone.widthAnchor.constraint(equalTo: cardGuide.widthAnchor, multiplier: 0.5, constant: -SplitLogic.gap / 2),
        dropZone.topAnchor.constraint(equalTo: cardGuide.topAnchor),
        dropZone.bottomAnchor.constraint(equalTo: cardGuide.bottomAnchor),
      ]
    }
    zonePlaces = [.half(.leading): half(.leading), .half(.trailing): half(.trailing)]
    indicatorCentres = [loadingIndicator.centerXAnchor.constraint(equalTo: cardGuide.centerXAnchor)]
    NSLayoutConstraint.activate(
      [
        insets.leading, insets.top, insets.bottom, insets.trailing,
        topInset.topAnchor.constraint(equalTo: topAnchor),
        topInset.leadingAnchor.constraint(equalTo: leadingAnchor),
        topInset.trailingAnchor.constraint(equalTo: trailingAnchor),
        topInset.bottomAnchor.constraint(equalTo: cardGuide.topAnchor),
        leadingPin, trailingPin,
        panesRoot.topAnchor.constraint(equalTo: cardGuide.topAnchor),
        panesRoot.bottomAnchor.constraint(equalTo: cardGuide.bottomAnchor),
        pageDrop.leadingAnchor.constraint(equalTo: cardGuide.leadingAnchor),
        pageDrop.trailingAnchor.constraint(equalTo: cardGuide.trailingAnchor),
        pageDrop.topAnchor.constraint(equalTo: cardGuide.topAnchor),
        pageDrop.bottomAnchor.constraint(equalTo: cardGuide.bottomAnchor),
        loadingIndicator.topAnchor.constraint(equalTo: topAnchor, constant: LoadingIndicatorModel.topOffset),
        indicatorCentres[0],
      ] + PageCardView.pin(card.peek, to: panesRoot) + PageCardView.pin(secondCard.peek, to: panesRoot))
    followCards()
    // The cards' shadows fall past the panes' edges, into the margins.
    for view in [panesRoot, panesView] as [NSView] {
      view.clipsToBounds = false
      view.layer?.masksToBounds = false
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The split view wraps its item's view in a view of its own, which
  /// clips: the card's shadow, which falls on the sidebar beside it as on
  /// `main`, would end at the item's edge.
  override func viewDidMoveToSuperview() {
    super.viewDidMoveToSuperview()
    guard let wrapper = superview, !(wrapper is NSSplitView) else { return }
    wrapper.clipsToBounds = false
    wrapper.layer?.masksToBounds = false
  }

  /// Makes what follows the cards, once the split view holds them: the
  /// drop zone over each pane, the indicator over each, and the strip at the
  /// top of each pane's page.
  private func followCards() {
    guard !followsCards, card.isDescendant(of: self), secondCard.isDescendant(of: self) else { return }
    followsCards = true
    zonePlaces[.pane(0)] = PageCardView.pin(dropZone, to: card)
    zonePlaces[.pane(1)] = PageCardView.pin(dropZone, to: secondCard)
    indicatorCentres += [card.centerXAnchor, secondCard.centerXAnchor].map {
      loadingIndicator.centerXAnchor.constraint(equalTo: $0)
    }
    let reach = Metrics.PageHeader.height + Metrics.PageHeader.otherPaneReach
    for (band, pane) in zip(paneHoverBands, [card, secondCard]) {
      NSLayoutConstraint.activate([
        band.topAnchor.constraint(equalTo: topAnchor),
        band.leadingAnchor.constraint(equalTo: pane.leadingAnchor),
        band.trailingAnchor.constraint(equalTo: pane.trailingAnchor),
        band.bottomAnchor.constraint(equalTo: pane.topAnchor, constant: reach),
      ])
    }
    for (strip, pane) in zip(dragStrips, [card, secondCard]) {
      let page = pane.surface.pageGuide
      // From the card's top, its header and infobars included, so what they
      // take comes off the strip, down to nothing.
      let bottom = strip.bottomAnchor.constraint(equalTo: pane.topAnchor, constant: PageTopWindowDrag.reach)
      bottom.priority = .pageContent
      NSLayoutConstraint.activate([
        strip.topAnchor.constraint(equalTo: page.topAnchor),
        strip.leadingAnchor.constraint(equalTo: page.leadingAnchor),
        strip.trailingAnchor.constraint(equalTo: page.trailingAnchor),
        strip.bottomAnchor.constraint(lessThanOrEqualTo: page.bottomAnchor),
        bottom,
      ])
    }
  }

  /// The loading indicator's place.
  override func updateConstraints() {
    followCards()
    var centre = model.isPageFullscreen ? 0 : (model.shownSplit.map { $0.focusedIndex + 1 } ?? 0)
    if centre >= indicatorCentres.count { centre = 0 }
    if centre != indicatorCentre {
      indicatorCentres[indicatorCentre].isActive = false
      indicatorCentres[centre].isActive = true
      indicatorCentre = centre
    }
    super.updateConstraints()
  }

  override func layout() {
    let fullScreen = model.isPageFullscreen
    loadingIndicator.isHidden = fullScreen
    topInset.isHidden = fullScreen
    // Over the page alone: not behind a Peek, nor over a crashed page.
    for (strip, pane) in zip(dragStrips, [card, secondCard]) {
      let isShown = pane === card || model.shownSplit != nil
      strip.isHidden = !isShown || pane.isPeeking || pane.pageView == nil || pane.crashedView != nil
    }
    if !followsCards { needsUpdateConstraints = true }
    // The window's content view fills it, so its leading edge is the
    // window's.
    let margins = CardMargins(
      pageAreaEdge: convert(NSPoint.zero, to: nil).x, isWindowFullscreen: model.isWindowFullscreen,
      isPageFullscreen: fullScreen)
    if insets.leading.constant != margins.leading { insets.leading.constant = margins.leading }
    if insets.top.constant != margins.others {
      insets.top.constant = margins.others
      insets.bottom.constant = -margins.others
      insets.trailing.constant = -margins.others
    }
    for card in [card, secondCard] { card.edgeShown = margins.edgeShown }
    dropZone.cornerRadius = PageCardView.cornerRadius * margins.edgeShown
    // A page slid to a half keeps to it as the page area resizes.
    if slideSide != nil, !isSlideMoving {
      let pins = pinConstants(for: slideSide, inWidth: bounds.width - margins.leading - margins.others)
      if leadingPin.constant != pins.leading { leadingPin.constant = pins.leading }
      if trailingPin.constant != pins.trailing { trailingPin.constant = pins.trailing }
    }
    super.layout()
    onLayout?()
  }

  // MARK: Split view

  /// The focused pane's card, or the single page's. In page full screen the
  /// focused pane's page fills the window from its own card.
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

  /// The divider's centre in `view`'s coordinates, where the panes meet
  /// now, or nil without a split.
  func dividerMidX(in view: NSView) -> CGFloat? {
    let panesView = self.panesView
    let divider = panesView.dividerRect
    guard !divider.isEmpty else { return nil }
    return view.convert(CGPoint(x: divider.midX, y: divider.midY), from: panesView).x
  }

  /// Shows the drop zone in one of its places, or hides it: the halves
  /// behind the panes, which slide away from them, and the panes in front.
  func showDropZone(_ zone: SplitLogic.DropZone?) {
    // A place not made yet shows nothing.
    let zone = zone.flatMap { zonePlaces[$0] == nil ? nil : $0 }
    guard zone != shownZone else { return }
    if let shownZone { NSLayoutConstraint.deactivate(zonePlaces[shownZone] ?? []) }
    shownZone = zone
    dropZone.isHidden = zone == nil
    guard let zone else { return }
    NSLayoutConstraint.activate(zonePlaces[zone] ?? [])
    let inFront: Bool = if case .pane = zone { true } else { false }
    order(dropZone, inFrontOf: panesRoot, inFront)
  }

  /// Moves the panes, as a whole, to the half `side` doesn't free, or back
  /// to the whole page area, through their pins' animators, in the current
  /// animation group. The page stays in its pane.
  func slide(to side: SplitSide?) {
    slideSide = side
    let pins = pinConstants(for: side, inWidth: cardGuide.frame.width)
    leadingPin.animator().constant = pins.leading
    trailingPin.animator().constant = pins.trailing
  }

  /// The pins' constants for the panes slid to the half `side` doesn't
  /// free, in cards' room `width` wide: the half beside the gap, as a
  /// split's equal panes.
  private func pinConstants(for side: SplitSide?, inWidth width: CGFloat) -> (leading: CGFloat, trailing: CGFloat) {
    let halves = SplitLogic.paneFrames(in: CGRect(x: 0, y: 0, width: width, height: 0), ratio: 0.5)
    if side == nil { return (0, 0) }
    // A tab over the trailing half: the page takes the leading half.
    return side == .trailing ? (0, -(halves[1].width + SplitLogic.gap)) : (halves[0].width + SplitLogic.gap, 0)
  }

  /// Whether the panes are on both edges of the page area, at rest.
  var panesAtRest: Bool { slideSide == nil && leadingPin.constant == 0 && trailingPin.constant == 0 }

  /// Puts `view` just in front of `other`, or just behind it, without
  /// taking it out of the view, which would drop its constraints.
  private func order(_ view: NSView, inFrontOf other: NSView, _ inFront: Bool) {
    var order = subviews.filter { $0 !== view }
    guard let index = order.firstIndex(where: { $0 === other }) else { return }
    order.insert(view, at: inFront ? index + 1 : index)
    orderSubviews(order)
  }
}

/// The top of a pane, from the window's top to a little below its header,
/// where the pointer shows the header's controls while the pane isn't
/// focused, as in Arc (split-view spec, "Controls of the other pane"). It
/// takes no clicks: the header and the page under it do.
final class PaneHoverBand: NSView {
  /// Called as the pointer enters (true) or leaves the band.
  var onHover: ((Bool) -> Void)?
  private var hoverArea: NSTrackingArea?

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func isAccessibilityElement() -> Bool { false }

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
}
