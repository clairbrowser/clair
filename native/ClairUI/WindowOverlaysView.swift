// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What shows over the page and the window (adopt-idiomatic-appkit-window
/// D2): find, the link status, the toast, the notice, and the command bar
/// with its scrim, above the sidebar; and a download's glyph on its way to
/// the downloads button.
///
/// Pinned to the window's edges, it places its overlays by constraints to
/// the root's layout guides (D6, rule 3): find and the notice at the focused
/// pane's top-trailing corner, below its header; the toast at the bottom of
/// the page area; the link status at the bottom-leading corner of the page
/// that holds the link, or its Peek; the command bar a third of the way down
/// the window, centred on it, or on the focused pane while split. Each is as
/// big as its content, and no bigger than its room, which it holds to at
/// `.overlayFit`, so none moves the page or the window. Which pane or Peek
/// the link status follows is read from the model as the constraints update
/// (D9). It takes no clicks itself: a press where no overlay shows goes to
/// the window below it.
final class WindowOverlaysView: NSView {
  private let model: BrowserWindowModel
  private let pageArea: PageAreaView
  /// The sidebar, docked or revealed, which the scrim leaves its presses.
  private let sidebar: NSView
  /// The root's guides: where the cards go, and the focused pane's page.
  private let pageAreaGuide: NSLayoutGuide
  private let focusedPaneGuide: NSLayoutGuide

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
  var commandBarView: CommandBarPanelView? { didSet { replace(oldValue, with: commandBarView) } }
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

  /// Where the link status goes: the page holding the link, which is a
  /// split's pane, a Peek, or the page area.
  private let statusGuide = NSLayoutGuide()
  private var statusPlaces: [StatusPlace: [NSLayoutConstraint]] = [:]
  private var statusPlace: StatusPlace?
  /// The command bar's top, a third of the way down the window.
  private let commandBarTopGuide = NSLayoutGuide()
  /// The command bar's centre: the window's, or the focused pane's while
  /// split. Made once a command bar shows, and switched as the split comes
  /// and goes.
  private var commandBarCentres: (window: NSLayoutConstraint, pane: NSLayoutConstraint)?

  /// The toast's bottom edge above the page area's, and how far above and
  /// below the toast its clicks reach (migrate-window-to-appkit D15).
  static let toastBottom: CGFloat = 36
  static let toastClickOutset: CGFloat = 20
  /// Find's and the notice's inset from the focused pane's top-trailing
  /// corner, below its header, as in Arc; the link status's from its page's
  /// bottom-leading corner.
  static let findInset: CGFloat = 10
  static let noticeInset: CGFloat = 8
  static let statusInset: CGFloat = 8
  /// The toast's and the command bar's least margin to their room's edges.
  static let toastMargin: CGFloat = 20
  static let commandBarMargin: CGFloat = 20

