// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's content between the URL field and the footer: the Space's
/// header and tab list, sliding sideways to another Space's or following a
/// swipe between them, or the New Space form, which slides in from the right
/// in the Space's place and back out.
///
/// Each page, and the form, fills it by constraints; a slide moves their
/// layers (an animation's transform). Swapping the form and the page
/// and starting a slide aren't layout, so they follow the model in a
/// `ModelEffect`.
final class SpacePagerView: NSView {
  /// The slide to another Space and to the New Space form: a critically
  /// damped spring, within 1 % of its end at about 0.2 s. Tests slow it, and
  /// the next.
  var slideResponse: CGFloat = 0.205
  /// The cancelled form's way out, eased out, and the Space's way back.
  var cancelDuration: CFTimeInterval = 0.12

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue { page?.isSidebarHovered = isSidebarHovered } }
  }

  /// Runs as it's laid out.
  var onLayout: () -> Void = {}

  /// The page of the Space shown, while the form doesn't show.
  private(set) var page: SpacePageView?
  /// The page of the Space shown before, while it slides out.
  private(set) var outgoing: SpacePageView?
  private(set) var form: NewSpaceFormView?
  /// What slides out as the form comes or goes: the window's own page, which
  /// a form cancelled at once brings back, or the form.
  private(set) var leaving: NSView?
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The page of the Space a swipe uncovers, beside the page.
  private(set) var neighbour: (step: Int, page: SpacePageView)?
  /// The swipe under the fingers, and the Spaces it began between.
  private var swipe: (gesture: SpaceSwipe, shown: SpaceID, order: [SpaceID])?
  /// Whether the fingers lifted on another Space, which the window is to show.
  private var awaitsSpace = false
  /// How long the window may take to show it, as while its profile loads,
  /// before the content goes back. Tests shorten it.
  var spaceDeadline: TimeInterval = 2
  /// Ends a swipe's way back, or the wait for its Space.
  private var swipeTimer: Timer?
  /// The slide that runs, or waits for the pager's width.
  private var slide: SpaceSlide?
  private var slideStarted = false
  /// Ends the slide.
  private var endTimer: Timer?
  /// Ends the form's slide.
  private var formTimer: Timer?
  /// The top edge of each page and form in the pager.
  private var tops: [(view: NSView, edge: NSLayoutConstraint)] = []
  /// How far down the sidebar the pager last was without the form and with
  /// it, which hides the URL field and the favorites above.
  private var pagesTop: CGFloat?
  private var formTop: CGFloat?
  private var effect: ModelEffect?

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    wantsLayer = true
    // The page sliding out goes no further than the sidebar.
    layer?.masksToBounds = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      effect = nil
      endSwipe()
    } else if effect == nil {
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  /// The form in the pages' place while it shows, or the Space's page, and
  /// the slide the model asks for. Views come and go, and a slide starts,
  /// outside a layout pass.
  private func followModel() {
    let showsForm = model.newSpaceForm != nil
    let slide = model.spaceSlide
    let shown = model.shownSpaceID
    let awaitsSpace = model.spaceSwipe != nil
    ModelEffect.untracked { [weak self] in
      // The window shows the swipe's Space, or another one meanwhile.
      if let self, self.swipe.map({ $0.shown != shown }) ?? (self.awaitsSpace && !awaitsSpace) { self.endSwipe() }
      self?.show(form: showsForm, slide: slide)
    }
  }

  /// Starts the slide to the Space the window now shows, as it's told of it.
  /// A turn later, a frame could show that Space where the earlier one's
  /// content still is, or in its place before it slides there.
  func startSlide() {
    guard effect != nil, let slide = model.spaceSlide, slide.id != self.slide?.id else { return }
    page?.showModel()
    show(form: model.newSpaceForm != nil, slide: slide)
  }

  private func show(form showsForm: Bool, slide: SpaceSlide?) {
    if showsForm {
      // The form takes the pages' place, and the list starts again at its top
      // once the form goes. A slide under way ends, and the model forgets it.
      endSlide()
      endSwipe()
      if let id = slide?.id, model.spaceSlide?.id == id { model.spaceSlide = nil }
      if form == nil { showForm() }
      return
    }
    // A form that goes with no slide to another Space was cancelled.
    if form != nil || page == nil { hideForm(slides: slide == nil) }
    guard slide?.id != self.slide?.id else { return }
    endFormSlide()
    endSlide()
    endSwipe()
    self.slide = slide
    layoutSubtreeIfNeeded()
    startSlideIfLaidOut()
  }

  // MARK: The New Space form

  /// Whether the form slides: in a pager laid out in a window, without Reduce
  /// Motion.
  private var slidesForm: Bool { window != nil && bounds.width > 0 && !reducesMotion() }

  /// The form in the page's place, sliding in from the right as the page
  /// leaves to the left.
  private func showForm() {
    endFormSlide()
    let form = NewSpaceFormView(model: model, actions: actions)
    // A layer of its own at once, for the slide to move.
    form.wantsLayer = true
    fill(with: form)
    self.form = form
    let page = page
    self.page = nil
    guard slidesForm, let page else {
      page?.removeFromSuperview()
      return
    }
    layoutSubtreeIfNeeded()
    page.isLeaving = true
    leaving = page
    let duration = spring(form, from: bounds.width, to: 0)
    spring(page, from: 0, to: -bounds.width)
    formTimer = timer(after: duration) { [weak self] in self?.endFormSlide() }
  }

  /// The page in the form's place: at once, or where it `slides`, coming back
  /// from the left as the form leaves to the right and fades, each from where
  /// it has got to if the form was still coming in.
  private func hideForm(slides: Bool) {
    let form = form
    let slides = slides && slidesForm && form != nil
    let formStart = form.map(shownOffset) ?? 0
    // The page still on its way out comes back as it is.
    let returning = slides ? leaving as? SpacePageView : nil
    let pageStart = returning.map(shownOffset) ?? -bounds.width
    if returning != nil { leaving = nil }
    endFormSlide()
    self.form = nil
    let page = returning ?? SpacePageView(model: model, actions: actions)
    if returning == nil { fill(with: page) }
    page.isLeaving = false
    page.isSidebarHovered = isSidebarHovered
    self.page = page
    guard slides, let form else {
      form?.removeFromSuperview()
      return
    }
    layoutSubtreeIfNeeded()
    // The keyboard goes as if the form had gone.
    if form.holdsKeyboard { window?.makeFirstResponder(nil) }
    leaving = form
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    for (view, animation) in [
      (form, move(CABasicAnimation(), from: formStart, to: bounds.width)), (form, fade),
      (page, move(CABasicAnimation(), from: pageStart, to: 0)),
    ] as [(NSView, CABasicAnimation)] {
      animation.duration = cancelDuration
      animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
      add(animation, to: view, stays: view === form)
    }
    formTimer = timer(after: cancelDuration) { [weak self] in self?.endFormSlide() }
  }

  /// What came with the form, or came back, is in its place, and what it
  /// took the place of goes.
  private func endFormSlide() {
    formTimer?.invalidate()
    formTimer = nil
    leaving?.removeFromSuperview()
    leaving = nil
    for view in [page, form] as [NSView?] { view?.layer?.removeAnimation(forKey: Self.slideKey) }
  }

  // MARK: Animations

  /// The key of a view's slide on its layer.
  private static let slideKey = "slide"

  /// How far from its place `view` is drawn now.
  private func shownOffset(_ view: NSView) -> CGFloat {
    guard let layer = view.layer, layer.animation(forKey: Self.slideKey) != nil, let shown = layer.presentation()
    else { return 0 }
    return shown.position.x - layer.position.x
  }

  /// Slides `view` between two offsets from its place on the switch's spring,
  /// starting at `speed` points a second, and returns how long that takes.
  /// Away from its place, it stays there until it goes.
  @discardableResult
  private func spring(_ view: NSView, from: CGFloat, to: CGFloat, speed: CGFloat = 0) -> CFTimeInterval {
    let spring = CASpringAnimation(perceptualDuration: slideResponse, bounce: 0)
    // In the distances left to go a second. Faster than this, a spring that
    // doesn't bounce goes past its end.
    if abs(to - from) > 1 { spring.initialVelocity = min(max(speed / (to - from), 0), 2 * .pi / slideResponse) }
    spring.duration = spring.settlingDuration
    add(move(spring, from: from, to: to), to: view, stays: to != 0)
    return spring.duration
  }

  /// `animation` as a move of a view between two offsets from its place.
  private func move(_ animation: CABasicAnimation, from: CGFloat, to: CGFloat) -> CABasicAnimation {
    animation.keyPath = "position.x"
    animation.isAdditive = true
    animation.fromValue = from
    animation.toValue = to
    return animation
  }

  /// Draws `view` at `offset` from its place until it's moved again.
  private func hold(_ view: NSView, at offset: CGFloat) {
    add(move(CABasicAnimation(), from: offset, to: offset), to: view, stays: true)
  }

  /// Runs `animation` on the view's layer, which keeps its end until the view
  /// goes when it `stays`.
  private func add(_ animation: CABasicAnimation, to view: NSView, stays: Bool) {
    // From its start before it starts too: a view that has just joined the
    // window would show in its place for a frame.
    animation.fillMode = .both
    animation.isRemovedOnCompletion = !stays
    view.layer?.add(animation, forKey: animation.keyPath == "opacity" ? "fade" : Self.slideKey)
  }

  // MARK: Places

  /// Adds `view` across the pager, below `below` if given.
  private func fill(with view: NSView, below: NSView? = nil) {
    addSubview(constrained: view, positioned: .below, relativeTo: below)
    let top = view.topAnchor.constraint(equalTo: topAnchor)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
      top, view.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    tops = tops.filter { $0.view.superview === self } + [(view, top)]
    placeTops()
  }

  /// Keeps what leaves as far down the sidebar as it was: the pager's own top
  /// moves as the form hides what's above it, and as it goes.
  private func placeTops() {
    guard let superview else { return }
    let top = superview.isFlipped ? frame.minY : superview.bounds.maxY - frame.maxY
    let showsForm = model.newSpaceForm != nil
    if showsForm { formTop = top } else { pagesTop = top }
    for (view, edge) in tops {
      let isForm = view is NewSpaceFormView
      let place = isForm == showsForm ? top : (isForm ? formTop : pagesTop) ?? top
      if edge.constant != place - top { edge.constant = place - top }
    }
  }

  /// Keeps the list's last tab in view, if it is, through the layout that
  /// takes room from the list.
  func keepLastTabInView() { page?.keepLastTabInView() }

  // MARK: The slide between Spaces

  /// Starts the slide once the pager has its width: a window a group swaps in
  /// may draw its sidebar for the first time with the slide already set.
  private func startSlideIfLaidOut() {
    guard let slide, !slideStarted, let page else { return }
    guard window != nil, bounds.width > 0 else {
      // It ends anyway, laid out or not: one timer, however many layouts
      // come without a width.
      if endTimer == nil {
        endTimer = timer(after: 0.3) { [weak self] in self?.finish(slide.id) }
      }
      return
    }
    slideStarted = true
    // A window swapped in takes the other's width once the slide has started.
    let width = slide.width ?? bounds.width
    let outgoing = SpacePageView(
      model: model,
      fixed: .init(
        space: slide.fromSpace, tabs: slide.fromTabs, items: slide.fromItems, isCollapsed: slide.fromCollapsed,
        highlighted: slide.fromHighlighted))
    let direction: CGFloat = slide.fromTrailing ? 1 : -1
    // The new page sits where the slide ends, so the pointer meets its rows
    // at once. The page sliding out sits where it starts, in view: AppKit
    // draws no view, and a table makes no rows, out of sight.
    fill(with: outgoing, below: page)
    layoutSubtreeIfNeeded()
    self.outgoing = outgoing
    // From where a swipe left it, its list still scrolled as it was.
    let start = slide.swipe?.offset ?? 0, speed = slide.swipe?.speed ?? 0
    if let top = slide.swipe?.listTop { outgoing.listTop = top }
    let duration = spring(page, from: direction * width + start, to: 0, speed: speed)
    spring(outgoing, from: start, to: -direction * width, speed: speed)
    // By the clock, not by the animation, which a window out of sight may
    // never finish.
    endTimer?.invalidate()
    endTimer = timer(after: duration) { [weak self] in self?.finish(slide.id) }
  }

  /// Runs `action` after `seconds`, also during a drag or an open menu.
  private func timer(after seconds: TimeInterval, _ action: @escaping @MainActor () -> Void) -> Timer {
    let timer = Timer(timeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated { action() } }
    RunLoop.main.add(timer, forMode: .common)
    return timer
  }

  /// The slide `id` is over: the model forgets it, and the page that slid out
  /// goes.
  private func finish(_ id: UUID) {
    guard slide?.id == id else { return }
    endSlide()
    if model.spaceSlide?.id == id { model.spaceSlide = nil }
  }

  private func endSlide() {
    guard slide != nil else { return }
    endTimer?.invalidate()
    endTimer = nil
    slide = nil
    slideStarted = false
    page?.layer?.removeAnimation(forKey: Self.slideKey)
    outgoing?.removeFromSuperview()
    outgoing = nil
  }

  // MARK: The swipe between Spaces

  /// The fingers start a gesture over the sidebar at `time`. False where a
  /// swipe does nothing: a window without Spaces, one Space, the New Space
  /// form, or a Space still on its way from the last swipe.
  func beginSwipe(at time: TimeInterval) -> Bool {
    let order = model.spaces.spaces.map(\.spaceID)
    guard model.showsSpaces, order.count > 1, let index = order.firstIndex(of: model.shownSpaceID),
      model.newSpaceForm == nil, !awaitsSpace, page != nil, window != nil, bounds.width > 0
    else { return false }
    // Whatever still moves is where it was going.
    if let slide { finish(slide.id) }
    endFormSlide()
    endSwipe()
    swipe = (
      SpaceSwipe(width: bounds.width, hasPrevious: index > 0, hasNext: index < order.count - 1, at: time),
      model.shownSpaceID, order
    )
    return true
  }

  /// The fingers scroll by `delta`, positive to the right and down.
  func moveSwipe(by delta: CGVector, at time: TimeInterval) {
    guard var gesture = swipe?.gesture else { return }
    let starts = gesture.axis == nil
    gesture.move(by: delta, at: time)
    swipe?.gesture = gesture
    guard gesture.axis == .sideways, !reducesMotion(), let page else { return }
    // Its row moves away from under the pointer.
    if starts { TooltipCenter.shared.dismiss() }
    showNeighbour(gesture.uncovered)
    hold(page, at: gesture.offset)
    if let neighbour { hold(neighbour.page, at: gesture.offset + CGFloat(neighbour.step) * bounds.width) }
  }

  /// The fingers lift at `time`, on the Space to show, or the gesture is
  /// `cancelled`.
  func endSwipe(at time: TimeInterval, cancelled: Bool = false) {
    guard let (gesture, _, _) = swipe else { return }
    let step = cancelled ? 0 : gesture.step(liftedAt: time)
    let offset = reducesMotion() ? 0 : gesture.offset
    let target = step == 0 ? nil : swipedSpace(step)
    swipe = nil
    guard let target else { return swipeBack(from: offset, speed: gesture.speed(liftedAt: time)) }
    let speed = gesture.speed(liftedAt: time)
    awaitsSpace = true
    model.spaceSwipe = SpaceSwipeEnd(
      spaceID: target.spaceID, offset: { offset }, speed: speed, listTop: page?.listTop ?? 0)
    actions?.showSpace(target.spaceID)
    // Within the call, unless its profile has to load, the window shows the
    // Space, and the slide has taken over.
    guard model.spaceSwipe != nil else { return }
    if let page, let neighbour, offset != 0 {
      let end = -CGFloat(step) * bounds.width
      spring(page, from: offset, to: end, speed: speed)
      spring(neighbour.page, from: offset - end, to: 0, speed: speed)
      model.spaceSwipe?.offset = { [weak self, weak page] in page.flatMap { self?.shownOffset($0) } ?? end }
    }
    swipeTimer = timer(after: spaceDeadline) { [weak self] in
      guard let self, self.awaitsSpace else { return }
      self.awaitsSpace = false
      self.model.spaceSwipe = nil
      self.swipeBack(from: self.page.map(self.shownOffset) ?? 0, speed: 0)
    }
  }

  /// The Space `step` places from the one the swipe began on, if it's still
  /// there.
  private func swipedSpace(_ step: Int) -> (any ClairSpace)? {
    guard let swipe, let index = swipe.order.firstIndex(of: swipe.shown), swipe.order.indices.contains(index + step)
    else { return nil }
    return model.spaces.space(swipe.order[index + step])
  }

  /// Puts the page of the Space `step` places away beside the page, or none.
  private func showNeighbour(_ step: Int) {
    guard step != neighbour?.step ?? 0 else { return }
    neighbour?.page.removeFromSuperview()
    neighbour = nil
    guard step != 0, let page, let space = swipedSpace(step) else { return }
    let view = SpacePageView(
      model: model,
      fixed: .init(
        space: space, tabs: model.spaces.tabs(inSpace: space.spaceID),
        items: model.spaces.pinnedItems(inSpace: space.spaceID),
        isCollapsed: actions?.isPinnedSectionCollapsed(in: space.spaceID) ?? false, highlighted: ClairTabIDNone))
    // In its place under the page, where it draws and makes its rows, and
    // drawn beside it, as the page sliding out.
    fill(with: view, below: page)
    layoutSubtreeIfNeeded()
    // Where the page's own list will be, once it lists this Space.
    view.listTop = page.listTop
    neighbour = (step, view)
  }

  /// The content goes back to its place, and nothing changed.
  private func swipeBack(from offset: CGFloat, speed: CGFloat) {
    // Reduce Motion may have come on with the content already moved.
    guard offset != 0, let page else { return putBack() }
    let duration = spring(page, from: offset, to: 0, speed: speed)
    if let neighbour {
      let place = CGFloat(neighbour.step) * bounds.width
      spring(neighbour.page, from: offset + place, to: place, speed: speed)
    }
    swipeTimer?.invalidate()
    swipeTimer = timer(after: duration) { [weak self] in self?.endSwipe() }
  }

  /// The swipe is over, wherever it was: the page is in its place, alone.
  private func endSwipe() {
    guard swipe != nil || awaitsSpace || swipeTimer != nil else { return }
    putBack()
  }

  private func putBack() {
    swipeTimer?.invalidate()
    swipeTimer = nil
    if awaitsSpace, model.spaceSwipe != nil { model.spaceSwipe = nil }
    swipe = nil
    awaitsSpace = false
    neighbour?.page.removeFromSuperview()
    neighbour = nil
    page?.layer?.removeAnimation(forKey: Self.slideKey)
  }

  // MARK: Layout

  /// A slide that waited for the pager's width starts once it has one.
  override func layout() {
    placeTops()
    super.layout()
    onLayout()
    if slide != nil && !slideStarted {
      RunLoop.main.perform(inModes: [.common]) { [weak self] in
        MainActor.assumeIsolated { self?.startSlideIfLaidOut() }
      }
    }
  }

  /// What slides out, or a swipe uncovers, takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    for view in [outgoing, leaving, neighbour?.page] as [NSView?] {
      if let view, let hit, hit.isDescendant(of: view) { return nil }
    }
    return hit
  }
}

