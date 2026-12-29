// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the tab list's AppKit table shows, which `TabList` works out and a
/// Space's page hands to the table's coordinator: one column as wide as the
/// sidebar, a cell per row, in a scroll view that fills the room down to the
/// footer. The table slides a folder's tabs and the pinned section in and out
/// from under the row above them, fades a tab's row in and out as the tab
/// opens and closes, scrolls to the row of the tab that becomes active, takes
/// the mouse, and is the source and the destination of drags, with a line and
/// a band where they would land.
struct TabListTable {
  /// Room below the last row, so a list that fits never scrolls.
  static let slack: CGFloat = 8
  /// Room around a dragged row's image for its shadow.
  static let dragImagePadding: CGFloat = 8
  /// How far the pointer moves with the button down before a drag starts.
  static let dragThreshold: CGFloat = 4
  /// The count on a dragged selection's pill, Arc's
  /// (docs/reference/pictures/selection-drag.jpg): a red disc 18 pt across at
  /// the pill's top-leading corner, and the second pill's edge showing past
  /// the first's trailing end and below it.
  enum DragBadge {
    static let diameter: CGFloat = 18
    /// How far the disc's centre is in from the pill's corner.
    static let inset: CGFloat = 1
    static let color = NSColor(srgbRed: 0.94, green: 0.27, blue: 0.27, alpha: 1)
    static let font = NSFont.systemFont(ofSize: 11, weight: .bold)
    /// How far the second pill shows past the first.
    static let stack = NSSize(width: 6, height: 3)
  }

  /// A row as the table sees it.
  struct Row {
    let listRow: TabListRow
    let height: CGFloat
    /// How far its content is indented, in a folder.
    let indent: CGFloat
    /// The row as a drop and a press see it.
    let dropRow: TabListDropPlace.Row
    let pressKind: TabListPress.RowKind
    /// Whether it shows a rename field, which takes its own clicks.
    let isRenaming: Bool
    /// What a drag of it carries, or nil when it isn't dragged.
    let dragItem: SidebarDragItem?
    /// Its page's chip in the split a drop on it would make.
    let splitPage: SplitChipPage?
    let content: TabListContent
    /// Whether it's selected, which it shows, and whether with other rows,
    /// which its drag carries and its menu acts on.
    var isSelected = false
    var isSelectedWithOthers = false
  }

  /// What a press does to the selected rows.
  enum SelectionChange: Equatable {
    /// Cmd+click on the row at this index.
    case toggle(Int)
    /// Shift+click on it.
    case extend(Int)
    case end
  }

  /// The Space whose list it is, and whether its pinned section is collapsed.
  let space: SpaceID?
  let pinsCollapsed: Bool
  let rows: [Row]
  /// Whether the list animates its changes and takes presses and drops: not
  /// the page sliding out between Spaces.
  let isLive: Bool
  /// What a dragged item is, and its row, or nil when the list takes no such
  /// drop.
  let dragged: (SidebarDragItem) -> (TabListDropPlace.Dragged, Int?)?
  /// Where a drop at a place goes, or nil for nowhere.
  let target: (TabListDropPlace, SidebarDragItem, Int?) -> SidebarDropTarget?
  let onDrop: (SidebarDragItem, SidebarDropTarget) -> Void
  /// A click on the row at this index: it shows its tab or split, or opens or
  /// closes its folder.
  let onOpen: (Int) -> Void
  /// The sidebar's own menu, for a right-click where no row takes it, or nil
  /// for none.
  let menuItems: [MenuBuilder.Entry]?
  var onSelect: (SelectionChange) -> Void = { _ in }
  /// What a drag from a row selected with others carries: the selected rows.
  var selectionDrag: SidebarDragItem?
  /// The menu of the rows selected together, while there are several.
  var selectionMenu: (() -> [MenuBuilder.Entry])?
  /// How many rows are selected, which the dragged pill's badge reads, and
  /// the row whose pill it is: the active tab's, while it's selected.
  var selectionCount = 0
  var selectionLead: Int?
  /// Whether "New Tab" is drawn as the open tab, in place of the active one's
  /// row.
  var isNewTabLit = false
  /// What the list may scroll to.
  var subjects = TabListReveal.Subjects()

  /// Whether a drop of `item`, dragged from the row at `row`, at `target`
  /// leaves it where it is: where a drop right under it goes, or for a folder,
  /// under which its own rows may be, one on its row.
  func stays(_ item: SidebarDragItem, from row: Int, at target: SidebarDropTarget) -> Bool {
    let own: TabListDropPlace = if case .folder = item { .ownRow } else { .gap(row + 1) }
    return target == self.target(own, item, row)
  }

  var state: TabListChange.State {
    TabListChange.State(space: space, rows: rows.map(\.listRow), pinsCollapsed: pinsCollapsed)
  }

  /// The edges past which rows `rowsHeight` tall are hidden, in a list that
  /// shows `visible` of them; none before it's laid out. The slack below the
  /// rows doesn't count.
  static func hiddenEdges(rowsHeight: CGFloat, visible: ClosedRange<CGFloat>) -> TabListEdges {
    guard visible.lowerBound < visible.upperBound else { return [] }
    var edges: TabListEdges = []
    if visible.lowerBound > 0.5 && rowsHeight > 0 { edges.insert(.top) }
    if visible.upperBound < rowsHeight - 0.5 { edges.insert(.bottom) }
    return edges
  }

  // MARK: The coordinator

