// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// Where several rows dropped together go (add-sidebar-multi-select D5): the
/// calls one row's drop makes, one per row in the list's order, each with the
/// index it needs once the ones before it have run. The window runs them in
/// one turn. The engine tells of its tabs a turn later, so the plan is worked
/// out whole from the list as it is before the first call, and the table
/// shows one change, from that list to the last. A batch call in the
/// contract was rejected as a second copy of each move: three moves made in
/// one turn each land on the result of the one before.
enum SelectionDrop {
  /// One call to the engine.
  enum Call: Equatable {
    /// Pins a Today tab at an index of the pinned section, or of a folder.
    case pin(tab: TabID, folder: FolderID?, at: Int)
    /// Moves a pinned tab within the pinned section, or into or out of a
    /// folder.
    case movePin(PinID, folder: FolderID?, at: Int)
    /// Unpins a pinned tab to an index of Today, tabs and Peeks counted.
    case unpin(PinID, to: Int)
    case moveTab(TabID, to: Int)
    case favorite(tab: TabID, at: Int)
    case movePinToFavorites(PinID, at: Int)
    case moveFolder(FolderID, folder: FolderID?, at: Int)
  }

  /// An item of the pinned section.
  indirect enum Node: Equatable {
    /// A pinned tab, or a pinned split with its two, which takes one place.
    /// `tabCount` is how many tabs join Today when it's unpinned: one for
    /// each pin, open or not, and one for each open page's Peek.
    case pins(id: String, pins: [PinID], tabCount: Int)
    case folder(id: FolderID, items: [Node])

    var id: String {
      switch self {
      case .pins(let id, _, _), .folder(let id, _): id
      }
    }

    /// How many folders deep it is, counting itself; 0 for a pinned tab.
    var height: Int {
      guard case .folder(_, let items) = self else { return 0 }
      return 1 + (items.map(\.height).max() ?? 0)
    }
  }

  /// A row of Today: its tab, and how many tabs it stands for, with its Peek
  /// and a split's other pane.
  struct TodayRow: Equatable {
    var tab: TabID
    var tabCount = 1
  }

  /// The list before the drop.
  struct State: Equatable {
    var pinned: [Node] = []
    var today: [TodayRow] = []
    /// The Today rows the engine won't pin or make favorites, for their URL.
    /// A drop that would pin them leaves them where they are, and counts no
    /// place for them.
    var unpinnable: Set<TabID> = []
  }

  /// The calls that put `rows`, in the list's order, at `target`: where one
  /// row dropped there goes, counted in the list as it is, nothing lifted.
  /// Each row becomes what a single row dropped there becomes. A row listed
  /// in a dragged folder moves with it. Nil where they can't go: a folder
  /// anywhere but the pinned section, in itself or a folder in it, or deeper
  /// than folders nest (tab-selection spec, "A selection with a folder"), and
  /// any selection on a tab's row, which makes no split. Empty where they
  /// are already.
  static func plan(rows: [SidebarDragItem], target: SidebarDropTarget, state: State) -> [Call]? {
    let folders = Set(
      rows.compactMap { row -> FolderID? in
        if case .folder(let folderID) = row { return folderID }
        return nil
      })
    // A row in a dragged folder goes with the folder.
    let rows = rows.filter { row in
      guard let id = nodeID(of: row, in: state.pinned), let path = path(to: id, in: state.pinned) else { return true }
      return !path.dropLast().contains(where: folders.contains)
    }
    // A tab the engine won't pin stays a Today tab.
    let pinnable = rows.filter { row in
      if case .tab(let tabID) = row { return !state.unpinnable.contains(tabID) }
      return true
    }
    switch target {
    case .today(let index):
      guard folders.isEmpty else { return nil }
      return todayPlan(rows: rows, index: index, state: state)
    case .pinned(let index):
      return pinnedPlan(rows: pinnable, folder: nil, index: index, state: state)
    case .folder(let folderID, let index):
      guard let path = path(to: folderID, in: state.pinned), !path.contains(where: folders.contains) else {
        return nil
      }
      let tallest = folders.compactMap { node($0, in: state.pinned)?.height }.max() ?? 0
      guard path.count + tallest <= ClairMaxFolderDepth else { return nil }
      return pinnedPlan(rows: pinnable, folder: folderID, index: index, state: state)
    case .favorites(let index):
      guard folders.isEmpty else { return nil }
      // Each takes the place after the one before it that became a favorite.
      var calls: [Call] = []
      for row in pinnable {
        switch row {
        case .tab(let tabID): calls.append(.favorite(tab: tabID, at: index + calls.count))
        case .pin(let pinID): calls.append(.movePinToFavorites(pinID, at: index + calls.count))
        case .folder, .rows: break
        }
      }
      return calls
    case .split:
      return nil
    }
  }

