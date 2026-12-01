// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// The tab list's rows in an AppKit table, which `TabList` feeds
/// (migrate-sidebar-to-appkit D1 to D8): one column as wide as the sidebar,
/// each row a hosting view of its SwiftUI row, in a scroll view that fills
/// the room down to the footer. The table slides a folder's tabs and the
/// pinned section in and out (D3), takes drops with Arc's places, line and
/// band (D6, D7), and reads a press on a row (D8, D12).
struct TabListTable: NSViewRepresentable {
  /// The rows' inset from the sidebar's edges, as padding in each cell, so a
  /// band reaches both edges.
  static let inset: CGFloat = 8
  /// Room below the last row, so a list that fits never scrolls.
  static let slack: CGFloat = 8
  /// Room around a dragged row's image for its shadow.
  static let dragImagePadding: CGFloat = 8
  /// How far the pointer moves with the button down before a drag starts.
  static let dragThreshold: CGFloat = 4

  /// The rows as `TabListChange` compares them, with the list's Space and
  /// its pinned section's state.
  let state: TabListChange.State
  let heights: [CGFloat]
  /// The rows as a drop and a press see them.
  let dropRows: [TabListDropPlace.Row]
  let pressKinds: [TabListPress.RowKind]
  /// How far each row's content is indented, in a folder.
  let indents: [CGFloat]
  /// The rows showing a rename field, which takes its own clicks.
  let renamingRows: Set<Int>
  /// Each row's view, without the inset.
  let row: (Int) -> AnyView
  /// What a drag of each row carries, or nil for a row that isn't dragged.
  let dragItems: [SidebarDragItem?]
  /// Whether the list animates its changes and takes presses and drops: not
  /// the page sliding out between Spaces.
  let isLive: Bool
  /// What a dragged item is, and its row, or nil when the list takes no such
  /// drop.
  let dragged: (SidebarDragItem) -> (TabListDropPlace.Dragged, Int?)?
  /// Where a drop at a place goes, or nil for nowhere.
  let target: (TabListDropPlace, SidebarDragItem, Int?) -> SidebarDropTarget?
  let onDrop: (SidebarDragItem, SidebarDropTarget) -> Void
  /// A press on row `index` that selects.
  let onPress: (Int, TabListPress.Selection) -> Void
  /// The sidebar's own menu, for a right-click where no row takes it, or nil
  /// for none.
  let menuItems: [RowClickCatcher.Item]?
  /// Whether the rows overflow, for the line above the footer.
  let onOverflow: ((Bool) -> Void)?
  let press: TabListPress
  let dropState: TabListDropState

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeNSView(context: Context) -> TabListScrollView {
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
    // The line and the band are Clair's own (D6, D7).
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
    scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: Self.slack, right: 0)
    let coordinator = context.coordinator
    table.coordinator = coordinator
    table.dataSource = coordinator
    table.delegate = coordinator
    scroll.onResize = { [weak coordinator] in coordinator?.reportOverflow() }
    coordinator.table = table
    coordinator.scroll = scroll
    coordinator.start()
    return scroll
  }

  func updateNSView(_ scroll: TabListScrollView, context: Context) {
    context.coordinator.update(self)
  }

  static func dismantleNSView(_ scroll: TabListScrollView, coordinator: Coordinator) {
    coordinator.stop()
  }

  /// Whether rows `rowsHeight` tall overflow a scroll view `visibleHeight`
  /// tall, with the slack below them; not before it's laid out.
  static func overflows(rowsHeight: CGFloat, visibleHeight: CGFloat) -> Bool {
    visibleHeight > 0 && visibleHeight + 0.5 < rowsHeight + slack
  }

  // MARK: The coordinator

  @MainActor
  final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSDraggingSource {
    private(set) var parent: TabListTable
    weak var table: TabListTableView?
    weak var scroll: TabListScrollView?
    private var shown: TabListChange.State?
    private var heights: [CGFloat] = []
    private var overflows: Bool?
    private var monitor: Any?
    /// The ID of the row the button went down on and where, until a drag
    /// starts or the button is up: rows may come and go meanwhile.
    private var pressed: (id: String, point: NSPoint)?
    /// Whether a drag the table would take is over it.
    private var isDropTargeted = false
    /// The target of the last place a drag was over, until the rows change.
    private var lastTarget: (place: TabListDropPlace, item: SidebarDragItem, target: SidebarDropTarget?)?
    private let line = TabListInsertionLine()
    /// The row view showing the band: rows may come and go under a drag.
    private weak var bandView: TabListRowView?
    /// Runs the sidebar menu's items.
    let menuTarget = RowClickCatcher.CatcherView()

    init(_ parent: TabListTable) {
      self.parent = parent
    }

    func start() {
      update(parent)
      guard parent.isLive else { return }
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
        [weak self] event in
        MainActor.assumeIsolated { self?.pressEvent(event) }
        return event
      }
    }

    func stop() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }

    var ids: [String] { shown?.rows.map(\.id) ?? [] }

    // MARK: Updates (D3)

    func update(_ new: TabListTable) {
      parent = new
      lastTarget = nil
      guard let table else { return }
      let old = shown
      let oldHeights = Dictionary(
        zip(old?.rows.map(\.id) ?? [], heights), uniquingKeysWith: { first, _ in first })
      shown = new.state
      heights = new.heights
      let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      let change = TabListChange.between(
        old ?? TabListChange.State(rows: []), new.state,
        animates: new.isLive && table.window != nil && !reduceMotion)
      if old == nil {
        table.reloadData()
      } else if !change.isEmpty {
        apply(change, in: table)
      }
      // Rows that stayed and changed height, such as "New Tab" as the
      // divider comes and goes.
      let resized = IndexSet(
        new.state.rows.indices.filter { index in
          oldHeights[new.state.rows[index].id].map { $0 != heights[index] } ?? false
        })
      if !resized.isEmpty {
        NSAnimationContext.runAnimationGroup { context in
          context.duration = 0
          table.noteHeightOfRows(withIndexesChanged: resized)
        }
      }
      // The rows that stayed get their views again, which SwiftUI diffs.
      table.enumerateAvailableRowViews { rowView, index in
        guard index < self.ids.count, let host = rowView.view(atColumn: 0) as? NSHostingView<AnyView> else { return }
        host.rootView = self.cell(index)
      }
      // New cells lay their rows out now, so they draw on this frame rather
      // than a frame or two late, as they would sliding in with a Space.
      table.layoutSubtreeIfNeeded()
      if bandView != nil || line.superview != nil, !isDropTargeted { clearFeedback() }
      reportOverflow()
    }

    private func apply(_ change: TabListChange, in table: NSTableView) {
      switch change.style {
      case .slide(let opening):
        NSAnimationContext.runAnimationGroup { context in
          context.duration = opening ? TabListChange.openingDuration : TabListChange.closingDuration
          context.timingFunction = CAMediaTimingFunction(name: .easeOut)
          context.allowsImplicitAnimation = true
          table.beginUpdates()
          table.removeRows(at: change.removals, withAnimation: .slideUp)
          table.insertRows(at: change.insertions, withAnimation: .slideDown)
          table.endUpdates()
        }
      case .atOnce:
        // Without reloading the rows that stay, so a row under a press, a
        // drag or a rename keeps its view.
        NSAnimationContext.runAnimationGroup { context in
          context.duration = 0
          table.beginUpdates()
          table.removeRows(at: change.removals, withAnimation: [])
          table.insertRows(at: change.insertions, withAnimation: [])
          table.endUpdates()
        }
      }
    }

    private func cell(_ index: Int) -> AnyView {
      AnyView(
        parent.row(index)
          .padding(.horizontal, TabListTable.inset)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .id(ids[index]))
    }

    /// Reports whether the rows overflow, once it changes.
    func reportOverflow() {
      guard let scroll, let onOverflow = parent.onOverflow else { return }
      let now = TabListTable.overflows(
        rowsHeight: heights.reduce(0, +), visibleHeight: scroll.contentView.bounds.height)
      guard now != overflows else { return }
      overflows = now
      // Not while SwiftUI updates the view.
      DispatchQueue.main.async { onOverflow(now) }
    }

    // MARK: NSTableViewDataSource, NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int { ids.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
      heights.indices.contains(row) ? heights[row] : TabRow.pitch
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
      // A new row view never shows the band; the next move of a drag sets it.
      TabListRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
      let identifier = NSUserInterfaceItemIdentifier("row")
      if let host = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSHostingView<AnyView> {
        host.rootView = cell(row)
        return host
      }
      let host = NSHostingView(rootView: cell(row))
      host.sizingOptions = []
      host.identifier = identifier
      return host
    }

    // MARK: Drops (D6, D7, D9)

    func tableView(
      _ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
      proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
      updateDrag(info)
    }

    /// Works out where the drag would land and shows it. The table asks
    /// `validateDrop` only when its own proposed row changes, so the table
    /// view calls this on every move too: Arc's zones are finer than halves,
    /// and the side of a split follows the pointer across the sidebar.
    func updateDrag(_ info: any NSDraggingInfo) -> NSDragOperation {
      parent.press.id = nil
      guard let table, let drop = drop(at: info) else {
        isDropTargeted = false
        clearFeedback()
        return []
      }
      isDropTargeted = true
      show(drop.place, target: drop.target, in: table)
      // A move, which every sidebar drag allows, draws no badge.
      return info.draggingSourceOperationMask.contains(.move) ? .move : .generic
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
      let place = TabListDropPlace.place(
        rows: parent.dropRows, over: index, fraction: fraction, leading: point.x < table.bounds.midX,
        dragged: dragged, draggedRow: draggedRow)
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
      parent.onDrop(drop.item, drop.target)
      return true
    }

    /// The line, the band or the split's preview for `place`.
    private func show(_ place: TabListDropPlace, target: SidebarDropTarget, in tableView: NSTableView) {
      switch place {
      case .gap(let gap):
        tableView.setDropRow(gap, dropOperation: .above)
        setBand(nil)
        setSplit(nil)
        let y =
          gap < ids.count
          ? tableView.rect(ofRow: gap).minY : (ids.isEmpty ? 0 : tableView.rect(ofRow: ids.count - 1).maxY)
        var isInFolder = false
        if case .folder = target { isInFolder = true }
        line.place(at: y, inFolder: isInFolder, width: tableView.bounds.width)
        if line.superview !== tableView { tableView.addSubview(line) }
        // Above the row views, which the table may have added since.
        tableView.addSubview(line, positioned: .above, relativeTo: nil)
      case .intoFolder(let row):
        tableView.setDropRow(row, dropOperation: .on)
        line.removeFromSuperview()
        setSplit(nil)
        setBand(row)
      case .split(let row, let side):
        tableView.setDropRow(row, dropOperation: .on)
        line.removeFromSuperview()
        setBand(nil)
        setSplit(TabListDropState.Split(id: ids[row], side: side))
      }
    }

    func clearFeedback() {
      line.removeFromSuperview()
      setBand(nil)
      setSplit(nil)
    }

    /// The drag left the table or ended.
    func dragEnded() {
      isDropTargeted = false
      clearFeedback()
    }

    private func setBand(_ row: Int?) {
      let view = row.flatMap { table?.rowView(atRow: $0, makeIfNecessary: false) as? TabListRowView }
      guard view !== bandView else { return }
      bandView?.showsBand = false
      view?.showsBand = true
      bandView = view
    }

    private func setSplit(_ split: TabListDropState.Split?) {
      if parent.dropState.split != split { parent.dropState.split = split }
    }

    // MARK: The press (D8, D12)

    private func pressEvent(_ event: NSEvent) {
      guard let table else { return }
      switch event.type {
      case .leftMouseDown:
        pressed = nil
        guard event.window === table.window, let row = pressedRow(event, in: table) else { return }
        let rect = table.rect(ofRow: row)
        let point = table.convert(event.locationInWindow, from: nil)
        guard parent.pressKinds.indices.contains(row) else { return }
        let kind = parent.pressKinds[row]
        let effect = TabListPress.effect(
          of: kind, at: CGPoint(x: point.x - rect.minX, y: point.y - rect.minY), in: rect.size,
          indent: parent.indents.indices.contains(row) ? parent.indents[row] : 0,
          control: event.modifierFlags.contains(.control), isRenaming: parent.renamingRows.contains(row))
        if effect.drags {
          pressed = (ids[row], event.locationInWindow)
        }
        if effect.shrinks {
          parent.press.id = ids[row]
        }
        if effect.selects != .none {
          parent.onPress(row, effect.selects)
        }
      case .leftMouseDragged:
        guard let pressed,
          hypot(event.locationInWindow.x - pressed.point.x, event.locationInWindow.y - pressed.point.y)
            > TabListTable.dragThreshold
        else { return }
        self.pressed = nil
        if parent.press.id != nil { parent.press.id = nil }
        // The row as it's listed now, if it still is.
        guard let row = ids.firstIndex(of: pressed.id) else { return }
        beginDrag(of: row, with: event, in: table)
      case .leftMouseUp:
        pressed = nil
        if parent.press.id != nil { parent.press.id = nil }
      default:
        break
      }
    }

    // MARK: Drags (D5)

    /// Lifts row `row`: the table is the drag source, the row stays where it
    /// is until the drop, and the image is the row as a pill with a shadow.
    private func beginDrag(of row: Int, with event: NSEvent, in table: NSTableView) {
      guard parent.dragItems.indices.contains(row), let item = parent.dragItems[row] else { return }
      let pasteboardItem = NSPasteboardItem()
      pasteboardItem.setString(item.payload, forType: SidebarDragItem.pasteboardType)
      let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
      let indent = parent.indents.indices.contains(row) ? parent.indents[row] : 0
      let rect = table.rect(ofRow: row)
      let pill = NSRect(
        x: rect.minX + TabListTable.inset + indent, y: rect.minY,
        width: rect.width - 2 * TabListTable.inset - indent, height: rect.height)
      let padding = TabListTable.dragImagePadding
      draggingItem.setDraggingFrame(
        pill.insetBy(dx: -padding, dy: -padding),
        contents: liftedImage(of: row, pill: pill, in: table))
      let session = table.beginDraggingSession(with: [draggingItem], event: event, source: self)
      session.animatesToStartingPositionsOnCancelOrFail = true
      session.draggingFormation = .none
    }

    /// The row as Arc lifts it (drag-row-lifted.jpg): its pill, white in
    /// Light Mode, with a shadow, under the row as it's drawn now.
    private func liftedImage(of row: Int, pill: NSRect, in table: NSTableView) -> NSImage? {
      guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) else { return nil }
      let area = table.convert(pill, to: cell)
      guard let bitmap = cell.bitmapImageRepForCachingDisplay(in: area) else { return nil }
      cell.cacheDisplay(in: area, to: bitmap)
      let padding = TabListTable.dragImagePadding
      let isDark = table.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      let fill =
        isDark ? NSColor.white.withAlphaComponent(0.24) : NSColor.controlBackgroundColor.withAlphaComponent(0.9)
      let size = NSSize(width: pill.width + 2 * padding, height: pill.height + 2 * padding)
      return NSImage(size: size, flipped: true) { _ in
        // The row's pill: 36 pt, 2 pt from its top.
        let shape = NSRect(
          x: padding, y: padding + TabRow.pillInset, width: pill.width, height: TabRow.pillHeight)
        let path = NSBezierPath(roundedRect: shape, xRadius: TabRow.cornerRadius, yRadius: TabRow.cornerRadius)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        // Opaque under the shadow, so the shadow doesn't show through.
        (isDark ? NSColor(white: 0.25, alpha: 1) : NSColor.white).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        fill.setFill()
        path.fill()
        bitmap.draw(
          in: NSRect(x: padding, y: padding, width: pill.width, height: pill.height), from: .zero,
          operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        return true
      }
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
      dragEnded()
    }

    /// The row a press lands on: in the table's visible rows, with nothing
    /// of the window above it there, in the key window. A window that isn't
    /// key takes its first click only to come forward, as the rows' own
    /// clicks did, and a window with a sheet takes none.
    private func pressedRow(_ event: NSEvent, in table: NSTableView) -> Int? {
      let point = table.convert(event.locationInWindow, from: nil)
      guard let window = table.window, window.isKeyWindow, window.attachedSheet == nil,
        !table.isHiddenOrHasHiddenAncestor, table.visibleRect.contains(point)
      else { return nil }
      let row = table.row(at: point)
      guard row >= 0, row < ids.count,
        let hit = table.window?.contentView?.hitTest(
          table.window?.contentView?.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow),
        hit === table || hit.isDescendant(of: table)
      else { return nil }
      return row
    }

    // MARK: The empty area (D4)

    func menu() -> NSMenu? {
      parent.menuItems.map { RowClickCatcher.CatcherView.menu($0, target: menuTarget) }
    }
  }
}

