// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What shows over the page and the window: find, the link status, the
/// notice, and the command bar with its scrim, above the sidebar; and a
/// download's glyph on its way to the downloads button.
///
/// Pinned to the window's edges, it places its overlays by constraints to
/// the root's layout guides: find and the notice at the focused pane's
/// top-trailing corner, below its header; the link status at the bottom-leading corner of the page that holds
/// the link, or its Peek; the command bar a third of the way down the window,
/// centred on it, or over the focused pane's middle for its URL. Each is as big as its
/// content, and no bigger than its room, which it holds to at `.overlayFit`,
/// so none moves the page or the window. Which pane or Peek the link status
/// follows is read from the model as the constraints update. It takes no
/// clicks itself: a press where no overlay shows goes to the window below it.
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
  /// Whether the link status may be as wide as its page, to show a long
  /// address whole, or is cut short at `statusWidth`.
  var showsWholeStatus = false {
    didSet { statusCut?.isActive = !showsWholeStatus }
  }
  private var statusCut: NSLayoutConstraint?
  /// The popup in the focused pane's top-trailing corner, always in the
  /// window and above every other overlay; empty without a notice.
  let noticeView: NoticePopupView
  var commandBarView: CommandBarPanelView? { didSet { replace(oldValue, with: commandBarView) } }
  /// The suggestions under the developer bar's URL while it's edited, and the
  /// header whose URL it is. Set by `showSuggestions(_:under:)`.
  private(set) var suggestionsView: DeveloperSuggestionsView?
  private weak var suggestionsHeader: PageHeaderView?
  /// Called with a press elsewhere than on the URL's field or the suggestions,
  /// which goes on to what's there.
  var onPressOutsideAddress: (() -> Void)?
  private let addressMonitors = EventMonitors()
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
  /// Where a command bar over a pane may be: the window but for
  /// `commandBarPaneMargin` each side, or as wide as the command bar, in the
  /// window's middle, where that leaves less.
  private let commandBarRoomGuide = NSLayoutGuide()
  /// The command bar's place: the window's middle, or the focused pane's for
  /// its URL while split. Made once a command bar shows, and switched as the
  /// split comes and goes.
  private var commandBarPlaces: (window: [NSLayoutConstraint], pane: [NSLayoutConstraint])?

  /// Find's and the notice's inset from the focused pane's top-trailing
  /// corner, below its header; the link status's from its page's
  /// bottom-leading corner, and the least from the trailing edge.
  static let findInset: CGFloat = 10
  static let noticeInset = CGSize(width: 9, height: 8)
  static let statusInset: CGFloat = 8
  /// The link status's greatest width while it's cut short.
  static let statusWidth: CGFloat = 528
  /// The command bar's least margin to the window's edges.
  static let commandBarMargin: CGFloat = 40
  /// The least from the window's edges to a command bar over a split's pane.
  static let commandBarPaneMargin: CGFloat = 80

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
    addLayoutGuide(commandBarRoomGuide)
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
      // The room's own, which outlive each command bar. Its width is below a
      // command bar's, which may widen it.
      commandBarRoomGuide.centerXAnchor.constraint(equalTo: centerXAnchor),
      commandBarRoomGuide.topAnchor.constraint(equalTo: topAnchor, constant: Self.commandBarPaneMargin),
      commandBarRoomGuide.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.commandBarPaneMargin),
      Self.holding(
        commandBarRoomGuide.widthAnchor.constraint(equalTo: widthAnchor, constant: -2 * Self.commandBarPaneMargin),
        below: 10),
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
    if commandBarView == nil { commandBarPlaces = nil }
    updateCommandBarPlace()
    updateCommandBarMonitoring()
    needsUpdateConstraints = true
  }

  /// The least width of the suggestions under a URL, in a pane too narrow for
  /// one, and from their edges to their header's.
  static let suggestionsWidth: CGFloat = 340
  static let suggestionsInset: CGFloat = 8
  static let suggestionsTop: CGFloat = 4

  /// Shows `view` under the URL of `header`, or takes away the one that shows.
  func showSuggestions(_ view: DeveloperSuggestionsView?, under header: PageHeaderView?) {
    suggestionsView?.removeFromSuperview()
    suggestionsView = view
    suggestionsHeader = header
    addressMonitors.removeAll()
    guard let view, let header else { return }
    addSubview(constrained: view, positioned: .below, relativeTo: commandBarScrim)
    // Under the URL's field and as wide, but no narrower than its least width,
    // and inside the header where that would reach past an edge.
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: header.bottomAnchor, constant: Self.suggestionsTop),
      Self.holding(
        view.trailingAnchor.constraint(lessThanOrEqualTo: header.trailingAnchor, constant: -Self.suggestionsInset),
        below: 0),
      Self.holding(
        view.leadingAnchor.constraint(greaterThanOrEqualTo: header.leadingAnchor, constant: Self.suggestionsInset),
        below: 0),
      Self.holding(view.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.suggestionsWidth), below: 20),
      Self.holding(view.leadingAnchor.constraint(equalTo: header.host.leadingAnchor), below: 40),
      Self.holding(view.widthAnchor.constraint(equalTo: header.host.widthAnchor), below: 60),
    ])
    addressMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
        [weak self] event in
        self?.addressPressBegan(event)
        return event
      })
  }

  func addressPressBegan(_ event: NSEvent) {
    guard let suggestionsView, let window, event.window === window, let frame = window.contentView?.superview
    else { return }
    let hit = window.contentView?.hitTest(frame.convert(event.locationInWindow, from: nil))
    // The field's editor is in the field.
    let own = [suggestionsView, suggestionsHeader?.addressField, suggestionsHeader?.host] as [NSView?]
    guard !own.contains(where: { view in view.map { hit?.isDescendant(of: $0) == true } ?? false }) else { return }
    onPressOutsideAddress?()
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
      let cut = fitting(view.widthAnchor.constraint(lessThanOrEqualToConstant: Self.statusWidth))
      statusCut = cut
      cut.isActive = !showsWholeStatus
      return [
        view.leadingAnchor.constraint(equalTo: statusGuide.leadingAnchor, constant: Self.statusInset),
        view.bottomAnchor.constraint(equalTo: statusGuide.bottomAnchor, constant: -Self.statusInset),
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: statusGuide.widthAnchor, constant: -2 * Self.statusInset)),
      ]
    case commandBarView:
      // Its usual width, but in the window. The width holds above the text it
      // cuts short, so a long row's title doesn't widen it. Whole points, so
      // its hairline border stays one crisp pixel, which Auto Layout gives it.
      let width = view.widthAnchor.constraint(equalToConstant: CommandBarPanelView.Metrics.width)
      width.priority = .init(NSLayoutConstraint.Priority.overlayFit.rawValue - 5)
      commandBarPlaces = (
        [
          view.centerXAnchor.constraint(equalTo: centerXAnchor),
          view.topAnchor.constraint(equalTo: commandBarTopGuide.bottomAnchor),
        ],
        constraints(placingCommandBar: view, over: pane)
      )
      return [
        width,
        fitting(view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * Self.commandBarMargin)),
      ]
    default:
      return []
    }
  }

  /// The command bar centred on `pane`, its top a fixed way above the pane's
  /// middle, but inside its room, with space below for all its rows. In a
  /// window too short for that, its top keeps its distance.
  private func constraints(placingCommandBar view: NSView, over pane: NSLayoutGuide) -> [NSLayoutConstraint] {
    let metrics = CommandBarPanelView.Metrics.self
    let room = commandBarRoomGuide
    return [
      room.widthAnchor.constraint(greaterThanOrEqualTo: view.widthAnchor),
      Self.holding(view.leadingAnchor.constraint(greaterThanOrEqualTo: room.leadingAnchor), below: 0),
      Self.holding(view.trailingAnchor.constraint(lessThanOrEqualTo: room.trailingAnchor), below: 0),
      Self.holding(view.topAnchor.constraint(greaterThanOrEqualTo: room.topAnchor), below: 0),
      Self.holding(
        view.topAnchor.constraint(lessThanOrEqualTo: room.bottomAnchor, constant: -metrics.tallest), below: 10),
      Self.holding(view.centerXAnchor.constraint(equalTo: pane.centerXAnchor), below: 20),
      Self.holding(view.topAnchor.constraint(equalTo: pane.centerYAnchor, constant: -metrics.riseOverPane), below: 20),
    ]
  }

  /// `constraint` held `below` under `.overlayFit`.
  private static func holding(_ constraint: NSLayoutConstraint, below: Float) -> NSLayoutConstraint {
    constraint.priority = .init(NSLayoutConstraint.Priority.overlayFit.rawValue - below)
    return constraint
  }

  // MARK: Download flights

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

  /// The button over the page that a download lands on while the sidebar is
  /// hidden, from its way in to its way out.
  private(set) var downloadLanding: DownloadLandingView?

  /// The button there, or a new one, sliding in below the glyphs that fly to it and
  /// over the link status, whose corner it shares.
  func showDownloadLanding(animated: Bool) -> DownloadLandingView {
    if let downloadLanding, !downloadLanding.isLeaving { return downloadLanding }
    let view = DownloadLandingView()
    view.animated = animated
    view.onLeft = { [weak self, weak view] in
      view?.removeFromSuperview()
      if let self, self.downloadLanding === view { self.downloadLanding = nil }
    }
    downloadLanding = view
    addSubview(constrained: view, positioned: .below, relativeTo: noticeView)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: pageAreaGuide.leadingAnchor),
      view.bottomAnchor.constraint(equalTo: pageAreaGuide.bottomAnchor),
    ])
    layoutSubtreeIfNeeded()
    view.enter()
    return view
  }

  // MARK: Following the model

  /// The link status's page: a pane's card, its Peek's card, or the page
  /// area.
  private enum StatusPlace: Hashable {
    case pageArea
    case pane(Int)
    case peek(Int)
  }

  /// Where the link status goes: at the Peek's corner while a Peek shows,
  /// or at the corner of the pane holding the link, or of the page area.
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
    updateCommandBarPlace()
    // A page in full screen keeps the whole screen.
    let isPageFullscreen = model.isPageFullscreen
    downloadLanding?.isHidden = isPageFullscreen
    super.updateConstraints()
  }

  /// Puts the command bar in the window's middle, or, while split, over the
  /// focused pane's when the page chosen loads there, which New Tab's doesn't:
  /// the one turned off first, so the two never hold at once.
  private func updateCommandBarPlace() {
    guard let places = commandBarPlaces else { return }
    let split = !model.isPageFullscreen && model.shownSplit != nil
    let onPane = split && commandBarView?.model.mode == .currentTab
    let (off, on) = onPane ? (places.window, places.pane) : (places.pane, places.window)
    NSLayoutConstraint.deactivate(off)
    NSLayoutConstraint.activate(on)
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

  /// The notice, inside the focused pane's top-trailing corner, below its
  /// header, and no wider than the pane where its text can be cut short; the
  /// view has a margin around the popup for its shadow.
  private var noticePinned = false

  private func pinNotice() {
    guard !noticePinned, superview != nil else { return }
    noticePinned = true
    let margin = NoticePopupView.margin, inset = Self.noticeInset
    let fit = noticeView.widthAnchor.constraint(
      lessThanOrEqualTo: focusedPaneGuide.widthAnchor, constant: 2 * (margin - inset.width))
    fit.priority = .overlayFit
    NSLayoutConstraint.activate([
      noticeView.trailingAnchor.constraint(
        equalTo: focusedPaneGuide.trailingAnchor, constant: margin - inset.width),
      noticeView.topAnchor.constraint(equalTo: focusedPaneGuide.topAnchor, constant: inset.height - margin), fit,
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