/// One Space's header and tab list: the window's, or that of a Space sliding
/// out or that a swipe uncovers, which takes no clicks or drops, doesn't
/// animate and is hidden from accessibility. The header above the list, by
/// constraints; the list follows the model in a `ModelEffect`, which updates
/// its table's rows.
final class SpacePageView: NSView {
  /// A Space other than the window's, as it was or will be.
  struct FixedSpace {
    let space: (any ClairSpace)?
    let tabs: [any ClairTab]
    let items: [any ClairPinnedItem]
    /// Whether its pinned section is collapsed.
    let isCollapsed: Bool
    /// The tab whose row is the active one, or none.
    let highlighted: TabID
  }

  private let model: BrowserWindowModel
  /// The Space it shows, or nil for the window's.
  private let fixed: FixedSpace?
  private weak var actions: (any WindowActions)?
  private(set) var header: SpaceHeaderView?
  /// A blank window's, in its place.
  private(set) var blankHeader: BlankWindowHeaderView?
  private let list: TabListTable.Coordinator
  private let scroll: TabListScrollView
  /// The lines at the list's edges, each while rows are hidden past it.
  let topLine = TabListEdgeLine()
  let bottomLine = TabListEdgeLine()
  private var listEffect: ModelEffect?
  /// Whether it slides out to the New Space form, when it takes no clicks and
  /// is hidden from accessibility, as the page of a Space sliding out.
  var isLeaving = false
  private var isInert: Bool { fixed != nil || isLeaving }

