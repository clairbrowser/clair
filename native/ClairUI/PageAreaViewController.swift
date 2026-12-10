// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The page's item of the window's split view (adopt-idiomatic-appkit-window
/// D2, D4): the card, or a split's two panes, with what lies around them.
final class PageAreaViewController: NSViewController {
  let pageArea: PageAreaView

  init(model: BrowserWindowModel) {
    pageArea = PageAreaView(model: model)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    view = pageArea
  }
}

/// The page area: the card, or a split's two panes and the gap between them,
/// the inset above them that acts as the window's title bar, the drop target
/// for tabs dragged onto the page, and the loading indicator.
///
/// An island until the page area's own phase (D7): the split view places it
/// by constraints, and it sets its subviews' frames in `layout()`, which
/// reads the model, so AppKit lays it out again when what it read changes
/// (D9). The card keeps `main`'s inset on every edge but the sidebar's: it
/// touches the docked sidebar, and keeps the inset from the window's
/// leading edge as the sidebar slides away.
final class PageAreaView: NSView {
  /// The narrowest the page area may be: one page's minimum and the card's
  /// margin at the trailing edge. A split's panes keep their ratio below it
  /// (`split-view`), so it's one page's, not two.
  static let minimumWidth = SplitLogic.minimumPageWidth + Metrics.Window.shownInset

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
  private let model: BrowserWindowModel
  /// Called after each layout, which places the cards that the overlays
  /// follow.
  var onLayout: (() -> Void)?

  init(model: BrowserWindowModel) {
    self.model = model
    super.init(frame: .zero)
    wantsLayer = true
    addSubview(topInset)
    // Below both panes, so the leading pane's Peek can draw over the trailing
    // pane without rising above the window's overlays (add-split-view D11).
    topInset.wantsLayer = true
    topInset.layer?.zPosition = -2
    addSubview(card)
    secondCard.isHidden = true
    addSubview(secondCard)
    splitDivider.isHidden = true
    addSubview(splitDivider)
    addSubview(pageDrop)
    addSubview(loadingIndicator)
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

  /// The card's frame: inset from the page area's edges, but for the
  /// leading edge while the sidebar is docked beside it; the whole area in
  /// page full screen. The leading inset is what the sidebar leaves of the
  /// window's: as the sidebar slides away, the card's edge follows it, and
  /// stops at the inset.
  var cardArea: CGRect {
    if model.isPageFullscreen { return bounds }
    // The window's content view fills it, so its leading edge is the window's.
    let leadingInWindow = convert(NSPoint.zero, to: nil).x
    let leading = max(0, Metrics.Window.hiddenInset - leadingInWindow)
    let inset = Metrics.Window.shownInset
    return CGRect(
      x: leading, y: inset, width: max(0, bounds.width - leading - inset), height: max(0, bounds.height - 2 * inset))
  }

  override func layout() {
    super.layout()
    let area = cardArea
    layoutPanes(area: area)
    topInset.frame = CGRect(x: 0, y: 0, width: bounds.width, height: area.minY)
    topInset.isHidden = topInset.frame.isEmpty
    for pane in [card, secondCard] {
      pane.isBare = model.isPageFullscreen
      pane.showsToolbar = model.showsPageHeader
    }
    // Centred on the card, or the focused pane, 3 pt below the window's top
    // with the card 10 pt in.
    let activePane = focusedCard.frame
    loadingIndicator.isHidden = model.isPageFullscreen
    loadingIndicator.frame = CGRect(
      x: (split == nil ? area : activePane).midX - LoadingIndicatorModel.trackWidth / 2 - 4,
      y: area.minY - Metrics.Window.shownInset + LoadingIndicatorModel.topOffset,
      width: LoadingIndicatorModel.trackWidth + 8, height: LoadingIndicatorModel.height)
    onLayout?()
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
  private(set) var paneArea: CGRect = .zero

  private func layoutPanes(area: CGRect) {
    paneArea = area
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
    if split != nil {
      for pane in [card, secondCard] where pane.isPeeking {
        if let hit = pane.hitTest(convert(point, from: superview)), hit !== pane {
          return hit
        }
      }
    }
    return super.hitTest(point)
  }
}