  @MainActor
  final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSDraggingSource {
    private(set) var parent: TabListTable
    weak var table: TabListTableView?
    weak var scroll: TabListScrollView?
    private var shown: TabListChange.State?
    private var heights: [CGFloat] = []
    /// New rows to fade in once they're laid out.
    private var fadingIn: IndexSet?
    /// Rows that went, to fade out once those that stay are laid out.
    private var fadingOut: FadeOut?
    /// The pictures of the rows that fade out.
    private(set) var fadingPictures: [NSView] = []
    /// A slide to start once the rows are laid out.
    private var pendingSlide: PendingSlide?
    /// Ends the slide that runs.
    private var slideTimer: Timer?
    /// The rows masked while they slide in.
    private var maskedRows: [NSView] = []
    /// The pictures of the rows that slide away, each run's in a view that
    /// clips them.
    private(set) var slideOverlays: [NSView] = []
    /// Whether a slide runs.
    private(set) var isSliding = false
    private var hiddenEdges: TabListEdges?
    /// The edges past which rows are hidden changed; `animated`, unless
    /// they're the first a list that's just made says.
    var onHiddenEdges: ((TabListEdges, _ animated: Bool) -> Void)? {
      didSet { reportEdges() }
    }
    /// The press in progress.
    private var press: Press?
    /// The last row clicked, and when, for how fast a double-click was.
    private var lastClick: (id: String, time: TimeInterval)?
    /// What the middle button, while it's down, does on release.
    private var middlePress: (() -> Void)?
    /// The row drawn smaller while the button is down.
    private var shrunkID: String? {
      didSet {
        guard shrunkID != oldValue else { return }
        for id in [oldValue, shrunkID] { if let id { cell(of: id)?.isPressed = id == shrunkID } }
      }
    }
    /// The row showing the split a drop on it would make.
    private var split: Split? {
      didSet {
        guard split != oldValue else { return }
        for id in [oldValue?.id, split?.id] { if let id, let cell = cell(of: id) { showSplit(in: cell, id: id) } }
      }
    }
    /// Whether a drag the table would take is over it.
    private var isDropTargeted = false
    /// Whether a row of this list is being dragged.
    private var isDragging = false
    /// The row being dragged by itself that a click opens: let go where it
    /// stays, it opens. Tests set it.
    var draggedClick: String?
    /// The dragged rows while the drag is over the list, whose content is
    /// faint.
    private var dimmed: Set<String> = [] {
      didSet {
        for id in dimmed.symmetricDifference(oldValue) { cell(of: id)?.setDimmed(dimmed.contains(id), animated: true) }
      }
    }
    /// How long the drag has rested where it would make a split.
    private var splitRest = TabListSplitRest()
    /// The uptime, which tests set.
    var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    /// What the list was last given to scroll to.
    private var subjects: TabListReveal.Subjects?
    /// A scroll to a row that waits for the list to be laid out, or for the
    /// button to go up: the row under a press stays under it.
    private var waitingReveal: (reveal: TabListReveal, animated: Bool)?
    /// Where a scroll to a row under way ends, and which it is, counted.
    private var revealTop: CGFloat?
    private var revealCount = 0
    /// The target of the last place a drag was over, until the rows change.
    private var lastTarget: (place: TabListDropPlace, item: SidebarDragItem, target: SidebarDropTarget?)?
    private let line = TabListInsertionLine()
    /// Whether Reduce Motion is on, which tests set.
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// The row view showing the band: rows may come and go under a drag.
    private weak var bandView: TabListRowView?

    init(_ parent: TabListTable) {
      self.parent = parent
    }

    /// A press of the primary button on a row: rows may come and go while it
    /// lasts, so it names its row by ID.
    private struct Press {
      let id: String
      /// In the window.
      let start: NSPoint
      let effect: TabListPress.Effect
      let isNewTab: Bool
      /// Whether the row draws smaller while the button is down on it.
      let shrinks: Bool
    }

    /// A row that goes, as it looked, and where it was in the table.
    private struct RowPicture {
      let row: Int
      let frame: NSRect
      /// How far down from there it was drawn, still moving to its place.
      let moved: CGFloat
      let image: NSImage
    }

    /// Rows that went: their rows in the list before, whose rows were
    /// `heights` tall in a list scrolled to `top`.
    private struct FadeOut {
      let removals: IndexSet
      let heights: [CGFloat]
      let pictures: [RowPicture]
      let top: CGFloat
    }

    /// A folder's or the pinned section's slide.
    private enum PendingSlide {
      /// The rows that came slide down from under the row before them.
      case opening(TabListChange.Slide)
      /// The pictures of the rows that went slide up under it; `removals`
      /// are their rows in the list before.
      case closing(TabListChange.Slide, removals: IndexSet, heights: [CGFloat], pictures: [RowPicture])
    }

    /// A split a dragged tab would make with a row.
    private struct Split: Equatable {
      var id: String
      /// The side the dragged tab would take.
      var side: SplitSide
    }

    /// The scroll view with the table in it.
    func makeView() -> TabListScrollView {
      let table = TabListTableView()
      table.headerView = nil
      table.backgroundColor = .clear
      table.style = .plain
      table.intercellSpacing = .zero
      table.gridStyleMask = []
      table.selectionHighlightStyle = .none
      table.allowsEmptySelection = true
      table.refusesFirstResponder = true
      table.rowSizeStyle = .custom
      table.usesAutomaticRowHeights = false
      table.focusRingType = .none
      let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("rows"))
      column.resizingMask = .autoresizingMask
      table.addTableColumn(column)
      table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
      table.registerForDraggedTypes([SidebarDragItem.pasteboardType])
      // The line and the band are Clair's own.
      table.draggingDestinationFeedbackStyle = .none
      table.setAccessibilityIdentifier("clair.tabList")
      let scroll = TabListScrollView()
      scroll.documentView = table
      scroll.drawsBackground = false
      scroll.hasVerticalScroller = true
      scroll.hasHorizontalScroller = false
      scroll.autohidesScrollers = true
      scroll.verticalScroller?.controlSize = .small
      scroll.automaticallyAdjustsContentInsets = false
      scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: TabListTable.slack, right: 0)
      // The table keeps its frame inside the clip view by an autoresizing
      // mask, with the slack as its bottom margin, which AppKit sets again
      // as it tiles the scroll view: no shorter scroll view can hold it. So
      // the list is at least that tall, just below required: a place too
      // short for it cuts the list off instead.
      let leastHeight = scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: TabListTable.slack)
      leastHeight.priority = .init(999)
      leastHeight.isActive = true
      table.coordinator = self
      table.dataSource = self
      table.delegate = self
      scroll.onResize = { [weak self] in
        self?.revealWaiting()
        self?.reportEdges()
      }
      self.table = table
      self.scroll = scroll
      update(parent)
      // Rows scroll from under a pointer that rests.
      scroll.contentView.postsBoundsChangedNotifications = true
      NotificationCenter.default.addObserver(
        self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
      return scroll
    }

    private(set) var ids: [String] = []

    private func cell(at row: Int) -> TabListCell? {
      guard let table, row >= 0, row < table.numberOfRows else { return nil }
      return table.view(atColumn: 0, row: row, makeIfNecessary: false) as? TabListCell
    }

    private func cell(of id: String) -> TabListCell? {
      ids.firstIndex(of: id).flatMap { cell(at: $0) }
    }

    // MARK: Updates

    func update(_ new: TabListTable) {
      parent = new
      lastTarget = nil
      guard let table else { return }
      let old = shown
      let previousHeights = heights
      let oldHeights = Dictionary(
        zip(old?.rows.map(\.id) ?? [], heights), uniquingKeysWith: { first, _ in first })
      let state = new.state
      shown = state
      ids = state.rows.map(\.id)
      heights = new.rows.map(\.height)
      let reduceMotion = reducesMotion()
      let change = TabListChange.between(
        old ?? TabListChange.State(rows: []), state,
        animates: new.isLive && table.window != nil && !reduceMotion)
      // A slide under way ends where it was going once the rows change
      // again. It goes on through an update that only changes what they
      // show, such as a title or the row under the pointer.
      if old == nil || !change.isEmpty || heights != previousHeights { endSlide() }
      if old?.space != state.space { endFadeOut() }
      if old == nil {
        table.reloadData()
      } else if !change.isEmpty {
        apply(change, in: table, previousHeights: previousHeights)
      }
      // Rows that stayed and changed height, such as "New Tab" as the
      // divider comes and goes.
      let resized = IndexSet(
        ids.indices.filter { index in oldHeights[ids[index]].map { $0 != heights[index] } ?? false })
      if !resized.isEmpty {
        NSAnimationContext.runAnimationGroup { context in
          context.duration = 0
          table.noteHeightOfRows(withIndexesChanged: resized)
        }
      }
      // The rows that stayed show what changed. One that became another kind,
      // as a tab that joined a split, needs another cell.
      var replaced = IndexSet()
      table.enumerateAvailableRowViews { rowView, index in
        guard self.ids.indices.contains(index), let cell = rowView.view(atColumn: 0) as? TabListCell else { return }
        if type(of: cell) == new.rows[index].content.cellType {
          self.show(index, in: cell, slide: change.style.slideDuration)
        } else {
          replaced.insert(index)
        }
      }
      if !replaced.isEmpty {
        table.reloadData(forRowIndexes: replaced, columnIndexes: IndexSet(integer: 0))
      }
      // New cells lay their rows out now, so they draw on this frame rather
      // than a frame or two late, as they would sliding in with a Space.
      table.layoutSubtreeIfNeeded()
      if let fading = fadingIn {
        fadingIn = nil
        fadeIn(fading, in: table)
      }
      if let fading = fadingOut {
        fadingOut = nil
        fadeOut(fading, in: table)
      }
      if let slide = pendingSlide {
        pendingSlide = nil
        start(slide, in: table)
      }
      if bandView != nil || line.isShown, !isDropTargeted { clearFeedback() }
      // Another Space's list is there at once.
      revealNext(animated: old != nil && old?.space == state.space && !reduceMotion)
      updateHovers()
      reportEdges()
    }

    // MARK: Scrolling to a row

    /// Scrolls to what the list's rows, as they are now, ask for, but never
    /// under a drag.
    private func revealNext(animated: Bool) {
      let old = subjects
      subjects = parent.subjects
      guard parent.isLive, let next = TabListReveal.next(from: old, to: parent.subjects) else { return }
      waitingReveal = isDragging || isDropTargeted ? nil : (next, animated)
      revealWaiting()
    }

    private func revealWaiting() {
      guard let (reveal, animated) = waitingReveal, press == nil, let table, let scroll else { return }
      let clip = scroll.contentView
      guard clip.bounds.height > 0 else { return }
      waitingReveal = nil
      guard let index = ids.firstIndex(of: reveal.row) else { return }
      let row = table.rect(ofRow: index)
      // From where a scroll under way ends, not where it has got to.
      let top = revealTop ?? clip.bounds.minY
      guard
        let end = TabListReveal.top(
          showing: row.minY...row.maxY, at: reveal.place, visible: top...(top + clip.bounds.height),
          contentHeight: heights.reduce(0, +) + TabListTable.slack)
      else { return }
      let origin = NSPoint(x: clip.bounds.minX, y: end)
      revealCount += 1
      guard animated, table.window?.isVisible == true else {
        revealTop = nil
        clip.scroll(to: origin)
        scroll.reflectScrolledClipView(clip)
        return
      }
      revealTop = end
      let count = revealCount
      WindowMotion.run({ context in
        context.duration = reveal.place.duration
        context.timingFunction = TabListChange.fadeTiming
        clip.animator().setBoundsOrigin(origin)
      }) { [weak self] in
        guard let self, self.revealCount == count else { return }
        self.revealTop = nil
        scroll.reflectScrolledClipView(clip)
      }
    }

    /// Stops a scroll to a row where it has got to, as a press or a drag
    /// begins: what's under the pointer stays there.
    private func stopReveal() {
      guard revealTop != nil, let scroll else { return }
      revealTop = nil
      revealCount += 1
      let clip = scroll.contentView
      let origin = clip.bounds.origin
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0
        clip.animator().setBoundsOrigin(origin)
      }
      scroll.reflectScrolledClipView(clip)
    }

    /// Shows row `index` in `cell`, its indent following a slide that lasts
    /// `slide`.
    private func show(_ index: Int, in cell: TabListCell, slide: TimeInterval? = nil) {
      let row = parent.rows[index]
      cell.show(row.content, id: ids[index], indent: row.indent, slide: slide)
      cell.yieldsToNewTab = parent.isNewTabLit
      cell.isSelected = row.isSelected
      cell.isPressed = ids[index] == shrunkID
      cell.setDimmed(dimmed.contains(ids[index]), animated: false)
      showSplit(in: cell, id: ids[index])
    }

    private func showSplit(in cell: TabListCell, id: String) {
      guard let split, split.id == id, let index = ids.firstIndex(of: id), let page = parent.rows[index].splitPage
      else {
        cell.setSplitPreview(nil, side: .leading)
        return
      }
      cell.setSplitPreview(page, side: split.side)
    }

    @objc private func scrolled() {
      updateHovers()
      reportEdges()
    }

    /// Rows moved, perhaps from under the pointer or to it.
    private func updateHovers() {
      table?.enumerateAvailableRowViews { rowView, _ in
        (rowView.view(atColumn: 0) as? TabListCell)?.updateHover()
      }
    }

    private func apply(_ change: TabListChange, in table: NSTableView, previousHeights: [CGFloat]) {
      switch change.style {
      case .slide(opening: true):
        // The table's own slide shows the new rows at once where they end,
        // so the rows go in at once and `start` slides them once they're
        // laid out. Rows that go with them just go.
        changeAtOnce(change, in: table)
        pendingSlide = .opening(TabListChange.slide(moving: change.insertions, heights: heights))
      case .slide(opening: false):
        // The rows that go leave no view to slide, so their pictures do.
        // Known gap: the document shortens at once, so a folder that closes
        // at the end of a list scrolled to its end may scroll the list while
        // the pictures slide.
        let pictures = pictures(of: change.removals, in: table)
        changeAtOnce(change, in: table)
        pendingSlide = .closing(
          TabListChange.slide(moving: change.removals, heights: previousHeights), removals: change.removals,
          heights: previousHeights, pictures: pictures)
      case .fade(opening: false):
        // The rows that go leave no view to fade over those that move up, so
        // their pictures do.
        let pictures = pictures(of: change.removals, in: table)
        let top = scroll?.contentView.bounds.minY ?? 0
        changeAtOnce(change, in: table)
        fadingOut = FadeOut(removals: change.removals, heights: previousHeights, pictures: pictures, top: top)
      case .fade(opening: true):
        // The table's own insertions show the new row only once they end, or
        // blank for a frame, so the rows go in at once and `fadeIn` animates
        // them once they're laid out.
        insert(change.insertions, in: table)
        fadingIn = change.insertions
      case .atOnce:
        changeAtOnce(change, in: table)
      }
    }

    /// Without reloading the rows that stay, so a row under a press, a drag
    /// or a rename keeps its view.
    private func changeAtOnce(_ change: TabListChange, in table: NSTableView) {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0
        table.beginUpdates()
        table.removeRows(at: change.removals, withAnimation: [])
        table.insertRows(at: change.insertions, withAnimation: [])
        table.endUpdates()
      }
    }

    private func insert(_ indexes: IndexSet, in table: NSTableView) {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0
        table.insertRows(at: indexes, withAnimation: [])
      }
    }

    /// Fades the new rows at `indexes` in where they stand, and slides the
    /// rows below them down from where they were, once the rows are laid out,
    /// so their views are there.
    private func fadeIn(_ indexes: IndexSet, in table: NSTableView) {
      table.enumerateAvailableRowViews { rowView, index in
        if indexes.contains(index) {
          rowView.wantsLayer = true
          rowView.layer?.add(Self.fade(CABasicAnimation(keyPath: "opacity"), from: 0, to: 1), forKey: "fadeIn")
        } else {
          // How far it moved down: the new rows above it.
          Self.settle(rowView, from: -indexes.filter { $0 < index }.reduce(0) { $0 + heights[$1] })
        }
      }
      endFade()
    }

    /// Fades the pictures of the rows that went out where they were, over the
    /// rows below them, which slide up from where they were.
    private func fadeOut(_ fade: FadeOut, in table: NSTableView) {
      // A list that is shorter than it was scrolled to shows its end: every row
      // moved down by that.
      let shift = fade.top - (scroll?.contentView.bounds.minY ?? fade.top)
      let distances = TabListChange.slide(moving: fade.removals, heights: fade.heights).distances
      let staying = distances.indices.filter { !fade.removals.contains($0) }
      table.enumerateAvailableRowViews { rowView, index in
        guard staying.indices.contains(index) else { return }
        Self.settle(rowView, from: distances[staying[index]] - shift)
      }
      for picture in fade.pictures {
        let overlay = TabListSlideOverlay(frame: picture.frame.offsetBy(dx: 0, dy: picture.moved - shift))
        overlay.addSubview(Self.imageView(of: picture, in: overlay.bounds))
        table.addSubview(overlay)
        fadingPictures.append(overlay)
        let animation = Self.fade(CABasicAnimation(keyPath: "opacity"), from: 1, to: 0)
        // Until the timer takes it away.
        animation.isRemovedOnCompletion = false
        animation.fillMode = .both
        overlay.layer?.add(animation, forKey: "fadeOut")
      }
      endFade()
    }

    private static func fade(_ animation: CABasicAnimation, from: CGFloat, to: CGFloat) -> CABasicAnimation {
      animation.fromValue = from
      animation.toValue = to
      animation.duration = TabListChange.fadeDuration
      animation.timingFunction = TabListChange.fadeTiming
      return animation
    }

    /// Moves a row to its place from `distance` below it, on top of any such
    /// move under way, so that tabs opened or closed one after another don't
    /// make the rows jump.
    private static func settle(_ rowView: NSView, from distance: CGFloat) {
      guard distance != 0 else { return }
      rowView.wantsLayer = true
      guard let layer = rowView.layer else { return }
      let move = fade(CABasicAnimation(keyPath: "position.y"), from: -up(distance, for: layer), to: 0)
      move.isAdditive = true
      // A frame can show before it begins.
      move.fillMode = .backwards
      // A key of its own, so it doesn't end the one before.
      layer.add(move, forKey: "settle.\(UUID())")
    }

    /// Once the fade that has just started is over: by a timer, as a slide.
    private func endFade() {
      let pictures = fadingPictures
      let timer = Timer(timeInterval: TabListChange.fadeDuration, repeats: false) { [weak self] _ in
        MainActor.assumeIsolated {
          for picture in pictures { picture.removeFromSuperview() }
          self?.fadingPictures.removeAll(where: pictures.contains)
          self?.updateHovers()
        }
      }
      RunLoop.main.add(timer, forMode: .common)
    }

    private func endFadeOut() {
      for picture in fadingPictures { picture.removeFromSuperview() }
      fadingPictures = []
    }

    // MARK: The slide

    /// The key of every animation a slide adds.
    static let slideKey = "clair.slide"

    /// The rows at `rows` that have a view, drawn as they look now.
    private func pictures(of rows: IndexSet, in table: NSTableView) -> [RowPicture] {
      rows.compactMap { row in
        guard let view = table.rowView(atRow: row, makeIfNecessary: false),
          let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        let moved = view.layer.flatMap { layer in
          layer.presentation().map { -Self.up($0.position.y - layer.position.y, for: layer) }
        }
        return RowPicture(row: row, frame: table.rect(ofRow: row), moved: moved ?? 0, image: image)
      }
    }

    private static func imageView(of picture: RowPicture, in frame: NSRect) -> NSImageView {
      let view = NSImageView(frame: frame)
      view.image = picture.image
      view.imageScaling = .scaleNone
      view.setAccessibilityElement(false)
      return view
    }

    /// `distance` up, as a translation of `layer` in the layer it's in.
    private static func up(_ distance: CGFloat, for layer: CALayer) -> CGFloat {
      layer.superlayer?.contentsAreFlipped() == false ? distance : -distance
    }

    private static func translation(from: CGFloat, to: CGFloat, over duration: TimeInterval) -> CABasicAnimation {
      let slide = CABasicAnimation(keyPath: "transform.translation.y")
      slide.fromValue = from
      slide.toValue = to
      slide.duration = duration
      slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
      // Until the timer ends the slide, so nothing shows at rest before it.
      slide.fillMode = .both
      slide.isRemovedOnCompletion = false
      return slide
    }

    /// Starts `slide`, once the rows are laid out, and ends it by a timer: a
    /// window out of sight may never reach an animation's completion.
    private func start(_ slide: PendingSlide, in table: NSTableView) {
      isSliding = true
      let duration: TimeInterval
      switch slide {
      case .opening(let plan):
        duration = TabListChange.openingDuration
        slideIn(plan, in: table, over: duration)
      case .closing(let plan, let removals, let heights, let pictures):
        duration = TabListChange.closingDuration
        slideOut(plan, removals: removals, heights: heights, pictures: pictures, in: table, over: duration)
      }
      let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
        MainActor.assumeIsolated { self?.endSlide() }
      }
      // Also while a menu or a drag tracks the mouse.
      RunLoop.main.add(timer, forMode: .common)
      slideTimer = timer
    }

    /// Every row starts as far up as the rows that came above it are tall,
    /// and a row that came is masked at the lower edge of the row its run
    /// comes from under, which the mask follows.
    private func slideIn(_ plan: TabListChange.Slide, in table: NSTableView, over duration: TimeInterval) {
      table.enumerateAvailableRowViews { rowView, index in
        guard plan.distances.indices.contains(index), plan.distances[index] > 0 else { return }
        rowView.wantsLayer = true
        guard let layer = rowView.layer else { return }
        layer.add(
          Self.translation(from: Self.up(plan.distances[index], for: layer), to: 0, over: duration),
          forKey: Self.slideKey)
        guard let run = plan.runs.first(where: { $0.rows.contains(index) }) else { return }
        // The mask reaches up to the run's first row, and starts the run's
        // height down, where the edge is from the row.
        let above = table.rect(ofRow: index).minY - table.rect(ofRow: run.rows.lowerBound).minY
        let isFlipped = layer.contentsAreFlipped()
        let mask = CALayer()
        mask.backgroundColor = NSColor.black.cgColor
        mask.frame = CGRect(
          x: 0, y: isFlipped ? -above : 0, width: layer.bounds.width, height: layer.bounds.height + above)
        mask.add(
          Self.translation(from: isFlipped ? run.height : -run.height, to: 0, over: duration), forKey: Self.slideKey)
        layer.mask = mask
        self.maskedRows.append(rowView)
      }
    }

    /// The rows that stay start as far down as the rows that went above them
    /// were tall. Each run's pictures slide up in a view that clips them,
    /// which follows the lower edge of the row the run goes under.
    private func slideOut(
      _ plan: TabListChange.Slide, removals: IndexSet, heights: [CGFloat], pictures: [RowPicture],
      in table: NSTableView, over duration: TimeInterval
    ) {
      let staying = plan.distances.indices.filter { !removals.contains($0) }
      table.enumerateAvailableRowViews { rowView, index in
        guard staying.indices.contains(index), plan.distances[staying[index]] > 0 else { return }
        rowView.wantsLayer = true
        guard let layer = rowView.layer else { return }
        layer.add(
          Self.translation(from: -Self.up(plan.distances[staying[index]], for: layer), to: 0, over: duration),
          forKey: Self.slideKey)
      }
      for run in plan.runs {
        let shown = pictures.filter { run.rows.contains($0.row) }
        guard let first = shown.first else { continue }
        let top = first.frame.minY - heights[run.rows.lowerBound..<first.row].reduce(0, +)
        let clip = TabListSlideOverlay(
          frame: NSRect(x: 0, y: top, width: table.bounds.width, height: run.height))
        let content = TabListSlideOverlay(frame: clip.bounds)
        clip.clipsToBounds = true
        clip.addSubview(content)
        for picture in shown {
          content.addSubview(Self.imageView(of: picture, in: picture.frame.offsetBy(dx: 0, dy: -top)))
        }
        table.addSubview(clip)
        slideOverlays.append(clip)
        guard let clipLayer = clip.layer, let contentLayer = content.layer else { continue }
        clipLayer.add(
          Self.translation(from: 0, to: Self.up(run.edgeDistance, for: clipLayer), over: duration),
          forKey: Self.slideKey)
        contentLayer.add(
          Self.translation(from: 0, to: Self.up(run.height, for: contentLayer), over: duration),
          forKey: Self.slideKey)
      }
    }

    /// Ends a slide where it was going: its timer, or another change.
    private func endSlide() {
      pendingSlide = nil
      guard isSliding else { return }
      isSliding = false
      slideTimer?.invalidate()
      slideTimer = nil
      for view in slideOverlays { view.removeFromSuperview() }
      slideOverlays = []
      for view in maskedRows { view.layer?.mask = nil }
      maskedRows = []
      table?.enumerateAvailableRowViews { rowView, _ in
        rowView.layer?.removeAnimation(forKey: Self.slideKey)
      }
      updateHovers()
    }

    /// Reports the edges past which rows are hidden, once they change.
    private func reportEdges() {
      guard let onHiddenEdges, let visible = scroll?.contentView.bounds, visible.height > 0 else { return }
      let now = TabListTable.hiddenEdges(rowsHeight: heights.reduce(0, +), visible: visible.minY...visible.maxY)
      guard now != hiddenEdges else { return }
      let isFirst = hiddenEdges == nil
      hiddenEdges = now
      onHiddenEdges(now, !isFirst && !reducesMotion())
    }

    // MARK: NSTableViewDataSource, NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int { ids.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
      heights.indices.contains(row) ? heights[row] : Metrics.Row.pitch
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
      // A new row view never shows the band; the next move of a drag sets it.
      TabListRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
      guard ids.indices.contains(row) else { return nil }
      let type = parent.rows[row].content.cellType
      let identifier = NSUserInterfaceItemIdentifier(String(describing: type))
      let cell =
        tableView.makeView(withIdentifier: identifier, owner: nil) as? TabListCell ?? type.init(frame: .zero)
      cell.identifier = identifier
      show(row, in: cell)
      return cell
    }

    // MARK: Drops

    func tableView(
      _ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
      proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
      updateDrag(info)
    }

    /// Works out where the drag would land and shows it. The table asks
    /// `validateDrop` only when its own proposed row changes, so the table
    /// view calls this on every move too: a row's zones are finer than halves,
    /// the side of a split follows the pointer across the sidebar, and a split
    /// waits for the drag to rest.
    func updateDrag(_ info: any NSDraggingInfo) -> NSDragOperation {
      shrunkID = nil
      dimmed = dimmedRows(for: info)
      guard let table, let drop = drop(at: info) else {
        isDropTargeted = false
        clearFeedback()
        return []
      }
      if !isDropTargeted { stopReveal() }
      isDropTargeted = true
      show(drop.place, in: table)
      // A move, which every sidebar drag allows, draws no badge.
      return info.draggingSourceOperationMask.contains(.move) ? .move : .generic
    }

    /// The rows a drag over the list carries, its content faint there.
    private func dimmedRows(for info: any NSDraggingInfo) -> Set<String> {
      guard parent.isLive, let item = SidebarDragItem(info.draggingPasteboard), let (_, row) = parent.dragged(item)
      else { return [] }
      if case .rows = item { return Set(ids.indices.filter { parent.rows[$0].isSelected }.map { ids[$0] }) }
      return row.map { [ids[$0]] } ?? []
    }

    /// The place and target of a drop where the drag is now.
    private func drop(at info: any NSDraggingInfo)
      -> (item: SidebarDragItem, place: TabListDropPlace, target: SidebarDropTarget)?
    {
      guard parent.isLive, let table, let item = SidebarDragItem(info.draggingPasteboard),
        let (dragged, draggedRow) = parent.dragged(item)
      else { return nil }
      let point = table.convert(info.draggingLocation, from: nil)
      let over = table.row(at: point)
      let index = over >= 0 && over < ids.count ? over : nil
      let fraction = index.map { (point.y - table.rect(ofRow: $0).minY) / table.rect(ofRow: $0).height } ?? 0
      func landing(makesSplits: Bool) -> TabListDropPlace {
        TabListDropPlace.place(
          rows: parent.rows.map(\.dropRow), over: index, fraction: fraction, leading: point.x < table.bounds.midX,
          dragged: dragged, draggedRow: draggedRow, makesSplits: makesSplits)
      }
      var place = landing(makesSplits: true)
      let splitRow: String? = if case .split(let row, _) = place { ids[row] } else { nil }
      if !splitRest.isDone(on: splitRow, at: now()), splitRow != nil { place = landing(makesSplits: false) }
      // Working out a gap's place walks Today's rows, so it's done once per
      // place and item rather than on every move.
      if let cached = lastTarget, cached.place == place, cached.item == item {
        return cached.target.map { (item, place, $0) }
      }
      let target = parent.target(place, item, draggedRow)
      lastTarget = (place, item, target)
      return target.map { (item, place, $0) }
    }

    func tableView(
      _ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int,
      dropOperation: NSTableView.DropOperation
    ) -> Bool {
      // Where the pointer is as it lets go.
      let drop = drop(at: info)
      isDropTargeted = false
      clearFeedback()
      guard let drop else { return false }
      // Let go where it stays, the row is clicked: the pointer strayed.
      if let row = draggedClick.flatMap(ids.firstIndex(of:)), parent.stays(drop.item, from: row, at: drop.target) {
        parent.onSelect(.end)
        parent.onOpen(row)
      } else {
        parent.onDrop(drop.item, drop.target)
      }
      return true
    }

    /// The line, the band or the split's preview for `place`.
    private func show(_ place: TabListDropPlace, in tableView: NSTableView) {
      switch place {
      case .gap(let gap):
        tableView.setDropRow(gap, dropOperation: .above)
        setBand(nil)
        split = nil
        let y =
          gap < ids.count
          ? tableView.rect(ofRow: gap).minY : (ids.isEmpty ? 0 : tableView.rect(ofRow: ids.count - 1).maxY)
        let indent =
          TabListDropPlace.lineRow(at: gap, in: parent.rows.map(\.dropRow)).map { parent.rows[$0].indent } ?? 0
        line.show(at: y, indent: indent, in: tableView)
      case .intoFolder(let row):
        tableView.setDropRow(row, dropOperation: .on)
        line.hide()
        split = nil
        setBand(row)
      case .split(let row, let side):
        tableView.setDropRow(row, dropOperation: .on)
        line.hide()
        setBand(nil)
        split = Split(id: ids[row], side: side)
      case .ownRow, .nowhere:
        clearFeedback()
      }
    }

    func clearFeedback() {
      line.hide()
      setBand(nil)
      split = nil
    }

    /// The drag left the table or ended.
    func dragEnded() {
      isDropTargeted = false
      dimmed = []
      splitRest = TabListSplitRest()
      clearFeedback()
    }

    private func setBand(_ row: Int?) {
      let view = row.flatMap { table?.rowView(atRow: $0, makeIfNecessary: false) as? TabListRowView }
      guard view !== bandView else { return }
      bandView?.showsBand = false
      view?.showsBand = true
      bandView = view
    }

    // MARK: The mouse

    /// The row at a point of the table, as the mouse sees it.
    private func row(at point: NSPoint) -> Int? {
      guard let table else { return nil }
      let row = table.row(at: point)
      return ids.indices.contains(row) ? row : nil
    }

    private func point(of event: NSEvent) -> NSPoint {
      table?.convert(event.locationInWindow, from: nil) ?? .zero
    }

    /// The cell under an event, and the event's point in it.
    private func cell(under event: NSEvent) -> (cell: TabListCell, point: NSPoint)? {
      let point = point(of: event)
      guard let table, let row = row(at: point), let cell = cell(at: row) else { return nil }
      return (cell, cell.convert(point, from: table))
    }

    /// Whether an event is on "New Tab", which acts on the first click in a
    /// window that isn't key too, as a button does.
    func isOnNewTab(_ event: NSEvent) -> Bool {
      guard let (cell, point) = cell(under: event), let boundary = cell as? BoundaryCell else { return false }
      return boundary.isNewTab(at: point)
    }

    /// A press on a row; false where there's none. `isFirstClick` is one that
    /// also brings its window forward.
    func mouseDown(_ event: NSEvent, isFirstClick: Bool) -> Bool {
      endPress()
      stopReveal()
      guard let table, let row = row(at: point(of: event)) else {
        // The list's empty space ends the selection, before the press drags
        // the window.
        if parent.isLive { parent.onSelect(.end) }
        return false
      }
      guard parent.isLive else { return true }
      let rect = table.rect(ofRow: row)
      let point = point(of: event)
      let model = parent.rows[row]
      let effect = TabListPress.effect(
        of: model.pressKind, at: CGPoint(x: point.x - rect.minX, y: point.y - rect.minY), in: rect.size,
        indent: model.indent, clickCount: event.clickCount, control: event.modifierFlags.contains(.control),
        command: event.modifierFlags.contains(.command), shift: event.modifierFlags.contains(.shift),
        isRenaming: model.isRenaming)
      let isNewTab = isOnNewTab(event)
      press = Press(
        id: ids[row], start: event.locationInWindow, effect: effect, isNewTab: isNewTab,
        shrinks: effect.shrinks && !isFirstClick)
      if press?.shrinks == true { shrunkID = ids[row] }
      switch effect.picks {
      case .toggles: parent.onSelect(.toggle(row))
      case .extends: parent.onSelect(.extend(row))
      case .ends, .keeps: break
      }
      return true
    }

    func mouseDragged(_ event: NSEvent) {
      guard let press, let table else { return }
      // Released off "New Tab", the press does nothing.
      if press.isNewTab && press.shrinks { shrunkID = isOnNewTab(event) ? press.id : nil }
      guard press.effect.drags,
        hypot(event.locationInWindow.x - press.start.x, event.locationInWindow.y - press.start.y)
          > TabListTable.dragThreshold
      else { return }
      endPress()
      // The row as it's listed now, if it still is.
      guard let row = ids.firstIndex(of: press.id) else { return }
      beginDrag(of: row, with: event, in: table)
      if isDragging, press.effect.opens, !parent.rows[row].isSelectedWithOthers { draggedClick = press.id }
    }

    func mouseUp(_ event: NSEvent) {
      guard let press else { return }
      endPress()
      defer { revealWaiting() }
      guard let (cell, point) = cell(under: event), cell.rowID == press.id else { return }
      let index = ids.firstIndex(of: press.id)
      let previous = lastClick
      lastClick = nil
      // The model's change shows with the next layout: `parent` and its rows
      // are as they were until then.
      switch press.effect.picks {
      // Cmd+click and Shift+click picked the row, and do nothing else.
      case .toggles, .extends: return
      case .ends: parent.onSelect(.end)
      case .keeps: break
      }
      lastClick = (press.id, event.timestamp)
      if press.effect.opens, let index { parent.onOpen(index) }
      if event.clickCount == 2, let index, !parent.rows[index].isRenaming {
        let first = previous.flatMap { $0.id == press.id ? $0.time : nil }
        cell.doubleClick(at: point, after: first.map { event.timestamp - $0 })
      }
      // The divider's row is "New Tab"'s too.
      if !(cell is BoundaryCell) || press.isNewTab { cell.click(at: point) }
    }

    private func endPress() {
      press = nil
      shrunkID = nil
    }

    func middleMouseDown(_ event: NSEvent) {
      middlePress = nil
      guard parent.isLive else { return }
      middlePress = cell(under: event).flatMap { cell, point in cell.middleClickAction(at: point) }
    }

    /// Acts on what was pressed, wherever that is by now.
    func middleMouseUp() {
      middlePress?()
      middlePress = nil
    }

    /// The row's menu, or the sidebar's own where no row has one.
    func menu(for event: NSEvent) -> NSMenu? {
      guard parent.isLive else { return nil }
      // A row selected with others opens the selection's menu; any other
      // row its own, and the selection stays (tab-selection spec, "Which
      // menu a right click opens").
      if let row = row(at: point(of: event)), parent.rows[row].isSelectedWithOthers,
        let entries = parent.selectionMenu?()
      {
        return MenuBuilder.menu(entries)
      }
      if let (cell, point) = cell(under: event), let entries = cell.menuEntries(at: point) {
        return MenuBuilder.menu(entries)
      }
      return parent.menuItems.map { MenuBuilder.menu($0) }
    }

    // MARK: Drags

    /// Lifts row `row`: the table is the drag source, the row stays where it
    /// is until the drop, and the image is the row at rest, as a pill with a
    /// shadow.
    private func beginDrag(of row: Int, with event: NSEvent, in table: NSTableView) {
      guard parent.rows.indices.contains(row), let own = parent.rows[row].dragItem else { return }
      // A row selected with others carries them all.
      let selection = parent.rows[row].isSelectedWithOthers ? parent.selectionDrag : nil
      let item = selection ?? own
      let pasteboardItem = NSPasteboardItem()
      pasteboardItem.setString(item.payload, forType: SidebarDragItem.pasteboardType)
      let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
      // Lifted, and in the list, the row is as it is without the pointer.
      cell(at: row)?.endHover()
      let indent = parent.rows[row].indent
      let rect = table.rect(ofRow: row)
      let pill = NSRect(
        x: rect.minX + Metrics.Row.inset + indent, y: rect.minY,
        width: rect.width - 2 * Metrics.Row.inset - indent, height: rect.height)
      let padding = TabListTable.dragImagePadding
      // Several rows are one pill, the active tab's or else this row's, with
      // their count. It lifts from the pressed row's place.
      let count = selection == nil ? nil : parent.selectionCount
      var shown = row
      if count != nil, let lead = parent.selectionLead, parent.rows.indices.contains(lead),
        table.view(atColumn: 0, row: lead, makeIfNecessary: false) != nil
      {
        shown = lead
      }
      let shownIndent = parent.rows[shown].indent
      let shownRect = table.rect(ofRow: shown)
      let shownPill = NSRect(
        x: shownRect.minX + Metrics.Row.inset + shownIndent, y: shownRect.minY,
        width: pill.width, height: shownRect.height)
      draggingItem.setDraggingFrame(
        pill.insetBy(dx: -padding, dy: -padding),
        contents: liftedImage(of: shown, pill: shownPill, in: table, count: count))
      isDragging = true
      waitingReveal = nil
      let session = table.beginDraggingSession(with: [draggingItem], event: event, source: self)
      session.animatesToStartingPositionsOnCancelOrFail = true
      session.draggingFormation = .none
    }

    /// What the row holds, as it is without the pointer over it, on the lifted
    /// pill, which takes the place of the row's own.
    private func liftedImage(of row: Int, pill: NSRect, in table: NSTableView, count: Int? = nil) -> NSImage? {
      guard let cell = cell(at: row) else { return nil }
      cell.layoutSubtreeIfNeeded()
      let area = table.convert(pill, to: cell.box)
      guard let bitmap = cell.box.bitmapImageRepForCachingDisplay(in: area) else { return nil }
      cell.box.cacheDisplay(in: area, to: bitmap)
      return TabListTable.liftedImage(
        of: bitmap, size: pill.size, isDark: table.effectiveAppearance.isDark, count: count)
    }

    func draggingSession(
      _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
      // Within Clair only: the sidebar's own places, the favorites and the
      // page's split.
      context == .withinApplication ? [.move, .generic] : []
    }

    func draggingSession(
      _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
      isDragging = false
      draggedClick = nil
      SidebarDragItem.endDrag()
      dragEnded()
      updateHovers()
    }
  }
}

