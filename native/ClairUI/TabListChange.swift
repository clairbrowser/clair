// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// One row of the tab list, as `TabListChange` compares them
/// (migrate-sidebar-to-appkit D3).
struct TabListRow: Equatable {
  enum Kind: Equatable {
    /// A pinned tab or pinned split at the top of the pinned section.
    case pinned
    /// A pinned tab or pinned split listed under a folder.
    case inFolder(String)
    /// A folder's row.
    case folder(String, isOpen: Bool)
    /// The divider and "New Tab".
    case boundary
    /// A Today tab or Today split.
    case today
  }

  let id: String
  let kind: Kind

  /// Whether it's a row of the pinned section.
  var isPinned: Bool {
    switch kind {
    case .pinned, .inFolder, .folder: true
    case .boundary, .today: false
    }
  }
}

/// The difference between the tab list's rows before and after an update,
/// and how the table shows it (migrate-sidebar-to-appkit D3): a slide for a
/// folder opening or closing and for the pinned section collapsing or
/// expanding, at once for everything else.
struct TabListChange: Equatable {
  enum Style: Equatable {
    /// The rows that go slide up under the row above them, and the rows that
    /// come slide down from under it, the rows below following.
    case slide(opening: Bool)
    case atOnce
  }

  /// The list as the table shows it.
  struct State: Equatable {
    /// The Space the list belongs to.
    var space: String?
    var rows: [TabListRow]
    /// Whether the Space's pinned section is collapsed.
    var pinsCollapsed = false
  }

  /// Indexes of the rows that go, in the old list.
  var removals = IndexSet()
  /// Indexes of the rows that come, in the new list. A row that moves goes
  /// and comes.
  var insertions = IndexSet()
  var style = Style.atOnce

  var isEmpty: Bool { removals.isEmpty && insertions.isEmpty }

  /// Arc's lengths, as recorded at 60 fps (arc-reference/README.md): about
  /// 200 ms opening and 250 ms closing, ease-out.
  static let openingDuration: TimeInterval = 0.2
  static let closingDuration: TimeInterval = 0.22

  /// The change from `old` to `new`; `animates` is false with Reduce Motion,
  /// out of a window, and for the page sliding out between Spaces.
  static func between(_ old: State, _ new: State, animates: Bool) -> TabListChange {
    let oldIDs = old.rows.map(\.id)
    let newIDs = new.rows.map(\.id)
    var change = TabListChange()
    for step in newIDs.difference(from: oldIDs) {
      switch step {
      case .remove(let offset, _, _): change.removals.insert(offset)
      case .insert(let offset, _, _): change.insertions.insert(offset)
      }
    }
    guard !change.isEmpty, animates, !old.rows.isEmpty, old.space == new.space else { return change }
    let removed = change.removals.map { old.rows[$0] }
    let inserted = change.insertions.map { new.rows[$0] }
    // A row that goes and comes back moved, which slides nothing.
    let removedIDs = Set(removed.map(\.id))
    guard !inserted.contains(where: { removedIDs.contains($0.id) }) else { return change }
    let slides: (TabListRow) -> Bool
    if old.pinsCollapsed != new.pinsCollapsed {
      slides = \.isPinned
    } else {
      let toggled = toggledFolders(old.rows, new.rows)
      slides = { row in
        if case .inFolder(let folderID) = row.kind { return toggled.contains(folderID) }
        return false
      }
    }
    if removed.allSatisfy(slides) && inserted.allSatisfy(slides) {
      change.style = .slide(opening: !inserted.isEmpty)
    }
    return change
  }

  /// The folders listed before and after whose open state changed.
  private static func toggledFolders(_ old: [TabListRow], _ new: [TabListRow]) -> Set<String> {
    var before: [String: Bool] = [:]
    for row in old {
      if case .folder(let folderID, let isOpen) = row.kind { before[folderID] = isOpen }
    }
    var toggled = Set<String>()
    for row in new {
      if case .folder(let folderID, let isOpen) = row.kind, let was = before[folderID], was != isOpen {
        toggled.insert(folderID)
      }
    }
    return toggled
  }
}
