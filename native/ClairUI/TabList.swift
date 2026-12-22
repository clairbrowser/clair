// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The pinned section, the divider, the "New Tab" row and the Today tabs, in
/// one list that scrolls (add-pinned-tabs-and-favorites D11), shown by an
/// AppKit table (migrate-sidebar-to-appkit D1, D18): this works out its rows
/// from the model. Rows drag between the pinned section and Today, and to
/// and from the favorites.
@MainActor
struct TabList {
  let model: BrowserWindowModel
  /// The Space whose list it is.
  var spaceID: SpaceID?
  /// The Today rows' tabs: the window's in its Space, or the Space sliding
  /// out's.
  let tabs: [any ClairTab]
  /// The pinned section's items, pinned tabs and folders.
  var items: [any ClairPinnedItem] = []
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false
  weak var actions: (any WindowActions)?

  /// One of the list's items.
  enum Item: Identifiable {
    /// A pinned tab or a folder (add-tab-folders D4).
    case pinned(PinsLogic.PinnedRow)
    /// The divider, when it shows, and "New Tab", as one row, so the list
    /// offers no place between them.
    case boundary(showsDivider: Bool)
    case tab(any ClairTab)

    var id: String {
      switch self {
      case .pinned(let row): row.id
      case .boundary: "boundary"
      case .tab(let tab): "tab-\(tab.tabID)"
      }
    }

    /// The row's height.
    var height: CGFloat {
      if case .boundary(let showsDivider) = self { return Metrics.Row.pitch + (showsDivider ? Metrics.Divider.height : 0) }
      return Metrics.Row.pitch
    }

    /// How far its content is indented: a step for each folder it's listed
    /// under (nest-tab-folders D5).
    var indent: CGFloat {
      if case .pinned(let row) = self { return CGFloat(row.place.depth) * Metrics.Folder.indent }
      return 0
    }

    /// The row as `TabListChange` compares it.
    var listRow: TabListRow {
      switch self {
      case .pinned(let row):
        TabListRow(
          id: id,
          kind: {
            if case .folder(let folder, _) = row { return .folder(folder.folderID, isOpen: folder.isOpen) }
            return .pinned
          }(), under: row.place.under.map(\.folderID))
      case .boundary: TabListRow(id: id, kind: .boundary)
      case .tab: TabListRow(id: id, kind: .today)
      }
    }

    /// The row as a press sees it (migrate-sidebar-to-appkit D8), with
    /// whether its tab records, which moves its icon in, and whether it shows
    /// its speaker, and for a split, whether each chip shows a ×.
    func pressKind(isRecording: Bool, showsSpeaker: Bool, closesChips: Bool) -> TabListPress.RowKind {
      switch self {
      case .pinned(.pin(let pin, _)):
        .pinnedTab(navigated: PinsLogic.isNavigatedAway(pin), showsSpeaker: showsSpeaker, isRecording: isRecording)
      case .pinned(.split(let split, _)) where split.name?.isEmpty == false: .namedSplit
      case .pinned(.split): .pinnedSplit
      case .pinned(.folder(let folder, _)): .folder(showsClose: PinsLogic.listsTabs(folder))
      case .boundary(let showsDivider): .boundary(dividerHeight: showsDivider ? Metrics.Divider.height : 0)
      case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone:
        tab.splitName?.isEmpty == false ? .namedSplit : .todaySplit(closesChips: closesChips)
      case .tab: .todayTab(showsSpeaker: showsSpeaker, isRecording: isRecording)
      }
    }

    /// What a drag of the row carries, if it can be dragged.
    var dragItem: SidebarDragItem? {
      switch self {
      case .pinned(.pin(let pin, _)): .pin(pin.pinID)
      // add-split-view D10: a pinned split moves as one.
      case .pinned(.split(let split, _)): split.pins.first.map { .pin($0.pinID) }
      case .pinned(.folder(let folder, _)): .folder(folder.folderID)
      case .boundary: nil
      case .tab(let tab): .tab(tab.tabID)
      }
    }