extension TabListTable {
  /// A lifted row's pill: a little of what it passes over shows through.
  static func liftedFill(isDark: Bool) -> NSColor { NSColor(white: isDark ? 0.18 : 1, alpha: 0.92) }

  /// A lifted row's image: `row`, what the row holds, `size` across, on
  /// its pill with a shadow, and room around it for the shadow. With `count`,
  /// several rows dragged together: a second pill's edge under the first and
  /// the count on a red disc at the pill's top-leading corner.
  static func liftedImage(of row: NSBitmapImageRep?, size pill: NSSize, isDark: Bool, count: Int? = nil) -> NSImage {
    let padding = dragImagePadding
    let size = NSSize(width: pill.width + 2 * padding, height: pill.height + 2 * padding)
    return NSImage(size: size, flipped: true) { _ in
      // The row's pill: 36 pt, 2 pt from its top.
      let shape = NSRect(
        x: padding, y: padding + Metrics.Row.pillInset, width: pill.width, height: Metrics.Row.pillHeight)
      let draw = { (shape: NSRect) in
        let path = NSBezierPath(roundedRect: shape, xRadius: Metrics.Row.cornerRadius, yRadius: Metrics.Row.cornerRadius)
        NSGraphicsContext.saveGraphicsState()
        // Only around the pill, whose fill would let it show through.
        let around = NSBezierPath(rect: NSRect(origin: .zero, size: size))
        around.append(path)
        around.windingRule = .evenOdd
        around.addClip()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor.black.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        liftedFill(isDark: isDark).setFill()
        path.fill()
      }
      if count != nil { draw(shape.offsetBy(dx: DragBadge.stack.width, dy: DragBadge.stack.height)) }
      draw(shape)
      row?.draw(
        in: NSRect(x: padding, y: padding, width: pill.width, height: pill.height), from: .zero,
        operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      if let count {
        let disc = NSRect(
          x: shape.minX + DragBadge.inset - DragBadge.diameter / 2,
          y: shape.minY + DragBadge.inset - DragBadge.diameter / 2, width: DragBadge.diameter,
          height: DragBadge.diameter)
        DragBadge.color.setFill()
        NSBezierPath(ovalIn: disc).fill()
        // A number, in the user's digits: no wording of Clair's.
        let text = NSAttributedString(
          string: count.formatted(), attributes: [.font: DragBadge.font, .foregroundColor: NSColor.white])
        let textSize = text.size()
        text.draw(at: NSPoint(x: disc.midX - textSize.width / 2, y: disc.midY - textSize.height / 2))
      }
      return true
    }
  }
}

/// The edges of the tab list past which it hides rows.
nonisolated struct TabListEdges: OptionSet {
  let rawValue: Int
  static let top = Self(rawValue: 1)
  static let bottom = Self(rawValue: 2)
}

/// The line at an edge of the tab list, which fades in while rows are hidden
/// past that edge.
final class TabListEdgeLine: NSView {
  static let fade: TimeInterval = 0.25
  private(set) var isShown = false

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    alphaValue = 0
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 1) }
  override var wantsUpdateLayer: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// AppKit runs it again when the appearance changes.
  override func updateLayer() {
    layer?.backgroundColor = SidebarFill.edgeLineColor.cgColor
  }

  func show(_ shows: Bool, animated: Bool) {
    guard shows != isShown else { return }
    isShown = shows
    NSAnimationContext.runAnimationGroup { context in
      context.duration = animated && window?.isVisible == true ? Self.fade : 0
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      animator().alphaValue = shows ? 1 : 0
    }
  }
}

