// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The window's two panes, the sidebar and the page
/// (adopt-idiomatic-appkit-window D3): a split view whose first item holds
/// the sidebar while it's docked, and whose second is the page area. The
/// item owns the sidebar's width, its limits and its collapse; the page has
/// a minimum, which the sidebar gives way to in a narrow window.
///
/// The model is the source. `model.sidebar.width` is the chosen width, which
/// a constraint at `.sidebarWidth` asks of the sidebar's item; a divider drag
/// writes it as it moves, and `SidebarPreferences` when it ends. A width the
/// window forces is never written. The root view controller collapses and
/// expands the item as `model.sidebar.isHidden` changes, never in a layout
/// pass (D9).
final class BrowserSplitViewController: NSSplitViewController {
  let model: BrowserWindowModel
  let sidebarHost: SidebarHostViewController
  let pageArea: PageAreaViewController
  private let preferences: SidebarPreferences
  let sidebarItem: NSSplitViewItem
  let pageItem: NSSplitViewItem
  /// The chosen width: the page's minimum and the window's size win over
  /// it, and it wins over the items' holding priorities, so the sidebar
  /// takes it back as the window widens.
  private var chosenWidth: NSLayoutConstraint?
  /// Follows the model's chosen width and the window controls' minimum.
  private var widthEffect: ModelEffect?
  /// Whether an edge has moved since the press that's dragging it.
  private var dragMoved = false
  /// How many animated collapses or expansions are under way.
  private var collapseMotions = 0
  /// Bumped when a motion is ended early, whose end then counts nothing.
  private var motionGeneration = 0
  /// Called with each change of the item's collapse, for tests.
  var onCollapseChange: ((Bool) -> Void)?
  /// How many times the item's collapse changed during the split view's
  /// layout, which it never should (D9). Read by tests.
  private(set) var collapsesDuringLayout = 0

  /// The chosen width's priority (`.sidebarWidth`): the page's minimum and
  /// the window's size beat it, and it beats the holding priorities and the
  /// split view's own placement of the divider.
  static let chosenWidthPriority = NSLayoutConstraint.Priority.sidebarWidth
  /// How wide the divider's grip is, centred on the sidebar's edge: the
  /// divider itself takes no room.
  static let dividerGrip: CGFloat = 6