    /// Whether `rename` is one of the row's: for a Today row, of its panes'
    /// tabs.
    func isRenamed(by rename: RowRename?, panes: [TabID]) -> Bool {
      guard let row = rename?.row else { return false }
      switch (self, row) {
      case (.pinned(.pin(let pin, _)), .pin(let pinID)): return pin.pinID == pinID
      case (.pinned(.split(let split, _)), .pin(let pinID)): return split.pins.contains { $0.pinID == pinID }
      case (.pinned(.split(let split, _)), .pinnedSplit(let splitID)): return split.pinnedSplitID == splitID
      case (.pinned(.folder(let folder, _)), .folder(let folderID)): return folder.folderID == folderID
      case (.tab, .tab(let tabID)), (.tab, .split(let tabID)): return panes.contains(tabID)
      default: return false
      }
    }
  }

  /// What the table shows.
  var table: TabListTable {
    // A Peek has no row; its parent's row stands for both (add-peek D4).
    // Worked out once per update, not per row.
    let rows = TabListLogic.rows(tabs)
    let peeks = model.rowPeeks(in: tabs)
    let highlighted = model.highlightedTab
    let moveTargets = model.showsSpaces ? SpacesLogic.moveTargets(from: model.shownSpaceID, in: model.spaces.spaces) : []
    let collapsed = model.isPinnedSectionCollapsed
    let pinned = PinsLogic.pinnedRows(items, collapsed: collapsed, highlighted: highlighted)
    // Under the Space header, pinned tabs or not, as in Arc.
    let showsDivider = PinsLogic.showsDivider(todayRowCount: rows.count, showsPins: model.showsPins)
    let listItems: [Item] =
      pinned.map { .pinned($0) } + [.boundary(showsDivider: showsDivider)] + rows.map { .tab($0) }
    let isLive = actions != nil
    let renaming = model.renaming
    let allTabs = model.allTabs
    // The rows selected with Cmd+click and Shift+click, in the list that
    // takes presses (add-sidebar-multi-select D1).
    let listed = isLive && !model.selection.isEmpty ? model.listedRows : nil
    let selected =
      listed.map {
        TabSelectionLogic.selected(picked: model.selection.picked, activeRow: $0.active, listed: $0.rows)
      } ?? []
    let selectedSet = Set(selected.map(\.payload))
    let isSelected = { (item: Item) in item.dragItem.map { selectedSet.contains($0.payload) } ?? false }
    return TabListTable(
      space: spaceID, pinsCollapsed: collapsed,
      rows: listItems.map { item in
        let rowContent = content(of: item, peeks: peeks, highlighted: highlighted, moveTargets: moveTargets)
        var closesChips = false
        if case .split(let split) = rowContent { closesChips = split.onChipClose != nil }
        return TabListTable.Row(
          listRow: item.listRow, height: item.height, indent: item.indent, dropRow: dropRow(item),
          pressKind: item.pressKind(
            isRecording: isRecording(item), showsSpeaker: showsSpeaker(item), closesChips: closesChips),
          isRenaming: isRenamed(item, by: renaming, in: allTabs), dragItem: item.dragItem,
          splitPage: splitPage(of: item),
          content: rowContent,
          isSelected: isSelected(item), isSelectedWithOthers: selected.count > 1 && isSelected(item))
      },
      isLive: isLive,
      dragged: { item in dragged(item, in: listItems) },
      target: { place, item, draggedRow in
        target(of: place, item: item, draggedRow: draggedRow, in: listItems, pinned: pinned)
      },
      onDrop: { [weak actions] item, target in actions?.drop(item, on: target) },
      onPress: { index, _ in
        if listItems.indices.contains(index) { select(listItems[index]) }
      },
      menuItems: model.showsSpaces && isLive ? sidebarMenuItems : nil,
      onOverflow: isLive ? { [model] in model.tabListOverflows = $0 } : nil,
      onSelect: { [model] change in
        switch change {
        case .toggle(let index):
          if listItems.indices.contains(index), let row = listItems[index].dragItem { model.toggleSelection(of: row) }
        case .extend(let index):
          if listItems.indices.contains(index), let row = listItems[index].dragItem { model.extendSelection(to: row) }
        case .end:
          model.endSelection()
        }
      },
      selectionDrag: selected.count > 1 ? Self.drag(of: selected, pinned: pinned) : nil,
      selectionMenu: selected.count > 1
        ? { [model, weak actions] in SelectionMenus.items(model: model, actions: actions) } : nil,
      selectionCount: selected.count,
      selectionLead: listed?.active.flatMap { active in
        selected.contains(active) ? listItems.firstIndex { $0.dragItem == active } : nil
      })
  }