/// The scroll view around the table, which reports its size changing.
final class TabListScrollView: NSScrollView {
  var onResize: (() -> Void)?
  /// Where the rows ended as `keepEndInView` found their end in view, until
  /// the next layout keeps it there.
  private var keptEnd: CGFloat?

  override func layout() {
    super.layout()
    if let keptEnd {
      self.keptEnd = nil
      // Rows that came meanwhile, as at launch, don't scroll the list.
      if rowsEnd == keptEnd { scrollToEnd() }
    }
    onResize?()
  }

  /// Where the last row ends, or nil without rows.
  private var rowsEnd: CGFloat? {
    guard let table = documentView as? NSTableView, table.numberOfRows > 0 else { return nil }
    return table.rect(ofRow: table.numberOfRows - 1).maxY
  }

  /// Keeps the last row in view, if it is, through the next layout, which
  /// makes the list shorter. A taller list needs nothing: AppKit leaves no
  /// room below the rows that it can fill by scrolling back.
  func keepEndInView() {
    guard let rowsEnd, contentView.bounds.height > 0, rowsEnd <= contentView.bounds.maxY + 0.5 else { return }
    keptEnd = rowsEnd
  }

  /// Scrolls down to the last row and the slack below it, if they're out of
  /// view.
  private func scrollToEnd() {
    guard let rowsEnd else { return }
    let y = rowsEnd + contentInsets.bottom - contentView.bounds.height
    guard y > contentView.bounds.minY else { return }
    contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: y))
    reflectScrolledClipView(contentView)
  }
}