  init(
    model: BrowserWindowModel, sidebar: SidebarViewController, pageArea: PageAreaViewController,
    preferences: SidebarPreferences
  ) {
    self.model = model
    self.pageArea = pageArea
    self.preferences = preferences
    sidebarHost = SidebarHostViewController(sidebar: sidebar)
    // A plain item, not the system's sidebar kind: Clair keeps its own
    // material (D3).
    sidebarItem = NSSplitViewItem(viewController: sidebarHost)
    pageItem = NSSplitViewItem(viewController: pageArea)
    super.init(nibName: nil, bundle: nil)
    sidebarItem.canCollapse = true
    sidebarItem.maximumThickness = SidebarState.widthRange.upperBound
    sidebarItem.minimumThickness = model.windowControls.narrowestSidebar
    // A window resize changes the page and leaves the sidebar.
    sidebarItem.holdingPriority = NSLayoutConstraint.Priority(260)
    pageItem.holdingPriority = .defaultLow
    pageItem.minimumThickness = PageAreaView.minimumWidth
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// The split view, which `loadView` gives the controller.
  let browserSplitView = BrowserSplitView()

  override func loadView() {
    browserSplitView.isVertical = true
    browserSplitView.onDragEnded = { [weak self] in self?.storeMovedWidth() }
    // Not on a divider with no sidebar beside it, nor one still moving.
    browserSplitView.onDoubleClick = { [weak self] in
      guard let self, !self.sidebarItem.isCollapsed, !self.isSidebarMoving else { return }
      self.resetSidebarWidth()
    }
    splitView = browserSplitView
    super.loadView()
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    addSplitViewItem(sidebarItem)
    addSplitViewItem(pageItem)
    // Once it's in the split view, which hides a collapsed item's view.
    sidebarItem.isCollapsed = model.sidebar.isHidden || model.isPageFullscreen
    let chosen = sidebarHost.view.widthAnchor.constraint(equalToConstant: model.sidebar.width)
    chosen.priority = Self.chosenWidthPriority
    chosen.identifier = "clair.sidebar.chosenWidth"
    chosen.isActive = true
    chosenWidth = chosen
    widthEffect = ModelEffect { [weak self] in self?.followWidth() }
  }

  /// The chosen width, and the narrowest the top row allows after the
  /// window controls.
  private func followWidth() {
    // Never past the widest, which would ask the split view for a width no
    // constraint can hold.
    let narrowest = min(model.windowControls.narrowestSidebar, SidebarState.widthRange.upperBound)
    if sidebarItem.minimumThickness != narrowest {
      sidebarItem.minimumThickness = narrowest
    }
    let width = model.sidebar.width
    if chosenWidth?.constant != width {
      chosenWidth?.constant = width
    }
  }

  // MARK: Collapsing

  /// Whether the item is collapsed, or is collapsing.
  var isSidebarCollapsed: Bool { sidebarItem.isCollapsed }

  /// Whether the item is collapsing or expanding: its state is already the
  /// new one, and AppKit is still moving it there.
  var isSidebarMoving: Bool { collapseMotions > 0 }

  /// Collapses or expands the sidebar's item, with AppKit's own animation
  /// when `animated`, and calls `completion` once it has. Without animation
  /// it also ends a motion under way, even towards the same state, as when
  /// a page enters full screen while the sidebar collapses. Never during a
  /// layout pass: the root view controller calls it from a `ModelEffect`.
  func setSidebarCollapsed(_ collapsed: Bool, animated: Bool, completion: @escaping @MainActor () -> Void) {
    if browserSplitView.isInLayout { collapsesDuringLayout += 1 }
    let endsMotion = !animated && isSidebarMoving
    guard sidebarItem.isCollapsed != collapsed || endsMotion else {
      completion()
      return
    }
    onCollapseChange?(collapsed)
    guard animated else {
      if endsMotion {
        // A change without animation ends AppKit's; one to the state the
        // item already has changes nothing, so it goes there and back.
        motionGeneration += 1
        collapseMotions = 0
        if sidebarItem.isCollapsed == collapsed { sidebarItem.isCollapsed = !collapsed }
      }
      sidebarItem.isCollapsed = collapsed
      completion()
      return
    }
    collapseMotions += 1
    let generation = motionGeneration
    WindowMotion.run({ _ in
      sidebarItem.animator().isCollapsed = collapsed
    }) { [weak self] in
      // A motion ended early has already been counted out.
      if let self, self.motionGeneration == generation { self.collapseMotions -= 1 }
      completion()
    }
  }

  /// The width the sidebar's item takes when it expands in the window as
  /// it is: the chosen width, unless the page's minimum leaves less.
  var expandedSidebarWidth: CGFloat {
    let room = splitView.bounds.width - pageItem.minimumThickness
    return max(sidebarItem.minimumThickness, min(model.sidebar.width, room, sidebarItem.maximumThickness))
  }

  // MARK: The divider (D3)

  /// The divider takes no room and draws nothing; its grip is 6 points wide
  /// across the sidebar's edge, for the resize pointer and the drag. None
  /// while the sidebar is hidden.
  override func splitView(
    _ splitView: NSSplitView, effectiveRect proposedEffectiveRect: NSRect, forDrawnRect drawnRect: NSRect,
    ofDividerAt dividerIndex: Int
  ) -> NSRect {
    guard !sidebarItem.isCollapsed else { return .zero }
    return drawnRect.insetBy(dx: -Self.dividerGrip / 2, dy: 0)
  }

  /// No drag collapses the sidebar; only hiding it does.
  override func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
    false
  }

  override func splitView(
    _ splitView: NSSplitView, shouldCollapseSubview subview: NSView, forDoubleClickOnDividerAt dividerIndex: Int
  ) -> Bool {
    false
  }