  /// Whether the pointer is over the sidebar, which shows Clear, or a blank
  /// window's "Move to…".
  var isSidebarHovered = false {
    didSet {
      blankHeader?.isSidebarHovered = isSidebarHovered
      if isSidebarHovered != oldValue && window != nil { listEffect?.start() }
    }
  }

  /// The window's page.
  convenience init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.init(model: model, fixed: nil, actions: actions)
  }

  /// The page of a Space sliding out, or that a swipe uncovers.
  convenience init(model: BrowserWindowModel, fixed: FixedSpace) {
    self.init(model: model, fixed: fixed, actions: nil)
  }

  private init(model: BrowserWindowModel, fixed: FixedSpace?, actions: (any WindowActions)?) {
    self.model = model
    self.fixed = fixed
    self.actions = actions
    list = TabListTable.Coordinator(Self.table(model: model, fixed: fixed, actions: actions, isSidebarHovered: false))
    scroll = list.makeView()
    super.init(frame: .zero)
    wantsLayer = true
    if model.showsSpaces {
      header = SpaceHeaderView(
        model: model, fixed: fixed.map { ($0.space, $0.items.count, $0.isCollapsed) }, actions: actions)
    } else if model.isBlank {
      blankHeader = BlankWindowHeaderView(model: model, actions: actions)
    }
    var top = topAnchor
    if let header: NSView = header ?? blankHeader {
      addSubview(constrained: header)
      NSLayoutConstraint.activate([
        header.leadingAnchor.constraint(equalTo: leadingAnchor), header.trailingAnchor.constraint(equalTo: trailingAnchor),
        header.topAnchor.constraint(equalTo: topAnchor),
      ])
      top = header.bottomAnchor
    }
    // Down to the footer, as in Arc: its empty area below the rows moves the
    // window and opens the sidebar's menu. The list holds its own least
    // height, its slack, just below required: a page shorter than that cuts
    // the list off.
    addSubview(constrained: scroll)
    let toBottom = scroll.bottomAnchor.constraint(equalTo: bottomAnchor)
    toBottom.priority = .init(998)
    NSLayoutConstraint.activate([
      scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
      scroll.topAnchor.constraint(equalTo: top), toBottom,
    ])
    for line in [topLine, bottomLine] {
      addSubview(constrained: line)
      NSLayoutConstraint.activate([
        line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
      ])
    }
    NSLayoutConstraint.activate([
      topLine.topAnchor.constraint(equalTo: scroll.topAnchor),
      bottomLine.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
    ])
    list.onHiddenEdges = { [topLine, bottomLine] edges, animated in
      topLine.show(edges.contains(.top), animated: animated)
      bottomLine.show(edges.contains(.bottom), animated: animated)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  private static func table(
    model: BrowserWindowModel, fixed: FixedSpace?, actions: (any WindowActions)?, isSidebarHovered: Bool
  ) -> TabListTable {
    if let fixed {
      return TabList(
        model: model, spaceID: fixed.space?.spaceID, tabs: fixed.tabs, items: fixed.items,
        isPinnedSectionCollapsed: fixed.isCollapsed, highlighted: fixed.highlighted, actions: nil
      ).table
    }
    return TabList(
      model: model, spaceID: model.shownSpace?.spaceID, tabs: model.tabs, items: model.pinnedItems,
      isSidebarHovered: isSidebarHovered, actions: actions
    ).table
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      listEffect = nil
    } else if listEffect == nil {
      listEffect = ModelEffect { [weak self] in self?.updateList() }
    }
  }

  /// Gives the list the rows the model has. Updating a table, which may
  /// animate its rows, is an effect, not layout.
  private func updateList() {
    list.update(Self.table(model: model, fixed: fixed, actions: actions, isSidebarHovered: isSidebarHovered))
  }

  /// Shows what the model has now, rather than a turn after it changed.
  func showModel() {
    header?.showModel()
    blankHeader?.showModel()
    listEffect?.start()
  }

  /// How far down the list is scrolled, as far as its rows let it be.
  var listTop: CGFloat {
    get { scroll.contentView.bounds.minY }
    set {
      let clip = scroll.contentView
      var bounds = clip.bounds
      bounds.origin.y = newValue
      clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
      scroll.reflectScrolledClipView(clip)
    }
  }

  func keepLastTabInView() { scroll.keepEndInView() }

  override func hitTest(_ point: NSPoint) -> NSView? { isInert ? nil : super.hitTest(point) }
  override func accessibilityChildren() -> [Any]? { isInert ? [] : super.accessibilityChildren() }
}