/// The table: it takes the mouse for its rows, its empty area moves the
/// window and opens the sidebar's menu, and a drag leaving it takes its
/// feedback away.
final class TabListTableView: NSTableView {
  weak var coordinator: TabListTable.Coordinator?
  /// The event that brought the window forward as it clicked.
  private var firstClick: Int?

  /// A row's buttons and its rename field take their own clicks. The rest of
  /// a row is the table's, which outlives the row's view; so is the whole row
  /// for the other buttons and a Control-click.
  ///
  /// Only for a press (`pressBeingHandled(at:)`): otherwise VoiceOver and the
  /// runtime suite, which ask what's under a point, find the row's parts.
  override func hitTest(_ point: NSPoint) -> NSView? {
    hitView(at: point, press: pressBeingHandled(at: point))
  }

  /// The view under `point`, in the superview's coordinates, for `press`,
  /// or for no press.
  func hitView(at point: NSPoint, press: NSEvent?) -> NSView? {
    let hit = super.hitTest(point)
    guard let hit, hit !== self, let press else { return hit }
    switch press.type {
    case .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp: return self
    case .leftMouseDown where press.modifierFlags.contains(.control): return self
    default: break
    }
    var view: NSView? = hit
    while let current = view, current !== self {
      if current is IconButton || current is BackToPinnedURLButton || current is RenameField {
        return hit
      }
      view = current.superview
    }
    return self
  }