  /// What a drag of the selected rows carries: a row listed under a selected
  /// folder goes with its folder (add-sidebar-multi-select D4).
  static func drag(of selected: [SidebarDragItem], pinned: [PinsLogic.PinnedRow]) -> SidebarDragItem {
    let rows = TabSelectionLogic.dragged(selected) { row in
      pinned.first { TabSelectionLogic.row($0) == row }?.place.under.map(\.folderID) ?? []
    }
    return rows.count == 1 ? rows[0] : .rows(rows)
  }

  /// Whether the row shows a rename field.
  private func isRenamed(_ item: Item, by renaming: RowRename?, in allTabs: [any ClairTab]) -> Bool {
    guard case .tab(let tab) = item else { return item.isRenamed(by: renaming, panes: []) }
    let panes = TabListLogic.panes(of: tab, in: allTabs).map { [$0.leading.tabID, $0.trailing.tabID] } ?? [tab.tabID]
    return item.isRenamed(by: renaming, panes: panes)
  }

  /// The sidebar's own menu: the Space header's.
  private var sidebarMenuItems: [MenuBuilder.Entry] {
    guard let space = model.shownSpace else { return [] }
    return SpaceHeaderView.menuItems(for: space, model: model, actions: actions)
  }

  /// Where a drop in the list goes.
  static func target(of drop: PinsLogic.ListDrop) -> SidebarDropTarget {
    switch drop {
    case .today(let index): .today(index)
    case .pinned(let index): .pinned(index)
    case .folder(let folderID, let index): .folder(folderID, index)
    }
  }

  // MARK: Drops (migrate-sidebar-to-appkit D6, D9)

  private func dropRow(_ item: Item) -> TabListDropPlace.Row {
    switch item {
    // A pinned tab's page is never a split's pane: a split with it holds a
    // copy (split-pins-by-copy D1).
    case .pinned(.pin): TabListDropPlace.Row(kind: .pinnedTab)
    case .pinned(.split): TabListDropPlace.Row(kind: .split)
    case .pinned(.folder(let folder, let place)):
      // Closed or open, the folder's middle takes a drop while it lists
      // nothing (nest-tab-folders D6).
      TabListDropPlace.Row(
        kind: .folder(
          listsItems: folder.isOpen ? !folder.items.isEmpty : PinsLogic.listsTabs(folder), depth: place.depth + 1))
    case .boundary: TabListDropPlace.Row(kind: .boundary)
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: TabListDropPlace.Row(kind: .split)
    case .tab: TabListDropPlace.Row(kind: .todayTab)
    }
  }

  /// What `item` is, and the row it's dragged from, if it's listed.
  private func dragged(_ item: SidebarDragItem, in listItems: [Item]) -> (TabListDropPlace.Dragged, Int?)? {
    let row = listItems.firstIndex { listItem in
      switch (listItem, item) {
      case (.pinned(.split(let split, _)), .pin(let pinID)): split.pins.contains { $0.pinID == pinID }
      default: listItem.dragItem == item
      }
    }
    switch item {
    case .tab(let tabID):
      let tab = row.flatMap { index -> (any ClairTab)? in
        if case .tab(let tab) = listItems[index] { return tab }
        return nil
      } ?? model.allTabs.first { $0.tabID == tabID }
      return (.todayTab(inSplit: tab.map { $0.splitPartnerID != ClairTabIDNone } ?? false), row)
    case .pin(let pinID):
      guard let pin = model.spaces.pin(pinID) else { return nil }
      // A pinned or favorited split's pin is the whole split.
      let inSplit = pin.pinnedSplitID != nil
      return (pin.isFavorite ? .favorite(inSplit: inSplit) : .pinnedTab(inSplit: inSplit), row)
    case .folder(let folderID):
      guard let folder = model.spaces.folder(folderID) else { return nil }
      return (.folder(height: PinsLogic.height(of: folder)), row)
    case .rows(let rows):
      // Another window's selection isn't this list's to place.
      guard model.takesDrop(of: item) else { return nil }
      let indexes = rows.compactMap { row in listItems.firstIndex { $0.dragItem == row } }
      let heights = rows.compactMap { row -> Int? in
        guard case .folder(let folderID) = row, let folder = model.spaces.folder(folderID) else { return nil }
        return PinsLogic.height(of: folder)
      }
      return (.several(folderHeight: heights.max() ?? 0, rows: Set(indexes)), nil)
    }
  }

