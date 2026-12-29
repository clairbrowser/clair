// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's content between the URL field and the footer: the Space's
/// header and tab list, sliding sideways to another Space's, or the New Space
/// form, which slides in from the right in the Space's place and back out.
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
    ModelEffect.untracked { [weak self] in self?.show(form: showsForm, slide: slide) }
  }

  private func show(form showsForm: Bool, slide: SpaceSlide?) {
    if showsForm {
      // The form takes the pages' place, and the list starts again at its top
      // once the form goes. A slide under way ends, and the model forgets it.
      endSlide()
      if let id = slide?.id, model.spaceSlide?.id == id { model.spaceSlide = nil }
      if form == nil { showForm() }
      return
    }
    // A form that goes with no slide to another Space was cancelled.
    if form != nil || page == nil { hideForm(slides: slide == nil) }
    guard slide?.id != self.slide?.id else { return }
    endFormSlide()
    endSlide()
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
  /// and returns how long that takes. Away from its place, it stays there
  /// until it goes.
  @discardableResult
  private func spring(_ view: NSView, from: CGFloat, to: CGFloat) -> CFTimeInterval {
    let spring = CASpringAnimation(perceptualDuration: slideResponse, bounce: 0)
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
    let width = bounds.width
    guard window != nil, width > 0 else {
      // It ends anyway, laid out or not: one timer, however many layouts
      // come without a width.
      if endTimer == nil {
        endTimer = timer(after: 0.3) { [weak self] in self?.finish(slide.id) }
      }
      return
    }
    slideStarted = true
    let outgoing = SpacePageView(
      model: model, space: slide.fromSpace, tabs: slide.fromTabs, items: slide.fromItems)
    let direction: CGFloat = slide.fromTrailing ? 1 : -1
    // The new page sits where the slide ends, so the pointer meets its rows
    // at once. The page sliding out sits where it starts, in view: AppKit
    // draws no view, and a table makes no rows, out of sight.
    fill(with: outgoing, below: page)
    layoutSubtreeIfNeeded()
    self.outgoing = outgoing
    let duration = spring(page, from: direction * width, to: 0)
    spring(outgoing, from: 0, to: -direction * width)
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

  /// What slides out takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    for view in [outgoing, leaving] {
      if let view, let hit, hit.isDescendant(of: view) { return nil }
    }
    return hit
  }
}

/// One Space's header and tab list: the window's, or the one sliding out,
/// which takes no clicks or drops, doesn't animate and is hidden from
/// accessibility. The header above the list, by constraints; the list
/// follows the model in a `ModelEffect`, which updates its table's rows.
final class SpacePageView: NSView {
  private let model: BrowserWindowModel
  /// The Space sliding out, or nil for the window's.
  private let slide: (space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem])?
  private weak var actions: (any WindowActions)?
  private(set) var header: SpaceHeaderView?
  private let list: TabListTable.Coordinator
  private let scroll: TabListScrollView
  /// The lines at the list's edges, each while rows are hidden past it.
  let topLine = TabListEdgeLine()
  let bottomLine = TabListEdgeLine()
  private var listEffect: ModelEffect?
  /// Whether it slides out to the New Space form, when it takes no clicks and
  /// is hidden from accessibility, as the page of a Space sliding out.
  var isLeaving = false
  private var isInert: Bool { slide != nil || isLeaving }

  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue && window != nil { listEffect?.start() } }
  }

  /// The window's page.
  convenience init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.init(model: model, slide: nil, actions: actions)
  }

  /// The page of the Space sliding out.
  convenience init(
    model: BrowserWindowModel, space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem]
  ) {
    self.init(model: model, slide: (space, tabs, items), actions: nil)
  }

  private init(
    model: BrowserWindowModel,
    slide: (space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem])?,
    actions: (any WindowActions)?
  ) {
    self.model = model
    self.slide = slide
    self.actions = actions
    list = TabListTable.Coordinator(Self.table(model: model, slide: slide, actions: actions, isSidebarHovered: false))
    scroll = list.makeView()
    super.init(frame: .zero)
    wantsLayer = true
    var top = topAnchor
    if model.showsSpaces {
      let header = SpaceHeaderView(
        model: model, fixed: slide.map { ($0.space, $0.items.count) }, actions: actions)
      addSubview(constrained: header)
      NSLayoutConstraint.activate([
        header.leadingAnchor.constraint(equalTo: leadingAnchor), header.trailingAnchor.constraint(equalTo: trailingAnchor),
        header.topAnchor.constraint(equalTo: topAnchor),
      ])
      top = header.bottomAnchor
      self.header = header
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
    model: BrowserWindowModel,
    slide: (space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem])?,
    actions: (any WindowActions)?, isSidebarHovered: Bool
  ) -> TabListTable {
    if let slide {
      return TabList(
        model: model, spaceID: slide.space?.spaceID, tabs: slide.tabs, items: slide.items, actions: nil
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
    list.update(Self.table(model: model, slide: slide, actions: actions, isSidebarHovered: isSidebarHovered))
  }

  func keepLastTabInView() { scroll.keepEndInView() }

  override func hitTest(_ point: NSPoint) -> NSView? { isInert ? nil : super.hitTest(point) }
  override func accessibilityChildren() -> [Any]? { isInert ? [] : super.accessibilityChildren() }
}
