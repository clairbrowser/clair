// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The pinned section, the divider, the "New Tab" row and the Today tabs, in
/// one list that scrolls, shown by an AppKit table: this works out its rows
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
  /// Whether the pinned section is collapsed, or nil for the window's Space,
  /// whose collapse the model has.
  var isPinnedSectionCollapsed: Bool?
  /// The tab whose row is the active one, or nil for the window's.
  var highlighted: TabID?
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false
  weak var actions: (any WindowActions)?

  /// One of the list's items.
  enum Item: Identifiable {
    /// A pinned tab or a folder.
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
    /// under.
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

    /// The row as a press sees it, with whether its tab records, which moves
    /// its icon in, whether it shows its speaker and a Peek's badge, and for a
    /// split, whether each chip shows a ×.
    func pressKind(isRecording: Bool, showsSpeaker: Bool, hasPeek: Bool, closesChips: Bool) -> TabListPress.RowKind {
      switch self {
      case .pinned(.pin(let pin, _)):
        .pinnedTab(
          navigated: PinsLogic.isNavigatedAway(pin), showsSpeaker: showsSpeaker, isRecording: isRecording,
          hasPeek: hasPeek)
      case .pinned(.split(let split, _)) where split.name?.isEmpty == false: .namedSplit
      case .pinned(.split): .pinnedSplit
      case .pinned(.folder(let folder, _)): .folder(showsClose: PinsLogic.listsTabs(folder))
      case .boundary(let showsDivider): .boundary(dividerHeight: showsDivider ? Metrics.Divider.height : 0)
      case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone:
        tab.splitName?.isEmpty == false ? .namedSplit : .todaySplit(closesChips: closesChips)
      case .tab: .todayTab(showsSpeaker: showsSpeaker, isRecording: isRecording, hasPeek: hasPeek)
      }
    }

    /// Whether the row is a tab's: its own, its pinned tab's, or that of a
    /// split it's a pane of.
    func isRow(of tabID: TabID) -> Bool {
      guard tabID != ClairTabIDNone else { return false }
      return switch self {
      case .pinned(.pin(let pin, _)): pin.tabID == tabID
      case .pinned(.split(let split, _)): split.pins.contains { $0.tabID == tabID }
      case .pinned(.folder), .boundary: false
      case .tab(let tab): tab.tabID == tabID || tab.splitPartnerID == tabID
      }
    }

    /// What a drag of the row carries, if it can be dragged.
    var dragItem: SidebarDragItem? {
      switch self {
      case .pinned(.pin(let pin, _)): .pin(pin.pinID)
      // A pinned split moves as one.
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
    // A Peek has no row; its parent's row stands for both. Worked out once
    // per update, not per row.
    let rows = TabListLogic.rows(tabs)
    let peeks = model.rowPeeks(in: tabs)
    let highlighted = highlighted ?? model.highlightedTab
    let moveTargets = model.showsSpaces ? SpacesLogic.moveTargets(from: model.shownSpaceID, in: model.spaces.spaces) : []
    let collapsed = isPinnedSectionCollapsed ?? model.isPinnedSectionCollapsed
    let pinned = PinsLogic.pinnedRows(items, collapsed: collapsed, highlighted: highlighted)
    // Under the Space header, pinned tabs or not, as in Arc.
    let showsDivider = PinsLogic.showsDivider(todayRowCount: rows.count, showsPins: model.showsPins)
    let listItems: [Item] =
      pinned.map { .pinned($0) } + [.boundary(showsDivider: showsDivider)] + rows.map { .tab($0) }
    let isLive = actions != nil
    let renaming = model.renaming
    let allTabs = model.allTabs
    // The rows selected with Cmd+click and Shift+click, in the list that
    // takes presses.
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
        var closesChips = false, hasPeek = false
        switch rowContent {
        case .split(let split): closesChips = split.onChipClose != nil
        case .tab(let tab): hasPeek = tab.peek != nil
        case .pin(let pin): hasPeek = pin.peek != nil
        default: break
        }
        return TabListTable.Row(
          listRow: item.listRow, height: item.height, indent: item.indent, dropRow: dropRow(item),
          pressKind: item.pressKind(
            isRecording: isRecording(item), showsSpeaker: showsSpeaker(item), hasPeek: hasPeek,
            closesChips: closesChips),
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
      onOpen: { index in
        if listItems.indices.contains(index) { select(listItems[index]) }
      },
      menuItems: model.showsSpaces && isLive ? sidebarMenuItems : nil,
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
      selectionLead: listed?.active.flatMap { active in listItems.firstIndex { $0.dragItem == active } },
      isNewTabLit: model.opensNewTab,
      subjects: TabListReveal.Subjects(
        active: TabListReveal.Subjects.Tab(
          id: highlighted, row: listItems.first { $0.isRow(of: highlighted) }?.id),
        opened: TabListReveal.Subjects.Tab(
          id: model.openedTab, row: listItems.first { $0.isRow(of: model.openedTab) }?.id),
        namedFolder: listItems.first { item in
          if case .pinned(.folder) = item { return item.isRenamed(by: renaming, panes: []) }
          return false
        }?.id))
  }

  /// What a drag of the selected rows carries: a row listed under a selected
  /// folder goes with its folder.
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

  // MARK: Drops

  private func dropRow(_ item: Item) -> TabListDropPlace.Row {
    switch item {
    // A pinned tab's page is never a split's pane: a split with it holds a
    // copy.
    case .pinned(.pin): TabListDropPlace.Row(kind: .pinnedTab)
    case .pinned(.split): TabListDropPlace.Row(kind: .split)
    case .pinned(.folder(let folder, let place)):
      TabListDropPlace.Row(
        kind: .folder(
          listsItems: folder.isOpen ? !folder.items.isEmpty : PinsLogic.listsTabs(folder), depth: place.depth + 1))
    case .boundary(let showsDivider):
      TabListDropPlace.Row(kind: .boundary, dividerShare: showsDivider ? Metrics.Divider.height / item.height : 0)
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
    case .ownRow:
      guard let draggedRow else { return nil }
      // A Today row has no folder beside it: right above it is where it is.
      guard draggedRow < pinned.count else {
        return target(of: .gap(draggedRow), item: item, draggedRow: draggedRow, in: listItems, pinned: pinned)
      }
      return Self.target(of: PinsLogic.place(of: pinned[draggedRow], in: items))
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
  /// in the list as it is, or nil where the rows can't go.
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
    case .ownRow, .nowhere, .split:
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

  // MARK: The click

  /// Shows the row's tab, pinned tab or split, or opens or closes its folder.
  private func select(_ item: Item) {
    switch item {
    case .pinned(.pin(let pin, _)): actions?.openPin(pin.pinID)
    case .pinned(.split(let split, _)): SplitRows.open(split, actions: actions)
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: actions?.showSplit(of: tab.tabID)
    case .tab(let tab): actions?.activate(tab: tab.tabID)
    case .pinned(.folder(let folder, _)):
      actions?.toggleFolder(folder.folderID)
      actions?.folderRowClicked(folder.folderID)
    case .boundary: break
    }
  }

  // MARK: Rows

  /// Whether the row of the tab, or of the pinned tab, shows the recording
  /// dot.
  private func isRecording(_ item: Item) -> Bool {
    switch item {
    case .pinned(.pin(let pin, _)): model.tab(ofPin: pin)?.indicators.usesCameraOrMicrophone == true
    case .tab(let tab): tab.indicators.usesCameraOrMicrophone
    default: false
    }
  }

  /// Whether the row shows its tab's speaker: while the tab plays sound or is
  /// muted, a pinned tab's too.
  private func showsSpeaker(_ item: Item) -> Bool {
    switch item {
    case .pinned(.pin(let pin, _)): PinsLogic.Sound(of: model.tab(ofPin: pin)) != .none
    case .tab(let tab): PinsLogic.Sound(of: tab) != .none
    default: false
    }
  }

  /// The chip of the row's own page in the split a drop on it would make.
  private func splitPage(of item: Item) -> SplitChipPage? {
    switch item {
    case .pinned(.pin(let pin, _)):
      let tab = model.tab(ofPin: pin)
      return SplitChipPage(
        title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.rowIcon(of: pin, tab: tab), tab: tab, pin: pin)
    case .tab(let tab):
      return SplitChipPage(
        title: tab.name.flatMap { $0.isEmpty ? nil : $0 } ?? tab.title, icon: PinsLogic.icon(of: tab), tab: tab,
        pin: nil)
    default:
      return nil
    }
  }

  /// The choosing of the row's icon, if it's under way and the list is the
  /// one that takes clicks.
  private func iconEdit(of target: TabIconTarget, icon: String?) -> TabIconEdit? {
    guard actions != nil, model.iconEdit == target else { return nil }
    return TabIconEdit(target: target, icon: icon, actions: actions)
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
          moveTargets: moveTargets, rename: model.renaming?.row == .pin(pin.pinID) ? model.renaming : nil,
          iconEdit: iconEdit(of: .pin(pin.pinID), icon: pin.customIcon), actions: actions,
          tabState: tab.map(model.rowState(of:)), peekState: peek.map(model.rowState(of:)),
          developerMode: model.developerMode))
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
          isHighlighted: model.opensNewTab,
          menuItems: model.showsSpaces && actions != nil ? sidebarMenuItems : nil, actions: actions))
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone:
      // A split's row, its chips in pane order.
      return SplitRows.today(tab, model: model, highlighted: highlighted, moveTargets: moveTargets, actions: actions)
    case .tab(let tab):
      return .tab(
        TabCell.Content(
          tab: tab, isActive: tab.tabID == highlighted,
          isIncognito: model.profileKind == .incognito, canPin: model.showsPins, peek: peeks[tab.tabID],
          moveTargets: moveTargets, rename: model.renaming?.row == .tab(tab.tabID) ? model.renaming : nil,
          iconEdit: iconEdit(of: .tab(tab.tabID), icon: tab.customIcon), actions: actions,
          state: model.rowState(of: tab), peekState: peeks[tab.tabID].map(model.rowState(of:)),
          developerMode: model.developerMode))
    }
  }
}
