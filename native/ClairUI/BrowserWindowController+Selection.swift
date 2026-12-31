// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The rows selected together in the sidebar: where they drop, what their
/// menu's commands do, and Cmd+W.
extension BrowserWindowController {
  // MARK: Ending the selection

  /// Ends the selection when the window's active tab or its Space changes,
  /// and forgets the rows that left the list. Run by a `ModelEffect`, a turn
  /// after either changed.
  func followSelection() {
    let place = SelectionPlace(tab: model.activeTabID, space: model.shownSpaceID)
    defer { selectionPlace = place }
    if let previous = selectionPlace, previous != place {
      model.endSelection()
    } else {
      model.trimSelection()
    }
  }

  /// Where the window was when the selection was last looked at.
  struct SelectionPlace: Equatable {
    let tab: TabID
    let space: SpaceID
  }

  // MARK: Dropping the selection

  /// Several rows dropped together: the plan of the calls each row's drop
  /// makes, run in one turn, so the list changes once.
  func drop(rows: [SidebarDragItem], on target: SidebarDropTarget) {
    guard model.takesDrop(of: .rows(rows)) else { return }
    var target = target
    var today = model.tabs
    if model.listsOwnTabsOnly {
      // An incognito, guest or blank window lists its own tabs, and reorders them
      // among its Space's, which its other windows' tabs share: the plan
      // counts in the Space's list.
      guard case .today(let index) = target else { return }
      let spaceTabs = model.spaces.tabs(inSpace: model.shownSpaceID)
      target = .today(Self.spaceIndex(ofWindowIndex: index, windowTabs: today, spaceTabs: spaceTabs))
      today = spaceTabs
    }
    let state = SelectionDrop.State(items: model.pinnedItems, today: today)
    guard let calls = SelectionDrop.plan(rows: rows, target: target, state: state) else { return }
    run(calls)
  }

  /// The index in the Space's list of the window's tab at `index`, or right
  /// after the window's last tab.
  static func spaceIndex(ofWindowIndex index: Int, windowTabs: [any ClairTab], spaceTabs: [any ClairTab]) -> Int {
    if windowTabs.indices.contains(index),
      let place = spaceTabs.firstIndex(where: { $0.tabID == windowTabs[index].tabID })
    {
      return place
    }
    guard let last = windowTabs.last, let place = spaceTabs.firstIndex(where: { $0.tabID == last.tabID }) else {
      return 0
    }
    return place + 1
  }

  /// Makes a plan's calls, in order, in this turn.
  func run(_ calls: [SelectionDrop.Call]) {
    let spaceID = model.shownSpaceID
    let spaces = model.spaces
    for call in calls {
      switch call {
      case .pin(let tabID, let folderID, let index): spaces.pin(tab: tabID, inFolder: folderID, at: index)
      case .movePin(let pinID, let folderID, let index):
        spaces.movePin(pinID, toSpace: spaceID, folder: folderID, at: index)
      case .unpin(let pinID, let index): browser?.unpin(pinID, to: index)
      case .moveTab(let tabID, let index): browser?.move(tab: tabID, to: index)
      case .favorite(let tabID, let index): spaces.favorite(tab: tabID, at: index)
      case .movePinToFavorites(let pinID, let index): spaces.movePin(pinID, toFavoritesAt: index)
      case .moveFolder(let folderID, let outerID, let index):
        spaces.moveFolder(folderID, toSpace: spaceID, folder: outerID, at: index)
      }
    }
  }

  /// The selected rows as a drag carries them: a row listed in a selected
  /// folder goes with its folder.
  private var selectedDragRows: [SidebarDragItem] {
    let pinned = PinsLogic.pinnedRows(
      model.pinnedItems, collapsed: model.isPinnedSectionCollapsed, highlighted: model.highlightedTab)
    return TabSelectionLogic.dragged(model.selectedRows) { row in
      pinned.first { TabSelectionLogic.row($0) == row }?.place.under.map(\.folderID) ?? []
    }
  }

  // MARK: The menu's commands

  /// Copies several pages' addresses, one a line.
  private func copyLinks(_ links: [String]) {
    copyToPasteboard(links.joined(separator: "\n"))
    showToast(
      String(
        localized: "Copied Links", bundle: #bundle,
        comment: """
          Brief notice after Copy Links, in the menu of several tabs selected together in the sidebar, copies \
          their addresses.
          """))
  }

  func copyLinks(ofPins pinIDs: [PinID]) {
    copyLinks(pinIDs.compactMap(model.spaces.pin).map(model.link(of:)))
  }

