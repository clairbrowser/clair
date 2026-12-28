// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// The rows of the tab list a window's user picked with Cmd+click and
/// Shift+click. A row is named as a drag names it: a Today tab, a pinned tab
/// or a folder, and a split's row by its first tab or pin. What's selected is
/// derived from it, with the active tab's row (`TabSelectionLogic.selected`),
/// so a row that leaves the list leaves the selection without anyone telling
/// it.
struct TabSelection: Equatable {
  /// The picked rows, in the order they were picked.
  private(set) var picked: [SidebarDragItem] = []
  /// The row last added with Cmd+click, which a Shift+click selects from; nil
  /// for the active tab's row.
  private(set) var anchor: SidebarDragItem?
  /// The rows the last Shift+click added, which the next one replaces.
  private(set) var range: [SidebarDragItem] = []
  /// Whether a Cmd+click took the active tab's row out, while others are
  /// picked.
  private(set) var leavesOutActive = false

  var isEmpty: Bool { picked.isEmpty }

  /// Cmd+click on `row`: adds it, or takes it out. The active tab's row,
  /// which counts without being picked, goes out and comes back while others
  /// are picked (tab-selection spec, "The active tab's row is selected").
  mutating func toggle(_ row: SidebarDragItem, activeRow: SidebarDragItem?, listed: [SidebarDragItem]) {
    trim(to: listed)
    guard listed.contains(row) else { return }
    guard row != activeRow else {
      if !picked.isEmpty { leavesOutActive.toggle() }
      return
    }
    // The rows of a range are picked for good once another row is.
    range = []
    if let index = picked.firstIndex(of: row) {
      picked.remove(at: index)
      if anchor == row { anchor = nil }
      if picked.isEmpty { leavesOutActive = false }
    } else {
      picked.append(row)
      anchor = row
    }
  }

  /// Shift+click on `row`: selects every listed row from the anchor to it, in
  /// place of the range of the Shift+click before. With no anchor, when the
  /// active tab has no row, it picks the row as a Cmd+click does.
  mutating func extend(to row: SidebarDragItem, activeRow: SidebarDragItem?, listed: [SidebarDragItem]) {
    trim(to: listed)
    guard let end = listed.firstIndex(of: row) else { return }
    guard let from = anchor ?? activeRow, let start = listed.firstIndex(of: from) else {
      toggle(row, activeRow: activeRow, listed: listed)
      return
    }
    picked.removeAll(where: range.contains)
    let rows = listed[min(start, end)...max(start, end)]
    range = rows.filter { $0 != activeRow && !picked.contains($0) }
    picked += range
    // A range over the active tab's row takes it back in.
    if picked.isEmpty || activeRow.map(rows.contains) == true { leavesOutActive = false }
  }

  mutating func clear() {
    self = TabSelection()
  }

  /// Forgets the rows that aren't listed.
  mutating func trim(to listed: [SidebarDragItem]) {
    guard !picked.allSatisfy(listed.contains) else { return }
    picked.removeAll { !listed.contains($0) }
    range.removeAll { !listed.contains($0) }
    if let anchor, !listed.contains(anchor) { self.anchor = nil }
    if picked.isEmpty { leavesOutActive = false }
  }
}

/// The selection's rules that need no window.
enum TabSelectionLogic {
  /// The rows of the tab list that can be selected, in the list's order, and
  /// the active tab's among them.
  struct Listed: Equatable {
    var rows: [SidebarDragItem] = []
    var active: SidebarDragItem?
  }

  /// The selected rows, in the list's order: the picked rows that are listed,
  /// with the active tab's row unless it was taken out. None while no listed
  /// row is picked.
  static func selected(_ selection: TabSelection, activeRow: SidebarDragItem?, listed: [SidebarDragItem])
    -> [SidebarDragItem]
  {
    guard selection.picked.contains(where: listed.contains) else { return [] }
    return listed.filter { $0 == activeRow && !selection.leavesOutActive || selection.picked.contains($0) }
  }

  /// What a pinned row is named in a selection, as a drag names it.
  static func row(_ row: PinsLogic.PinnedRow) -> SidebarDragItem? {
    switch row {
    case .pin(let pin, _): .pin(pin.pinID)
    case .split(let split, _): split.pins.first.map { .pin($0.pinID) }
    case .folder(let folder, _): .folder(folder.folderID)
    }
  }

  /// The listed rows of a list of `pinned` rows and the Today rows of
  /// `today`, while the row of `highlighted` is the active tab's.
  static func listed(pinned: [PinsLogic.PinnedRow], today: [any ClairTab], highlighted: TabID) -> Listed {
    var listed = Listed()
    for pinnedRow in pinned {
      guard let row = row(pinnedRow) else { continue }
      listed.rows.append(row)
      guard highlighted != ClairTabIDNone else { continue }
      switch pinnedRow {
      case .pin(let pin, _) where pin.tabID == highlighted: listed.active = row
      case .split(let split, _) where PinsLogic.isSelected(split, highlighted: highlighted): listed.active = row
      default: break
      }
    }
    for tab in TabListLogic.rows(today) {
      listed.rows.append(.tab(tab.tabID))
      if tab.tabID == highlighted { listed.active = .tab(tab.tabID) }
    }
    return listed
  }

  /// The rows a drag of `selected` carries: a row listed under a selected
  /// folder moves with its folder, so it's left out. `under` gives the
  /// folders a row is listed under.
  static func dragged(_ selected: [SidebarDragItem], under: (SidebarDragItem) -> [FolderID]) -> [SidebarDragItem] {
    let folders = Set(
      selected.compactMap { row -> FolderID? in
        if case .folder(let folderID) = row { return folderID }
        return nil
      })
    return selected.filter { row in !under(row).contains(where: folders.contains) }
  }
}