  override func validateProposedFirstResponder(_ responder: NSResponder, for event: NSEvent?) -> Bool { true }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    guard let event, coordinator?.isOnNewTab(event) == true else { return false }
    firstClick = event.eventNumber
    return true
  }

  override func mouseDown(with event: NSEvent) {
    let isFirstClick = firstClick == event.eventNumber
    firstClick = nil
    if event.modifierFlags.contains(.control) {
      openMenu(for: event)
    } else if coordinator?.mouseDown(event, isFirstClick: isFirstClick) != true {
      window?.performDrag(with: event)
    }
  }

  override func mouseDragged(with event: NSEvent) { coordinator?.mouseDragged(event) }
  override func mouseUp(with event: NSEvent) { coordinator?.mouseUp(event) }

  override func otherMouseDown(with event: NSEvent) {
    if event.buttonNumber == 2 { coordinator?.middleMouseDown(event) }
  }

  override func otherMouseUp(with event: NSEvent) {
    if event.buttonNumber == 2 { coordinator?.middleMouseUp() }
  }

  /// Opened here, so that the table doesn't ring the row.
  override func rightMouseDown(with event: NSEvent) { openMenu(for: event) }

  private func openMenu(for event: NSEvent) {
    if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
  }

  override func menu(for event: NSEvent) -> NSMenu? { coordinator?.menu(for: event) }

  /// Also while the drag rests, which is what makes a split.
  override func wantsPeriodicDraggingUpdates() -> Bool { true }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    let operation = super.draggingUpdated(sender)
    return coordinator?.updateDrag(sender) ?? operation
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    super.draggingExited(sender)
    coordinator?.dragEnded()
  }

  /// Not passed on: `NSTableView` doesn't have it, and Esc during a drag
  /// would quit Clair.
  override func draggingEnded(_ sender: any NSDraggingInfo) {
    coordinator?.dragEnded()
  }

  override func concludeDragOperation(_ sender: (any NSDraggingInfo)?) {
    super.concludeDragOperation(sender)
    coordinator?.dragEnded()
  }
}