  func performOnSelection(_ command: SelectionCommand) {
    let rows = model.selectedRowItems
    guard rows.count > 1 else { return }
    let dragRows = selectedDragRows
    if command == .remove, PinsLogic.removalNeedsConfirmation(rows) {
      // The selection stays while the dialog asks, and after Cancel. The rows
      // are the ones it asked about, whatever is selected by then.
      dialogs.show(ClairDialog(PinDialogs.removeRowsPage(count: rows.count))) { [weak self] answer in
        guard let self, answer == .accepted else { return }
        remove(rows)
        model.endSelection()
      }
      return
    }
    // A command leaves nothing selected but the active tab.
    defer { model.endSelection() }
    switch command {
    case .copyLinks:
      copyLinks(rows.flatMap(model.links(of:)))
    case .duplicate:
      for row in rows {
        switch row {
        case .tab(let tab): duplicate(tab: tab.tabID)
        case .todaySplit(let leading, _): duplicateSplit(of: leading.tabID)
        case .pin(let pin, _): duplicate(pin: pin.pinID)
        case .pinnedSplit(let split, _): duplicatePinnedSplit(split.pinnedSplitID)
        case .folder: break
        }
      }
    case .pin:
      // As Pin Tab pins each: at the end of the pinned section.
      guard model.showsPins else { return }
      drop(rows: dragRows, on: .pinned(model.pinnedItems.count))
    case .pinToFavorites:
      guard model.showsPins else { return }
      drop(rows: dragRows, on: .favorites(model.favoriteItems.count))
    case .moveToSpace(let spaceID):
      // A pinned tab or a folder goes to the end of the other Space's pinned
      // section, so they go in the list's order; a Today tab to the top of
      // its list, so the last goes first.
      // A row listed in a selected folder goes with its folder, as in a drag.
      let goesAlone = { (item: SidebarDragItem) in dragRows.contains(item) }
      for row in rows {
        switch row {
        case .pin(let pin, _): if goesAlone(.pin(pin.pinID)) { movePin(pin.pinID, toSpace: spaceID) }
        case .pinnedSplit(let split, _):
          if let pin = split.pins.first(where: { goesAlone(.pin($0.pinID)) }) { movePin(pin.pinID, toSpace: spaceID) }
        case .folder(let folder):
          if goesAlone(.folder(folder.folderID)) { moveFolder(folder.folderID, toSpace: spaceID) }
        case .tab, .todaySplit: break
        }
      }
      for row in rows.reversed() {
        switch row {
        case .tab(let tab): moveTab(tab.tabID, toSpace: spaceID)
        case .todaySplit(let leading, _): moveTab(leading.tabID, toSpace: spaceID)
        case .pin, .pinnedSplit, .folder: break
        }
      }
    case .newFolder:
      newFolder(with: dragRows)
    case .setMuted(let muted):
      for tab in rows.flatMap(\.openTabs) { setMuted(muted, tab: tab.tabID) }
    case .close:
      close(rows)
    case .remove:
      remove(rows)
    }
  }

  /// New Folder with N Items: an open folder at the end of the pinned
  /// section, as New Folder makes it, with `rows` in it in the list's order
  /// and its name in a field (tab-selection spec, "New Folder with N Items").
  private func newFolder(with rows: [SidebarDragItem]) {
    guard model.showsPins else { return }
    var state = SelectionDrop.State(items: model.pinnedItems, today: model.tabs)
    if model.isPinnedSectionCollapsed {
      pinsPreferences.setCollapsed(false, for: model.shownSpaceID)
    }
    guard
      let folderID = model.spaces.createFolder(
        named: PinsLogic.newFolderName, inSpace: model.shownSpaceID, at: state.pinned.count)
    else { return }
    // The model hears of the folder a turn later: the plan is told now.
    state.pinned.append(.folder(id: folderID, items: []))
    if let calls = SelectionDrop.plan(rows: rows, target: .folder(folderID, 0), state: state) {
      run(calls)
    }
    nameNewFolder(folderID)
  }

  /// Close Tabs: closes each selected tab as Close Tab in its own menu does.
  /// A pinned tab's page closes and its pin stays; a folder stays as it is.
  private func close(_ rows: [SelectedRow]) {
    for row in rows {
      switch row {
      case .tab(let tab): close(tab: tab.tabID)
      case .todaySplit(let leading, _): closeSplit(of: leading.tabID)
      case .pin(let pin, let tab): if tab != nil { closeKeepingPin(pin.pinID) }
      case .pinnedSplit(_, let tabs): if let tab = tabs.compactMap({ $0 }).first { closeSplit(of: tab.tabID) }
      case .folder: break
      }
    }
  }

  /// Remove Pins and Remove: a folder goes with everything in it, a pin with
  /// its page, and a Today tab closes, in the list's order. Every row is
  /// removed by itself, though a folder takes the rows listed in it and one
  /// pin of a split takes the other: while the dialog asked, another window
  /// may have moved a row out of its folder or separated the split. The host
  /// ignores what's already gone.
  private func remove(_ rows: [SelectedRow]) {
    for row in rows {
      switch row {
      case .tab(let tab): close(tab: tab.tabID)
      case .todaySplit(let leading, let trailing):
        if model.allTabs.first(where: { $0.tabID == leading.tabID })?.splitPartnerID == trailing.tabID {
          closeSplit(of: leading.tabID)
        } else {
          close(tab: leading.tabID)
          close(tab: trailing.tabID)
        }
      case .pin(let pin, _): removePin(pin.pinID)
      case .pinnedSplit(let split, _): split.pins.forEach { removePin($0.pinID) }
      case .folder(let folder): model.spaces.deleteFolder(folder.folderID)
      }
    }
  }

  // MARK: Cmd+W

  /// The engine's Close Tab asks first: with rows selected together, they
  /// close as Close Tabs closes them, and it's done.
  func closeSelection() -> Bool {
    guard model.selectedRows.count > 1 else { return false }
    performOnSelection(.close)
    return true
  }
}