  init(
    model: BrowserWindowModel, pageArea: PageAreaView, sidebar: NSView, pageAreaGuide: NSLayoutGuide,
    focusedPaneGuide: NSLayoutGuide
  ) {
    self.model = model
    self.pageArea = pageArea
    self.sidebar = sidebar
    self.pageAreaGuide = pageAreaGuide
    self.focusedPaneGuide = focusedPaneGuide
    noticeView = NoticePopupView(state: model.notice)
    super.init(frame: .zero)
    addLayoutGuide(statusGuide)
    addLayoutGuide(commandBarTopGuide)
    commandBarScrim.isHidden = true
    commandBarScrim.passesThrough = { [weak self] point in self?.sidebarTakesPress(at: point) ?? false }
    addSubview(constrained: commandBarScrim)
    addSubview(constrained: noticeView)
    NSLayoutConstraint.activate([
      commandBarScrim.leadingAnchor.constraint(equalTo: leadingAnchor),
      commandBarScrim.trailingAnchor.constraint(equalTo: trailingAnchor),
      commandBarScrim.topAnchor.constraint(equalTo: topAnchor),
      commandBarScrim.bottomAnchor.constraint(equalTo: bottomAnchor),
      commandBarTopGuide.topAnchor.constraint(equalTo: topAnchor),
      commandBarTopGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
      commandBarTopGuide.widthAnchor.constraint(equalToConstant: 0),
      commandBarTopGuide.heightAnchor.constraint(
        equalTo: heightAnchor, multiplier: CommandBarPanelView.Metrics.topShare),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Only the overlays take presses; the rest goes to the window below.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }

  /// Pins what's in the guides' hierarchy, once it's the root's: the
  /// notice, and the link status's places.
  override func viewDidMoveToSuperview() {
    super.viewDidMoveToSuperview()
    needsUpdateConstraints = true
  }

  /// Puts `new` in place of `old`: an overlay below the scrim, but for the
  /// command bar above it, and all below the notice; and pins it to its
  /// room.
  private func replace(_ old: NSView?, with new: NSView?) {
    old?.removeFromSuperview()
    if let new {
      addSubview(constrained: new, positioned: .below, relativeTo: new === commandBarView ? noticeView : commandBarScrim)
      NSLayoutConstraint.activate(constraints(placing: new))
    }
    commandBarScrim.isHidden = commandBarView == nil
    if commandBarView == nil { commandBarCentres = nil }
    updateCommandBarCentre()
    updateCommandBarMonitoring()
    needsUpdateConstraints = true
  }

  /// The constraints that place an overlay, made as it's added.
  private func constraints(placing view: NSView) -> [NSLayoutConstraint] {
    func fitting(_ constraint: NSLayoutConstraint) -> NSLayoutConstraint {
      constraint.priority = .overlayFit
      return constraint
    }
    let pane = focusedPaneGuide
    switch view {
    case findView:
      return [
        view.trailingAnchor.constraint(equalTo: pane.trailingAnchor, constant: -Self.findInset),
        view.topAnchor.constraint(equalTo: pane.topAnchor, constant: Self.findInset),
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: pane.widthAnchor, constant: -2 * Self.findInset)),
      ]
    case statusView:
      // At most half its page's width.
      return [
        view.leadingAnchor.constraint(equalTo: statusGuide.leadingAnchor, constant: Self.statusInset),
        view.bottomAnchor.constraint(equalTo: statusGuide.bottomAnchor, constant: -Self.statusInset),
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: statusGuide.widthAnchor, multiplier: 0.5)),
      ]
    case toastView:
      let area = pageAreaGuide
      return [
        view.centerXAnchor.constraint(equalTo: area.centerXAnchor),
        view.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -Self.toastBottom),
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, constant: -2 * Self.toastMargin)),
      ]
    case commandBarView:
      // Arc's width, but in the window; centred, but inside it. Its width
      // holds above the text it cuts short, so a long row's title doesn't
      // widen it. Whole points, so its hairline border stays one crisp
      // pixel, which Auto Layout gives it.
      let width = view.widthAnchor.constraint(equalToConstant: CommandBarPanelView.Metrics.width)
      width.priority = .init(NSLayoutConstraint.Priority.overlayFit.rawValue - 5)
      let window = view.centerXAnchor.constraint(equalTo: centerXAnchor)
      let pane = view.centerXAnchor.constraint(equalTo: pane.centerXAnchor)
      for centre in [window, pane] { centre.priority = .init(NSLayoutConstraint.Priority.overlayFit.rawValue - 20) }
      commandBarCentres = (window, pane)
      return [
        view.topAnchor.constraint(equalTo: commandBarTopGuide.bottomAnchor),
        width,
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * Self.commandBarMargin)),
        fitting(view.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor)),
        fitting(view.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)),
      ]
    default:
      return []
    }
  }

  // MARK: Download flights (add-download-animation D3)

  /// The glyphs flying to the downloads button, each until it lands.
  var downloadFlights: [DownloadFlightView] { subviews.compactMap { $0 as? DownloadFlightView } }

  /// Adds a download's glyph above every overlay, at the top-left corner,
  /// in a right-to-left layout too, where its animation's transform moves it
  /// from; it leaves as it lands.
  func addDownloadFlight(_ view: DownloadFlightView) {
    addSubview(constrained: view)
    NSLayoutConstraint.activate([
      view.leftAnchor.constraint(equalTo: leftAnchor), view.topAnchor.constraint(equalTo: topAnchor),
    ])
  }

  // MARK: Following the model (D9)

  /// The link status's page: a pane's card, its Peek's card, or the page
  /// area.
  private enum StatusPlace: Hashable {
    case pageArea
    case pane(Int)
    case peek(Int)
  }

  /// Where the link status goes: at the Peek's corner while a Peek shows
  /// (add-peek design D11), or at the corner of the pane holding the link
  /// (add-split-view D13a), or of the page area.
  private func readStatusPlace() -> StatusPlace {
    let shown = model.shownSplit
    let split = model.isPageFullscreen ? nil : shown
    let peek = model.shownPeek
    let tabID = model.statusTabID
    let inPeek = peek != nil && peek?.peekID == tabID
    func pane(of tabID: TabID) -> Int { shown?.index(of: tabID) == 1 ? 1 : 0 }
    let holder = pane(of: inPeek ? peek?.parentID ?? tabID : tabID)
    // The Peek covers its parent's page: a link in it is the Peek's, and
    // outside a split the Peek is the only page that shows.
    if let peek, pane(of: peek.parentID) == holder, split == nil || inPeek {
      return .peek(holder)
    }
    return split == nil ? .pageArea : .pane(holder)
  }

  /// The view a place is a page of.
  private func view(of place: StatusPlace) -> NSView? {
    let cards = [pageArea.card, pageArea.secondCard]
    switch place {
    case .pageArea: return nil
    case .pane(let index): return cards[index]
    case .peek(let index): return cards[index].peek.card
    }
  }

  override func updateConstraints() {
    pinNotice()
    let place = readStatusPlace()
    if place != statusPlace, superview != nil {
      if let statusPlace { NSLayoutConstraint.deactivate(statusPlaces[statusPlace] ?? []) }
      let constraints = statusPlaces[place] ?? makeStatusPlace(place)
      statusPlaces[place] = constraints
      NSLayoutConstraint.activate(constraints)
      statusPlace = place
    }
    updateCommandBarCentre()
    super.updateConstraints()
  }

  /// Centres the command bar on the window, or on the focused pane while
  /// split (add-split-view D13b): the one turned off first, so the two never
  /// hold at once.
  private func updateCommandBarCentre() {
    guard let centres = commandBarCentres else { return }
    let split = !model.isPageFullscreen && model.shownSplit != nil
    let (off, on) = split ? (centres.window, centres.pane) : (centres.pane, centres.window)
    off.isActive = false
    on.isActive = true
  }

  /// The guide on the page `place` names, made the first time it's needed.
  private func makeStatusPlace(_ place: StatusPlace) -> [NSLayoutConstraint] {
    let guide = statusGuide
    if let view = view(of: place) {
      return [
        guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        guide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        guide.topAnchor.constraint(equalTo: view.topAnchor),
        guide.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      ]
    }
    return [
      guide.leadingAnchor.constraint(equalTo: pageAreaGuide.leadingAnchor),
      guide.trailingAnchor.constraint(equalTo: pageAreaGuide.trailingAnchor),
      guide.topAnchor.constraint(equalTo: pageAreaGuide.topAnchor),
      guide.bottomAnchor.constraint(equalTo: pageAreaGuide.bottomAnchor),
    ]
  }

  /// The notice, 8 pt inside the focused pane's top-trailing corner, below
  /// its header, as in Arc; the view has a margin around the popup for its
  /// shadow.
  private var noticePinned = false

  private func pinNotice() {
    guard !noticePinned, superview != nil else { return }
    noticePinned = true
    let margin = NoticePopupView.margin
    NSLayoutConstraint.activate([
      noticeView.trailingAnchor.constraint(
        equalTo: focusedPaneGuide.trailingAnchor, constant: margin - Self.noticeInset),
      noticeView.topAnchor.constraint(equalTo: focusedPaneGuide.topAnchor, constant: Self.noticeInset - margin),
    ])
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
}