/// A row: no selection, and the accent band while a drop on a folder's row
/// would land in it.
final class TabListRowView: NSTableRowView {
  var showsBand = false {
    didSet { if showsBand != oldValue { needsDisplay = true } }
  }

  /// Arc's band: the accent color at about 50%, as measured.
  static let bandOpacity: CGFloat = 0.5

  override func drawSelection(in dirtyRect: NSRect) {}

  override func drawBackground(in dirtyRect: NSRect) {
    guard showsBand else { return }
    NSColor.controlAccentColor.withAlphaComponent(Self.bandOpacity).setFill()
    bounds.fill()
  }
}

/// What holds the pictures of the rows that slide away as a folder closes, or
/// fade out as their tabs close: in the table over the rows, placed by its
/// frame where the rows were, and gone when the animation ends. It takes no
/// clicks and VoiceOver doesn't see it.
final class TabListSlideOverlay: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func accessibilityChildren() -> [Any]? { [] }
}

/// Where a drop between rows lands: Arc's line, which is AppKit's, 2 pt
/// in the accent color with a hollow ring about 7 pt across at its leading
/// end, from 23 pt to 11 pt before the trailing edge, and as much further in as
/// the rows of the folder the place is in. It joins the table the first time it
/// shows, placed by constraints whose constants follow the place, and stays
/// there, hidden while no drop is between rows. Its layer is above the row
/// views, which the table adds and takes away under it as the list scrolls.
final class TabListInsertionLine: NSView {
  static let leading: CGFloat = 23
  static let trailing: CGFloat = 11
  static let ring: CGFloat = 7
  static let thickness: CGFloat = 2