  /// Where a drop at `place` goes, nil where `item` can't go.
  private func target(
    of place: TabListDropPlace, item: SidebarDragItem, draggedRow: Int?, in listItems: [Item],
    pinned: [PinsLogic.PinnedRow]
  ) -> SidebarDropTarget? {
    if case .rows(let rows) = item {
      return target(of: place, rows: rows, in: listItems, pinned: pinned)
    }
    switch place {
    case .gap(let gap):
      // As `onMove` and `onInsert` placed rows: the row being moved no
      // longer counts once it's lifted.
      let boundary = 1
      let movingPinned = draggedRow.flatMap { $0 < pinned.count ? $0 : nil }
      let movingToday = draggedRow.flatMap { $0 >= pinned.count + boundary ? $0 - pinned.count - boundary : nil }
      return PinsLogic.listDrop(
        destination: gap, rows: pinned, items: items, collapsed: model.isPinnedSectionCollapsed,
        boundaryCount: boundary, today: tabs, movingPinnedRow: movingPinned, movingTodayRow: movingToday,
        folder: draggedFolder(item)
      ).map(Self.target(of:))
    case .intoFolder(let row):
      guard case .pinned(.folder(let folder, _)) = listItems[row] else { return nil }
      let drop = PinsLogic.ListDrop.folder(folder.folderID, 0)
      if let dragged = draggedFolder(item), !PinsLogic.fits(dragged, at: drop, in: items) { return nil }
      return Self.target(of: drop)
    case .nowhere:
      return nil
    case .split(let row, let side):
      switch listItems[row] {
      case .pinned(.pin(let pin, _)): return .split(onto: .pin(pin.pinID), side: side)
      case .tab(let tab): return .split(onto: .tab(tab.tabID), side: side)
      default: return nil
      }
    }
  }

  /// Where several rows dropped at `place` go: where one row would, counted
  /// in the list as it is, or nil where the rows can't go
  /// (add-sidebar-multi-select D5).
  private func target(
    of place: TabListDropPlace, rows: [SidebarDragItem], in listItems: [Item], pinned: [PinsLogic.PinnedRow]
  ) -> SidebarDropTarget? {
    let target: SidebarDropTarget?
    switch place {
    case .gap(let gap):
      target = PinsLogic.listDrop(
        destination: gap, rows: pinned, items: items, collapsed: model.isPinnedSectionCollapsed, boundaryCount: 1,
        today: tabs
      ).map(Self.target(of:))
    case .intoFolder(let row):
      guard case .pinned(.folder(let folder, _)) = listItems[row] else { return nil }
      target = .folder(folder.folderID, 0)
    case .nowhere, .split:
      target = nil
    }
    guard let target,
      SelectionDrop.plan(rows: rows, target: target, state: SelectionDrop.State(items: items, today: tabs)) != nil
    else { return nil }
    return target
  }

  private func draggedFolder(_ item: SidebarDragItem) -> (any ClairFolder)? {
    if case .folder(let folderID) = item { return model.spaces.folder(folderID) }
    return nil
  }

  // MARK: The press (migrate-sidebar-to-appkit D12)

  /// Selects the row's tab, as its click did.
  private func select(_ item: Item) {
    switch item {
    case .pinned(.pin(let pin, _)): actions?.openPin(pin.pinID)
    case .pinned(.split(let split, _)): SplitRows.open(split, actions: actions)
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: actions?.showSplit(of: tab.tabID)
    case .tab(let tab): actions?.activate(tab: tab.tabID)
    case .pinned(.folder), .boundary: break
    }
  }

