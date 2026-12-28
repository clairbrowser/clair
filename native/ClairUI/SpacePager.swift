// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's content between the URL field and the footer: the Space's
/// header and tab list, sliding sideways to another Space's as in Arc, or the
/// New Space form.
///
/// Each page, and the form, fills it by constraints; the slide moves the
/// pages' layers (an animation's transform). Swapping the form and the page
/// and starting a slide aren't layout, so they follow the model in a
/// `ModelEffect`.
final class SpacePagerView: NSView {
  /// Arc's slide, recorded at 60 fps on an M1 Pro: about 90% of the way
  /// within two frames, settled by about 100 ms. A critically damped spring
  /// of 0.08 s is 90% there at 50 ms and settled by 85 ms.
  static let slideResponse: CGFloat = 0.08

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue { page?.isSidebarHovered = isSidebarHovered } }
  }

  /// The page of the Space shown, while the form doesn't show.
  private(set) var page: SpacePageView?
  /// The page of the Space shown before, while it slides out.
  private(set) var outgoing: SpacePageView?
  private(set) var form: NewSpaceFormView?
  /// The slide that runs, or waits for the pager's width.
  private var slide: SpaceSlide?
  private var slideStarted = false
  /// Ends the slide.
  private var endTimer: Timer?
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
      page?.removeFromSuperview()
      page = nil
      if form == nil {
        let form = NewSpaceFormView(model: model, actions: actions)
        fill(with: form)
        self.form = form
      }
      return
    }
    form?.removeFromSuperview()
    form = nil
    if page == nil {
      let page = SpacePageView(model: model, actions: actions)
      page.isSidebarHovered = isSidebarHovered
      fill(with: page)
      self.page = page
    }
    guard slide?.id != self.slide?.id else { return }
    endSlide()
    self.slide = slide
    layoutSubtreeIfNeeded()
    startSlideIfLaidOut()
  }

  /// Adds `view` across the pager, below `below` if given.
  private func fill(with view: NSView, below: NSView? = nil) {
    addSubview(constrained: view, positioned: .below, relativeTo: below)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
      view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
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
    var duration: CFTimeInterval = 0
    for (view, from, to) in [(page, direction * width, CGFloat(0)), (outgoing, CGFloat(0), -direction * width)] {
      let spring = CASpringAnimation(perceptualDuration: Self.slideResponse, bounce: 0)
      spring.keyPath = "position.x"
      spring.isAdditive = true
      spring.fromValue = from
      spring.toValue = to
      spring.duration = spring.settlingDuration
      // Out, it stays out until it goes.
      spring.fillMode = .forwards
      spring.isRemovedOnCompletion = view === page
      duration = spring.duration
      view.layer?.add(spring, forKey: "slide")
    }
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
    endTimer?.invalidate()
    endTimer = nil
    slide = nil
    slideStarted = false
    page?.layer?.removeAnimation(forKey: "slide")
    outgoing?.removeFromSuperview()
    outgoing = nil
  }

  // MARK: Layout

  /// A slide that waited for the pager's width starts once it has one.
  override func layout() {
    super.layout()
    if slide != nil && !slideStarted {
      RunLoop.main.perform(inModes: [.common]) { [weak self] in
        MainActor.assumeIsolated { self?.startSlideIfLaidOut() }
      }
    }
  }

  /// The page sliding out takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    if let outgoing, let hit, hit.isDescendant(of: outgoing) { return nil }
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

  override func hitTest(_ point: NSPoint) -> NSView? { slide == nil ? super.hitTest(point) : nil }
  override func accessibilityChildren() -> [Any]? { slide == nil ? super.accessibilityChildren() : [] }
}