  // MARK: Today

  private static func todayPlan(rows: [SidebarDragItem], index: Int, state: State) -> [Call] {
    var today = state.today
    let dragged = Set(
      rows.compactMap { row -> TabID? in
        if case .tab(let tabID) = row { return tabID }
        return nil
      })
    // The row the rows land before: the first that stays, from the place of
    // the drop on. Nil for the end.
    var before = 0
    var first = today.count
    for (row, entry) in today.enumerated() {
      if before >= index {
        first = row
        break
      }
      before += entry.tabCount
    }
    let anchor = today[first...].first { !dragged.contains($0.tab) }?.tab
    var waiting = dragged
    var calls: [Call] = []
    for row in rows {
      let moving: TodayRow
      var from: Int?
      switch row {
      case .tab(let tabID):
        guard let index = today.firstIndex(where: { $0.tab == tabID }) else { continue }
        moving = today.remove(at: index)
        from = index
        waiting.remove(tabID)
      case .pin:
        guard case .pins(_, _, let tabCount)? = nodeID(of: row, in: state.pinned).flatMap({ node($0, in: state.pinned) })
        else { continue }
        // Its tabs join Today; none of them is a row anything lands before.
        moving = TodayRow(tab: ClairTabIDNone, tabCount: tabCount)
      case .folder, .rows:
        continue
      }
      let to = place(
        before: anchor.flatMap { anchor in today.firstIndex { $0.tab == anchor } } ?? today.count,
        waiting: today.map { waiting.contains($0.tab) })
      today.insert(moving, at: to)
      // The tab ends at the index, with the tabs it stands for after it.
      let tabIndex = today[..<to].reduce(0) { $0 + $1.tabCount }
      switch row {
      case .tab(let tabID): if from != to { calls.append(.moveTab(tabID, to: tabIndex)) }
      case .pin(let pinID): calls.append(.unpin(pinID, to: tabIndex))
      case .folder, .rows: break
      }
    }
    return calls
  }

  // MARK: The pinned section

  private static func pinnedPlan(rows: [SidebarDragItem], folder: FolderID?, index: Int, state: State) -> [Call] {
    var pinned = state.pinned
    let ids = Set(rows.compactMap { nodeID(of: $0, in: state.pinned) })
    let siblings = items(of: folder, in: pinned)
    // The item the rows land before: the first that stays, from the place of
    // the drop on. Nil for the end.
    let anchor = siblings[min(max(index, 0), siblings.count)...].first { !ids.contains($0.id) }?.id
    var waiting = ids
    var calls: [Call] = []
    for row in rows {
      var from: (parent: FolderID?, index: Int)?
      let moving: Node
      switch row {
      case .tab(let tabID):
        moving = .pins(id: "tab-\(tabID)", pins: [], tabCount: 1)
      case .pin, .folder:
        guard let id = nodeID(of: row, in: pinned), let removed = remove(id, from: &pinned) else { continue }
        moving = removed.node
        from = (removed.parent, removed.index)
        waiting.remove(id)
      case .rows:
        continue
      }
      let siblings = items(of: folder, in: pinned)
      let to = place(
        before: anchor.flatMap { anchor in siblings.firstIndex { $0.id == anchor } } ?? siblings.count,
        waiting: siblings.map { waiting.contains($0.id) })
      insert(moving, in: folder, at: to, into: &pinned)
      switch row {
      case .tab(let tabID):
        calls.append(.pin(tab: tabID, folder: folder, at: to))
      case .pin(let pinID):
        if from?.parent != folder || from?.index != to { calls.append(.movePin(pinID, folder: folder, at: to)) }
      case .folder(let folderID):
        if from?.parent != folder || from?.index != to { calls.append(.moveFolder(folderID, folder: folder, at: to)) }
      case .rows:
        break
      }
    }
    return calls
  }