  /// Keeps a drag between the sidebar's limits and the page's minimum, and
  /// makes the chosen width follow it, since it's above the split view's own
  /// placement. The model takes the width as it moves, as the top row reads
  /// it, and the preferences when the drag ends. AppKit asks only when the
  /// user moves the divider: with a drag, or VoiceOver's splitter, whose
  /// each step is a choice of its own. Not while the item collapses or
  /// expands. A divider held where the page's minimum stops it, in a window
  /// too narrow for the chosen width, chooses nothing: the chosen width,
  /// wider still, stays for when the window widens (`browser-window`, "The
  /// sidebar gives way in a narrow window").
  override func splitView(
    _ splitView: NSSplitView, constrainSplitPosition proposedPosition: CGFloat, ofSubviewAt dividerIndex: Int
  ) -> CGFloat {
    guard !sidebarItem.isCollapsed, !isSidebarMoving else {
      return super.splitView(splitView, constrainSplitPosition: proposedPosition, ofSubviewAt: dividerIndex)
    }
    let placement = Self.placement(
      forDividerAt: proposedPosition, chosen: model.sidebar.width, limits: sidebarWidthLimits,
      splitWidth: splitView.bounds.width, pageMinimum: pageItem.minimumThickness)
    choose(placement)
    if !browserSplitView.isDragging {
      storeMovedWidth()
    }
    return placement.shown
  }

  // MARK: The rules of a drag, for the docked edge and the revealed one
  // (resize-revealed-sidebar design D2)

  /// The narrowest and the widest a drag of either edge makes the sidebar:
  /// the item's, which follow the window controls.
  var sidebarWidthLimits: ClosedRange<CGFloat> {
    min(sidebarItem.minimumThickness, sidebarItem.maximumThickness)...sidebarItem.maximumThickness
  }

  /// Takes the width a placement chooses into the model, as an edge moves.
  func choose(_ placement: DividerPlacement) {
    if chosenWidth?.constant != placement.chosen {
      chosenWidth?.constant = placement.chosen
    }
    if model.sidebar.width != placement.chosen {
      model.sidebar.width = placement.chosen
      dragMoved = true
    }
  }

  /// Where a divider moved to a position goes, and the width it chooses.
  struct DividerPlacement: Equatable {
    /// The sidebar's width, where the divider goes.
    var shown: CGFloat
    /// The chosen width, which the sidebar takes back as the window widens.
    var chosen: CGFloat
  }

  /// A divider moved to `position`, on whole points: within the sidebar's
  /// limits, and no wider than leaves the page its minimum. Where the
  /// divider ends is what counts, not what was proposed: a divider that ends
  /// held at the page's minimum, below the maximum, chooses nothing when the
  /// chosen width is at least that wide, so `chosen` stays (`browser-window`,
  /// "The sidebar gives way in a narrow window"). Anywhere else, or with a
  /// narrower chosen width, it's chosen.
  static func placement(
    forDividerAt position: CGFloat, chosen: CGFloat, limits: ClosedRange<CGFloat>, splitWidth: CGFloat,
    pageMinimum: CGFloat
  ) -> DividerPlacement {
    let widest = max(limits.lowerBound, min(limits.upperBound, splitWidth - pageMinimum))
    let shown = min(max(position.rounded(), limits.lowerBound), widest)
    let heldByThePage = shown == widest && widest < limits.upperBound
    return DividerPlacement(shown: shown, chosen: heldByThePage && chosen >= shown ? chosen : shown)
  }

  /// A drag that moved either edge stores the width as it ends, for the next
  /// window.
  func storeMovedWidth() {
    guard dragMoved else { return }
    dragMoved = false
    preferences.rememberWidth(model.sidebar.width)
  }

  /// A double-click on either edge chooses the default width again, and
  /// stores it for the next window. The window's size and the
  /// page's minimum still win over it, as over any chosen width.
  func resetSidebarWidth() {
    model.sidebar.width = SidebarState.defaultWidth
    preferences.rememberWidth(model.sidebar.width)
  }

