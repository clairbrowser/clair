// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// Where a row or tile dragged over the tab list would land, from the row
/// under the pointer and how far down it the pointer is, with Arc's zones
/// (migrate-sidebar-to-appkit D6, D9).
enum TabListDropPlace: Equatable {
  /// Between rows: above row `gap`, or after the last row when it's the
  /// row count.
  case gap(Int)
  /// In the folder of row `row`, which lists nothing, as its first item, with
  /// the band.
  case intoFolder(row: Int)
  /// Nowhere, with neither band nor line: the middle of the row of a folder
  /// the dragged folder doesn't fit in, as in Arc (nest-tab-folders D6).
  case nowhere
  /// A split of the dragged tab and row `row`'s, the dragged tab on `side`.
  case split(row: Int, side: SplitSide)

  /// A row of the list, as the drop sees it.
  struct Row: Equatable {
    enum Kind: Equatable {
      /// Whether rows are listed under it, and how deep it is, 1 at the top
      /// level.
      case folder(listsItems: Bool, depth: Int = 1)
      case todayTab
      case pinnedTab
      /// A Today or pinned split's row.
      case split
      /// The divider and "New Tab".
      case boundary
    }

    var kind: Kind
  }

  /// What's dragged.
  enum Dragged: Equatable {
    case todayTab(inSplit: Bool)
    case pinnedTab(inSplit: Bool)
    case favorite(inSplit: Bool)
    /// A folder `height` folders deep, counting itself.
    case folder(height: Int)
    /// Several rows selected together, the rows at `rows` of the list
    /// (add-sidebar-multi-select D5). `folderHeight` is how deep the tallest
    /// folder among them is, counting itself, or 0 without a folder.
    case several(folderHeight: Int, rows: Set<Int>)
  }

  /// The share of a row's height, from its top or bottom edge, that's the
  /// place above or below it when its middle takes the drop. Arc's, measured
  /// on its 41 pt rows: about 10 pt.
  static let edge: CGFloat = 0.25

  /// The place for a drag over row `row` (nil for none, below the last row),
  /// `fraction` of the way down it, on the leading half of the sidebar or
  /// not. `draggedRow` is the dragged row's own index, nil when it comes
  /// from the favorites.
  static func place(
    rows: [Row], over row: Int?, fraction: CGFloat, leading: Bool, dragged: Dragged, draggedRow: Int?
  ) -> TabListDropPlace {
    // Rows selected with a folder go only where the folder can: nowhere
    // below the divider (tab-selection spec, "A selection with a folder").
    var staysPinned = false
    if case .several(let folderHeight, _) = dragged { staysPinned = folderHeight > 0 }
    let pinnedEnd = rows.firstIndex { $0.kind == .boundary } ?? rows.count
    guard let row, rows.indices.contains(row) else { return staysPinned ? .nowhere : .gap(rows.count) }
    let halves: TabListDropPlace = fraction < 0.5 ? .gap(row) : .gap(row + 1)
    if staysPinned, case .gap(let gap) = halves, gap > pinnedEnd { return .nowhere }
    let middle = fraction >= edge && fraction <= 1 - edge
    switch rows[row].kind {
    case .folder(let listsItems, let depth):
      // The row of a folder that lists something has no middle.
      guard middle, !listsItems else { return halves }
      switch dragged {
      case .folder(let height) where row == draggedRow || depth + height > ClairMaxFolderDepth:
        return .nowhere
      // Not in a selected folder, nor deeper than folders nest.
      case .several(let height, let selected) where selected.contains(row) || (height > 0 && depth + height > ClairMaxFolderDepth):
        return .nowhere
      default:
        return .intoFolder(row: row)
      }
    case .todayTab, .pinnedTab:
      guard middle, row != draggedRow, splits(dragged, onto: rows[row]) else { return halves }
      return .split(row: row, side: leading ? .leading : .trailing)
    case .split, .boundary:
      return halves
    }
  }

  /// Whether a drop on `target`'s middle makes a split (D9): a Today tab on
  /// a Today tab or a pinned tab, a pinned tab or favorite on a Today tab,
  /// as Split with Tab › makes them, with neither page already in a split.
  /// A split's own row takes no such drop, and several rows make none
  /// (tab-selection spec, "A selection makes no split").
  static func splits(_ dragged: Dragged, onto target: Row) -> Bool {
    switch (dragged, target.kind) {
    case (.todayTab(false), .todayTab), (.todayTab(false), .pinnedTab): return true
    case (.pinnedTab(false), .todayTab), (.favorite(false), .todayTab): return true
    default: return false
    }
  }

  /// The row whose content the line at `gap` starts as far in as: the row
  /// above, or the one below where the folder above lists it
  /// (nest-tab-folders D6). Nil above the first row.
  static func lineRow(at gap: Int, in rows: [Row]) -> Int? {
    guard gap > 0, rows.indices.contains(gap - 1) else { return nil }
    if case .folder(listsItems: true, _) = rows[gap - 1].kind, rows.indices.contains(gap) { return gap }
    return gap - 1
  }

  /// Whether the place shows the insertion line: between rows.
  var showsLine: Bool {
    if case .gap = self { return true }
    return false
  }
}