  /// Where a row goes to land before the item at `index`: before the dragged
  /// rows that wait their turn right above it, which follow the row in the
  /// list's order and land after it. So a row that's there already stays, and
  /// rows dropped where they are make no call.
  private static func place(before index: Int, waiting: [Bool]) -> Int {
    var place = index
    while place > 0, waiting[place - 1] { place -= 1 }
    return place
  }

  // MARK: The pinned items

  /// The ID of the item a row is: a folder's own, or that of the pinned tab
  /// or split holding the row's pin. Nil for a Today tab.
  private static func nodeID(of row: SidebarDragItem, in nodes: [Node]) -> String? {
    switch row {
    case .folder(let folderID): return folderID
    case .pin(let pinID):
      for node in nodes {
        switch node {
        case .pins(let id, let pins, _): if pins.contains(pinID) { return id }
        case .folder(_, let items): if let id = nodeID(of: row, in: items) { return id }
        }
      }
      return nil
    case .tab, .rows: return nil
    }
  }

  private static func node(_ id: String, in nodes: [Node]) -> Node? {
    for node in nodes {
      if node.id == id { return node }
      if case .folder(_, let items) = node, let found = self.node(id, in: items) { return found }
    }
    return nil
  }

  /// The folders around item `id`, outermost first, and `id` itself last.
  private static func path(to id: String, in nodes: [Node]) -> [String]? {
    for node in nodes {
      if node.id == id { return [id] }
      if case .folder(let folderID, let items) = node, let path = path(to: id, in: items) {
        return [folderID] + path
      }
    }
    return nil
  }

  /// The items of `folder`, or the section's own.
  private static func items(of folder: FolderID?, in nodes: [Node]) -> [Node] {
    guard let folder else { return nodes }
    guard case .folder(_, let items)? = node(folder, in: nodes) else { return [] }
    return items
  }

  private static func remove(_ id: String, from nodes: inout [Node], parent: FolderID? = nil)
    -> (node: Node, parent: FolderID?, index: Int)?
  {
    if let index = nodes.firstIndex(where: { $0.id == id }) {
      return (nodes.remove(at: index), parent, index)
    }
    for index in nodes.indices {
      guard case .folder(let folderID, var items) = nodes[index] else { continue }
      if let removed = remove(id, from: &items, parent: folderID) {
        nodes[index] = .folder(id: folderID, items: items)
        return removed
      }
    }
    return nil
  }

  private static func insert(_ node: Node, in folder: FolderID?, at index: Int, into nodes: inout [Node]) {
    guard let folder else {
      nodes.insert(node, at: min(index, nodes.count))
      return
    }
    for position in nodes.indices {
      guard case .folder(let folderID, var items) = nodes[position] else { continue }
      if folderID == folder {
        items.insert(node, at: min(index, items.count))
      } else {
        insert(node, in: folder, at: index, into: &items)
      }
      nodes[position] = .folder(id: folderID, items: items)
    }
  }
}

extension SelectionDrop.State {
  /// The list of `items` and the Today tabs `today`, Peeks included.
  init(items: [any ClairPinnedItem], today: [any ClairTab]) {
    func nodes(_ items: [any ClairPinnedItem]) -> [SelectionDrop.Node] {
      items.compactMap { item in
        if let folder = item.folder { return .folder(id: folder.folderID, items: nodes(folder.items)) }
        let pins = item.pin.map { [$0] } ?? item.split?.pins ?? []
        guard !pins.isEmpty else { return nil }
        return .pins(
          id: PinsLogic.itemID(item), pins: pins.map(\.pinID),
          tabCount: pins.reduce(0) { $0 + 1 + (PinsLogic.peek(of: $1) == nil ? 0 : 1) })
      }
    }
    pinned = nodes(items)
    self.today = TabListLogic.rows(today).map { tab in
      SelectionDrop.TodayRow(tab: tab.tabID, tabCount: TabListLogic.rowFamily(tab.tabID, in: today).count)
    }
    // A split is pinned whole, or not at all: both panes' URLs count.
    unpinnable = Set(
      TabListLogic.rows(today).filter { tab in
        let partner = today.first { $0.tabID == tab.splitPartnerID && tab.splitPartnerID != ClairTabIDNone }
        return !PinsLogic.isPinnable(tab.url) || partner.map { !PinsLogic.isPinnable($0.url) } ?? false
      }.map(\.tabID))
  }
}