  /// Drags the divider to `position` as a press would, and lets go: for
  /// tests, which can't run the split view's own tracking. A `setPosition`
  /// outside it stands for VoiceOver's splitter.
  func dragDivider(to position: CGFloat) {
    browserSplitView.isDragging = true
    splitView.setPosition(position, ofDividerAt: 0)
    browserSplitView.isDragging = false
    storeMovedWidth()
  }
}

/// The window's split view: no divider to see, its drag reported as it
/// ends, and a double-click on it reported.
final class BrowserSplitView: NSSplitView {
  /// Whether a press on the divider is being tracked.
  var isDragging = false
  /// Whether the split view is laying out, when nothing may collapse an item.
  private(set) var isInLayout = false
  var onDragEnded: (() -> Void)?
  var onDoubleClick: (() -> Void)?

  override var dividerThickness: CGFloat { 0 }

  override func drawDivider(in rect: NSRect) {}

  /// The split view tracks the drag inside `mouseDown`, until the release.
  /// It gets a press only on the divider's grip; the second press of a
  /// double-click is reported instead of tracked.
  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      onDoubleClick?()
      return
    }
    isDragging = true
    super.mouseDown(with: event)
    isDragging = false
    onDragEnded?()
  }

  override func layout() {
    isInLayout = true
    super.layout()
    isInLayout = false
  }
}

/// The sidebar's item (D3): a permanent host, whose view the split view keeps
/// for the window's life, and which holds the sidebar while it's docked. The
/// sidebar moves out to the floating panel while it's revealed over the
/// page, and back.
///
/// The sidebar keeps its width as the item collapses or expands, pinned to
/// the item's trailing edge, so it slides out past the window's leading edge
/// rather than being squeezed; at rest it fills the item.
final class SidebarHostViewController: NSViewController {
  let sidebar: SidebarViewController
  private var fill: NSLayoutConstraint?
  /// The width the sidebar is held at while the item collapses or expands,
  /// and while it's collapsed. It's the sidebar view's own, which leaving the
  /// item doesn't take off, so `detachSidebar()` does.
  private lazy var fixedWidth = sidebar.view.widthAnchor.constraint(equalToConstant: 0)

  init(sidebar: SidebarViewController) {
    self.sidebar = sidebar
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    view = FlippedView()
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    attachSidebar()
  }

  /// Whether the sidebar is in the item, rather than in the floating panel.
  var holdsSidebar: Bool { sidebar.parent === self }

  /// Takes the sidebar back from the floating panel, or holds it first.
  func attachSidebar() {
    guard !holdsSidebar else { return }
    sidebar.removeFromParent()
    sidebar.view.removeFromSuperview()
    addChild(sidebar)
    view.addSubview(constrained: sidebar.view)
    let sidebarView = sidebar.view
    let fill = sidebarView.widthAnchor.constraint(equalTo: view.widthAnchor)
    NSLayoutConstraint.activate([
      sidebarView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      sidebarView.topAnchor.constraint(equalTo: view.topAnchor),
      sidebarView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      fill,
    ])
    self.fill = fill
  }

  /// Gives the sidebar up to the floating panel, without the width it's held
  /// at while the item is collapsed: left on, it would hold the sidebar at
  /// that width in the panel, and the item at it for good once the sidebar
  /// came back to fill it.
  func detachSidebar() {
    guard holdsSidebar else { return }
    fixedWidth.isActive = false
    fill = nil
    sidebar.removeFromParent()
    sidebar.view.removeFromSuperview()
  }

  /// Gives the sidebar a fixed width while the item collapses or expands, so
  /// it slides with the item's edge; nil fills the item again.
  func holdSidebarWidth(_ width: CGFloat?) {
    guard holdsSidebar, let fill else { return }
    if let width {
      fill.isActive = false
      fixedWidth.constant = width
      fixedWidth.isActive = true
    } else {
      fixedWidth.isActive = false
      fill.isActive = true
    }
  }

}
