// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A row selected with others, as its commands see it.
enum SelectedRow {
  /// A Today tab.
  case tab(any ClairTab)
  /// A Today split's row, its panes in order.
  case todaySplit(leading: any ClairTab, trailing: any ClairTab)
  /// A pinned tab, with its page while it's open.
  case pin(any ClairPin, tab: (any ClairTab)?)
  /// A pinned split's row, each pin with its page while it's open.
  case pinnedSplit(any ClairPinnedSplit, tabs: [(any ClairTab)?])
  case folder(any ClairFolder)

  var isFolder: Bool {
    if case .folder = self { return true }
    return false
  }

  var isToday: Bool {
    switch self {
    case .tab, .todaySplit: true
    case .pin, .pinnedSplit, .folder: false
    }
  }

  /// The open pages of the row's own tabs; none for a folder, whose tabs
  /// aren't selected with it.
  var openTabs: [any ClairTab] {
    switch self {
    case .tab(let tab): [tab]
    case .todaySplit(let leading, let trailing): [leading, trailing]
    case .pin(_, let tab): tab.map { [$0] } ?? []
    case .pinnedSplit(_, let tabs): tabs.compactMap { $0 }
    case .folder: []
    }
  }

}

/// A command of the selection's menu, which the window runs on every selected
/// row (tab-selection spec, "Commands act on every selected row").
enum SelectionCommand: Equatable {
  case copyLinks
  case duplicate
  /// Pin Tabs: at the end of the pinned section, in the list's order.
  case pin
  /// Move to › Favorites: last, in the list's order.
  case pinToFavorites
  case moveToSpace(SpaceID)
  /// New Folder with N Items.
  case newFolder
  case setMuted(Bool)
  /// Close Tabs, and Cmd+W.
  case close
  /// Remove Pins, and Remove with a folder among the rows.
  case remove
}

extension BrowserWindowModel {
  /// What Copy Link copies for a pinned tab, its page read as the window
  /// last heard of it.
  func link(of pin: any ClairPin) -> String {
    PinsLogic.link(of: pin, tab: tab(ofPin: pin))
  }

  /// What Copy Links copies for a selected row: both pages of a split, and
  /// every tab of a folder.
  func links(of row: SelectedRow) -> [String] {
    switch row {
    case .tab(let tab): [TabListLogic.link(of: tab)].compactMap { $0 }
    case .todaySplit(let leading, let trailing): [leading, trailing].compactMap(TabListLogic.link(of:))
    case .pin(let pin, _): [link(of: pin)]
    case .pinnedSplit(let split, _): split.pins.map(link(of:))
    case .folder(let folder): PinsLogic.pins(of: folder).map(link(of:))
    }
  }

  /// Whether this window takes a drop of `item`. Rows dragged together are
  /// taken only as this window's own selection: each lands by its place in
  /// this window's list, in its Space, so rows of another window, or of the
  /// Space this one showed before, are refused whole rather than placed in
  /// part.
  func takesDrop(of item: SidebarDragItem) -> Bool {
    guard case .rows(let rows) = item else { return true }
    let selected = selectedRows
    return !rows.isEmpty && rows.allSatisfy(selected.contains)
  }

  /// The selected rows, in the list's order, as their commands see them.
  var selectedRowItems: [SelectedRow] {
    let rows = selectedRows
    guard !rows.isEmpty else { return [] }
    let allTabs = allTabs
    return rows.compactMap { row -> SelectedRow? in
      switch row {
      case .tab(let tabID):
        guard let tab = tabs.first(where: { $0.tabID == tabID }) else { return nil }
        if let panes = TabListLogic.panes(of: tab, in: allTabs) {
          return .todaySplit(leading: panes.leading, trailing: panes.trailing)
        }
        return .tab(tab)
      case .pin(let pinID):
        if let split = PinsLogic.split(containing: pinID, in: pinnedItems) {
          return .pinnedSplit(split, tabs: split.pins.map { tab(ofPin: $0) })
        }
        guard let pin = pins.first(where: { $0.pinID == pinID }) else { return nil }
        return .pin(pin, tab: tab(ofPin: pin))
      case .folder(let folderID):
        return PinsLogic.allFolders(pinnedItems).first { $0.folderID == folderID }.map { .folder($0) }
      case .rows:
        return nil
      }
    }
  }

  /// What the selection's menu offers for the selected rows.
  var selectionMenuState: PinsLogic.SelectionMenuState {
    let rows = selectedRowItems
    let open = rows.flatMap(\.openTabs)
    return PinsLogic.SelectionMenuState(
      count: rows.count,
      allToday: rows.allSatisfy(\.isToday),
      allPinned: rows.allSatisfy { !$0.isToday && !$0.isFolder },
      tallestFolder: rows.compactMap { row -> Int? in
        if case .folder(let folder) = row { return PinsLogic.height(of: folder) }
        return nil
      }.max() ?? 0,
      hasOpenPage: !open.isEmpty,
      allMuted: !open.isEmpty && open.allSatisfy(\.isMuted),
      showsPins: showsPins,
      canMoveToSpace: showsSpaces && !SpacesLogic.moveTargets(from: shownSpaceID, in: spaces.spaces).isEmpty)
  }
}

/// The menu of the rows selected together (tab-selection spec, "The menu of
/// selected tabs" and "The menu of a selection with a folder"), as
/// `MenuBuilder` entries.
@MainActor
enum SelectionMenus {
  static func items(model: BrowserWindowModel, actions: (any WindowActions)?) -> [MenuBuilder.Entry] {
    let moveTargets = model.showsSpaces ? SpacesLogic.moveTargets(from: model.shownSpaceID, in: model.spaces.spaces) : []
    return PinsLogic.selectionMenu(model.selectionMenuState).map { item -> MenuBuilder.Entry in
      guard let item else { return .separator }
      guard item.isEnabled else { return .disabled(item.title) }
      let command: SelectionCommand
      switch item.command {
      case .copyLink: command = .copyLinks
      case .duplicate: command = .duplicate
      case .pin: command = .pin
      case .newFolderWithItems: command = .newFolder
      case .mute: command = .setMuted(true)
      case .unmute: command = .setMuted(false)
      case .remove: command = .remove
      case .moveTo:
        // A folder can't be a favorite.
        let hasFolder = model.selectionMenuState.tallestFolder > 0
        return MoveToMenu.submenu(
          spaces: moveTargets,
          toFavorites: hasFolder ? nil : { [weak actions] in actions?.performOnSelection(.pinToFavorites) },
          toSpace: { [weak actions] in actions?.performOnSelection(.moveToSpace($0)) })
      default: command = .close
      }
      return .action(item.title) { [weak actions] in actions?.performOnSelection(command) }
    }
  }
}
