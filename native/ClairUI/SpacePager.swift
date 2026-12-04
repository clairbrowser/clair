// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// `SpacePagerView` for `SidebarView`, still SwiftUI until phase 8 of
/// migrate-sidebar-to-appkit.
struct SpacePager: NSViewRepresentable {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false

  func makeNSView(context: Context) -> SpacePagerView {
    SpacePagerView(model: model, actions: actions)
  }

  func updateNSView(_ view: SpacePagerView, context: Context) {
    view.isSidebarHovered = isSidebarHovered
  }
}

/// The sidebar's content between the URL field and the footer: the Space's
/// header and tab list, sliding sideways to another Space's as in Arc, or the
/// New Space form (add-spaces D10, migrate-sidebar-to-appkit D18).
final class SpacePagerView: NSView {
  /// Arc's slide, recorded at 60 fps on an M1 Pro (add-spaces task 3.4):
  /// about 90% of the way within two frames, settled by about 100 ms. A
  /// critically damped spring of 0.08 s is 90% there at 50 ms and settled by
  /// 85 ms.
  static let slideResponse: CGFloat = 0.08

  private let model: BrowserWindowModel
  private weak var actions: (any SidebarActions)?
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
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  init(model: BrowserWindowModel, actions: (any SidebarActions)?) {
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
    observation.viewDidMoveToWindow()
  }

  private func update() {
    if model.newSpaceForm != nil {
      // The form takes the pages' place, and the list starts again at its top
      // once the form goes. A slide under way ends.
      endSlide()
      if let id = model.spaceSlide?.id {
        RunLoop.main.perform(inModes: [.common]) { [model] in
          MainActor.assumeIsolated {
            if model.spaceSlide?.id == id { model.spaceSlide = nil }
          }
        }
      }
      page?.removeFromSuperview()
      page = nil
      if form == nil {
        let form = NewSpaceFormView(model: model, actions: actions)
        form.frame = bounds
        addSubview(form)
        self.form = form
      }
      return
    }
    form?.removeFromSuperview()
    form = nil
    if page == nil {
      let page = SpacePageView(model: model, actions: actions)
      page.isSidebarHovered = isSidebarHovered
      page.frame = bounds
      addSubview(page)
      self.page = page
    }
    let slide = model.spaceSlide
    if slide?.id != self.slide?.id {
      endSlide()
      self.slide = slide
      startSlideIfLaidOut()
    }
  }

  // MARK: The slide between Spaces

  /// Starts the slide once the pager has its width: a window a group swaps in
  /// may draw its sidebar for the first time with the slide already set
  /// (add-profiles D12).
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
    outgoing.frame = bounds
    addSubview(outgoing, positioned: .below, relativeTo: page)
    outgoing.layoutSubtreeIfNeeded()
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

  override func layout() {
    super.layout()
    for view in [page, outgoing, form] { view?.frame = bounds }
    startSlideIfLaidOut()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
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
/// accessibility.
final class SpacePageView: NSView {
  private let model: BrowserWindowModel
  /// The Space sliding out, or nil for the window's.
  private let slide: (space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem])?
  private weak var actions: (any SidebarActions)?
  private(set) var header: SpaceHeaderView?
  private let list: TabListTable.Coordinator
  private let scroll: TabListScrollView
  private lazy var observation = ViewObservation(self) { [weak self] in self?.updateList() }

  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue && window != nil { updateList() } }
  }

  /// The window's page.
  convenience init(model: BrowserWindowModel, actions: (any SidebarActions)?) {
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
    actions: (any SidebarActions)?
  ) {
    self.model = model
    self.slide = slide
    self.actions = actions
    list = TabListTable.Coordinator(Self.table(model: model, slide: slide, actions: actions, isSidebarHovered: false))
    scroll = list.makeView()
    super.init(frame: .zero)
    wantsLayer = true
    if model.showsSpaces {
      let header = SpaceHeaderView(
        model: model, fixed: slide.map { ($0.space, $0.items.count) }, actions: actions)
      addSubview(header)
      self.header = header
    }
    addSubview(scroll)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  private static func table(
    model: BrowserWindowModel,
    slide: (space: (any ClairSpace)?, tabs: [any ClairTab], items: [any ClairPinnedItem])?,
    actions: (any SidebarActions)?, isSidebarHovered: Bool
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
    observation.viewDidMoveToWindow()
  }

  private func updateList() {
    list.update(Self.table(model: model, slide: slide, actions: actions, isSidebarHovered: isSidebarHovered))
  }

  override func layout() {
    super.layout()
    var top: CGFloat = 0
    if let header {
      let height = Metrics.SpaceHeader.height + Metrics.SpaceHeader.bottomGap
      header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: height)
      top = height
    }
    // Down to the footer, as in Arc: its empty area below the rows moves the
    // window and opens the sidebar's menu (migrate-sidebar-to-appkit D4).
    scroll.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? { slide == nil ? super.hitTest(point) : nil }
  override func accessibilityChildren() -> [Any]? { slide == nil ? super.accessibilityChildren() : [] }
}