/// The scroll view around the table, which reports its size changing.
final class TabListScrollView: NSScrollView {
  var onResize: (() -> Void)?

  override func layout() {
    super.layout()
    onResize?()
  }
}

/// The table: its empty area moves the window and opens the sidebar's menu
/// (D4), and a drag leaving it takes its feedback away.
final class TabListTableView: NSTableView {
  weak var coordinator: TabListTable.Coordinator?

  override func mouseDown(with event: NSEvent) {
    if row(at: convert(event.locationInWindow, from: nil)) < 0 {
      window?.performDrag(with: event)
    } else {
      super.mouseDown(with: event)
    }
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    coordinator?.menu()
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    let operation = super.draggingUpdated(sender)
    return coordinator?.updateDrag(sender) ?? operation
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    super.draggingExited(sender)
    coordinator?.dragEnded()
  }

  override func draggingEnded(_ sender: any NSDraggingInfo) {
    super.draggingEnded(sender)
    coordinator?.dragEnded()
  }

  override func concludeDragOperation(_ sender: (any NSDraggingInfo)?) {
    super.concludeDragOperation(sender)
    coordinator?.dragEnded()
  }
}

/// A row: no selection, and the accent band while a drop on a closed
/// folder's row would land in it (D7).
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

/// Where a drop between rows lands (D6): Arc's line, which is AppKit's, 2 pt
/// in the accent color with a hollow ring about 7 pt across at its leading
/// end, from 23 pt to 11 pt before the trailing edge, and 16 pt further in
/// when the place is in a folder.
final class TabListInsertionLine: NSView {
  static let leading: CGFloat = 23
  static let trailing: CGFloat = 11
  static let ring: CGFloat = 7
  static let thickness: CGFloat = 2

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Puts the line at `y` in a table `width` wide.
  func place(at y: CGFloat, inFolder: Bool, width: CGFloat) {
    let leading = Self.leading + (inFolder ? FolderRow.indent : 0)
    let height = Self.ring + Self.thickness
    frame = NSRect(
      x: leading - Self.thickness / 2, y: max(0, y - height / 2),
      width: max(0, width - Self.trailing - leading + Self.thickness), height: height)
    needsDisplay = true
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

/// A row of the tab list in its cell: drawn smaller while pressed (D8), and
/// as the split it would make while a drag over it would make one (D9).
struct TabListCell<Content: View, Preview: View>: View {
  let id: String
  /// Whether a press draws it smaller.
  let shrinks: Bool
  let press: TabListPress
  let dropState: TabListDropState
  @ViewBuilder let content: Content
  /// The split it would make, the dragged tab on the given side.
  @ViewBuilder let preview: (SplitSide) -> Preview

  var body: some View {
    if let split = dropState.split, split.id == id {
      preview(split.side)
    } else {
      content.scaleEffect(shrinks && press.id == id ? TabListPress.scale : 1)
    }
  }
}