  private var leadingPin: NSLayoutConstraint?
  private var topPin: NSLayoutConstraint?

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Whether it shows.
  var isShown: Bool { superview != nil && !isHidden }

  /// Shows the line at `y` in `table`, `indent` further in.
  func show(at y: CGFloat, indent: CGFloat, in table: NSView) {
    let leading = Self.leading + indent - Self.thickness / 2
    let top = max(0, y - (Self.ring + Self.thickness) / 2)
    if superview !== table {
      removeFromSuperview()
      wantsLayer = true
      layer?.zPosition = 1
      table.addSubview(constrained: self)
      let leadingPin = leadingAnchor.constraint(equalTo: table.leadingAnchor, constant: leading)
      let topPin = topAnchor.constraint(equalTo: table.topAnchor, constant: top)
      NSLayoutConstraint.activate([
        leadingPin, topPin,
        trailingAnchor.constraint(equalTo: table.trailingAnchor, constant: Self.thickness / 2 - Self.trailing),
        heightAnchor.constraint(equalToConstant: Self.ring + Self.thickness),
      ])
      self.leadingPin = leadingPin
      self.topPin = topPin
    }
    leadingPin?.constant = leading
    topPin?.constant = top
    isHidden = false
    needsDisplay = true
  }

  func hide() {
    if !isHidden { isHidden = true }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.controlAccentColor.set()
    let inset = Self.thickness / 2
    let ring = NSBezierPath(
      ovalIn: NSRect(x: inset, y: inset, width: Self.ring, height: Self.ring))
    ring.lineWidth = Self.thickness
    ring.stroke()
    let midY = bounds.midY
    NSRect(x: inset + Self.ring, y: midY - Self.thickness / 2, width: bounds.width - inset - Self.ring, height: Self.thickness)
      .fill()
  }
}

extension SidebarDragItem {
  static let pasteboardType = NSPasteboard.PasteboardType(type.identifier)

  /// The item a drag carries, from its pasteboard.
  init?(_ pasteboard: NSPasteboard) {
    guard let payload = pasteboard.string(forType: Self.pasteboardType) else { return nil }
    self.init(payload: payload)
  }
}
