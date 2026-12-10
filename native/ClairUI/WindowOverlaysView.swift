// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What shows over the page and the window (adopt-idiomatic-appkit-window
/// D2): find, the link status, the toast, the notice, and the command bar
/// with its scrim, above the sidebar.
///
/// An island until the overlays' own phase (D7): the root view controller
/// pins it to the window's edges, and it sets its overlays' frames in
/// `layout()`, from the cards the page area last placed, which lays it out
/// again after each of its own layouts. It takes no clicks itself: a press
/// where no overlay shows goes to the window below it.
final class WindowOverlaysView: NSView {
  private let model: BrowserWindowModel
  private let pageArea: PageAreaView
  /// The sidebar, docked or revealed, which the scrim leaves its presses.
  private let sidebar: NSView

  var findView: FindBarView? { didSet { replace(oldValue, with: findView) } }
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
          needsLayout = true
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
  var commandBarView: CommandBarPanelView? { didSet { replace(oldValue, with: commandBarView, scrim: true) } }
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

  /// The toast's bottom edge above the page area's, and how far above and
  /// below the toast its clicks reach (migrate-window-to-appkit D15).
  static let toastBottom: CGFloat = 36
  static let toastClickOutset: CGFloat = 20

  init(model: BrowserWindowModel, pageArea: PageAreaView, sidebar: NSView) {
    self.model = model
    self.pageArea = pageArea
    self.sidebar = sidebar
    noticeView = NoticePopupView(state: model.notice)
    super.init(frame: .zero)
    commandBarScrim.isHidden = true
    commandBarScrim.passesThrough = { [weak self] point in self?.sidebarTakesPress(at: point) ?? false }
    addSubview(noticeView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Only the overlays take presses; the rest goes to the window below.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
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
    commandBarScrim.isHidden = commandBarView == nil
    updateCommandBarMonitoring()
    needsLayout = true
  }

  // MARK: Presses in the sidebar while the command bar shows

  /// Whether a press at `point`, in this view's coordinates, is the
  /// sidebar's, past the scrim.
  private func sidebarTakesPress(at point: NSPoint) -> Bool {
    !sidebar.isHiddenOrHasHiddenAncestor && sidebar.window === window
      && convert(sidebar.bounds, from: sidebar).contains(point)
  }

  private func updateCommandBarMonitoring() {
    guard commandBarView != nil else {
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
    guard commandBarView != nil, let window, event.window === window, let content = window.contentView,
      let frame = content.superview
    else { return }
    let point = frame.convert(event.locationInWindow, from: nil)
    guard let hit = content.hitTest(point), hit.isDescendant(of: sidebar) else { return }
    onSidebarPressUnderCommandBar?(event)
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    layoutOverlays()
  }

  /// The split the window lays out, if any.
  private var split: ShownSplit? {
    model.isPageFullscreen ? nil : model.shownSplit
  }

  private func layoutOverlays() {
    // The page area's cards, in this view's coordinates.
    let card = convert(pageArea.paneArea, from: pageArea)
    // add-split-view D3: find, the notice and the command bar follow the
    // focused pane; the toasts the page area.
    let focused = pageArea.focusedCard
    let pane = split == nil ? card : convert(focused.bounds, from: focused)
    if let findView {
      let size = findView.size(maxWidth: pane.width - 20)
      // Below the toolbar while it shows (add-page-toolbar D7).
      findView.frame = CGRect(
        x: pane.maxX - size.width - 10, y: pane.minY + focused.contentTop + 10, width: size.width,
        height: size.height)
    }
    if let statusView {
      // At the Peek's corner while a Peek shows (add-peek design D11), or at
      // the corner of the pane holding the link (add-split-view D13a).
      let holder = pageArea.card(showing: model.statusTabID)
      let holderFrame = split == nil ? card : convert(holder.bounds, from: holder)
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
    if let commandBarView {
      commandBarScrim.frame = bounds
      let width = min(CommandBarPanelView.Metrics.width, bounds.width - 40)
      // Its rows' height, which grows downwards from its top (design D18).
      let height = commandBarView.preferredHeight
      // Whole points, so its hairline border stays one crisp pixel.
      // Centred on the focused pane while split, inside the window (D13b).
      let minX = SplitLogic.commandBarMinX(width: width, pane: split == nil ? nil : pane, bounds: bounds)
      commandBarView.frame = CGRect(
        x: minX.rounded(), y: CommandBarPanelView.top(inWindowHeight: bounds.height),
        width: width.rounded(), height: height)
    }
  }
}