  // MARK: Rows

  /// Whether the row's tab, or its pinned tab's, shows the recording dot
  /// (add-tab-recording-indicator).
  private func isRecording(_ item: Item) -> Bool {
    switch item {
    case .pinned(.pin(let pin, _)): model.tab(ofPin: pin)?.indicators.isRecording == true
    case .tab(let tab): tab.indicators.isRecording
    default: false
    }
  }

  /// Whether the row shows its tab's speaker: while the tab plays sound or is
  /// muted, a pinned tab's too.
  private func showsSpeaker(_ item: Item) -> Bool {
    switch item {
    case .pinned(.pin(let pin, _)): model.tab(ofPin: pin).map { $0.isAudible || $0.isMuted } ?? false
    case .tab(let tab): tab.isAudible || tab.isMuted
    default: false
    }
  }

  /// The chip of the row's own page in the split a drop on it would make.
  private func splitPage(of item: Item) -> SplitChipPage? {
    switch item {
    case .pinned(.pin(let pin, _)):
      let tab = model.tab(ofPin: pin)
      return SplitChipPage(
        title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab), tab: tab, pin: pin)
    case .tab(let tab):
      return SplitChipPage(
        title: tab.name.flatMap { $0.isEmpty ? nil : $0 } ?? tab.title, icon: tab.favicon, tab: tab, pin: nil)
    default:
      return nil
    }
  }

  /// What the row's cell shows.
  private func content(
    of item: Item, peeks: [TabID: any ClairTab], highlighted: TabID, moveTargets: [any ClairSpace]
  ) -> TabListContent {
    switch item {
    case .pinned(.pin(let pin, _)):
      let tab = model.tab(ofPin: pin)
      let peek = tab.flatMap { $0.peekID != ClairTabIDNone ? model.pinTabs[$0.peekID] : nil }
      return .pin(
        PinCell.Content(
          pin: pin, tab: tab, peek: peek, isActive: pin.tabID != ClairTabIDNone && pin.tabID == highlighted,
          isWindowKey: model.isWindowKey, moveTargets: moveTargets,
          rename: model.renaming?.row == .pin(pin.pinID) ? model.renaming : nil, actions: actions,
          tabState: tab.map(model.rowState(of:)), peekState: peek.map(model.rowState(of:))))
    case .pinned(.split(let split, _)):
      return SplitRows.pinned(split, model: model, highlighted: highlighted, moveTargets: moveTargets, actions: actions)
    case .pinned(.folder(let folder, let place)):
      return .folder(
        FolderCell.Content(
          folder: folder, canNest: place.depth + 1 < ClairMaxFolderDepth, moveTargets: moveTargets,
          rename: model.renaming?.row == .folder(folder.folderID) ? model.renaming : nil, actions: actions,
          model: model))
    case .boundary(let showsDivider):
      return .boundary(
        BoundaryCell.Content(
          showsDivider: showsDivider,
          showsClear: PinsLogic.showsClear(
            todayRowCount: TabListLogic.rowCount(tabs), showsPins: model.showsPins,
            isSidebarHovered: isSidebarHovered),
          isHighlighted: model.commandBar?.mode == .newTab,
          menuItems: model.showsSpaces && actions != nil ? sidebarMenuItems : nil, actions: actions))
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone:
      // add-split-view D2: a split's row, its chips in pane order.
      return SplitRows.today(tab, model: model, highlighted: highlighted, moveTargets: moveTargets, actions: actions)
    case .tab(let tab):
      return .tab(
        TabCell.Content(
          tab: tab, isActive: tab.tabID == highlighted, isWindowKey: model.isWindowKey,
          isIncognito: model.profileKind == .incognito, canPin: model.showsPins, peek: peeks[tab.tabID],
          moveTargets: moveTargets, rename: model.renaming?.row == .tab(tab.tabID) ? model.renaming : nil,
          actions: actions, state: model.rowState(of: tab), peekState: peeks[tab.tabID].map(model.rowState(of:))))
    }
  }
}
