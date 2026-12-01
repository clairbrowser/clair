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
  /// In the closed folder of row `row`, as its first tab, with the band.
  case intoFolder(row: Int)
  /// A split of the dragged tab and row `row`'s, the dragged tab on `side`.
  case split(row: Int, side: SplitSide)

  /// A row of the list, as the drop sees it.
  struct Row: Equatable {
    enum Kind: Equatable {
      case folder(isOpen: Bool)
      case todayTab
      case pinnedTab
      /// A Today or pinned split's row.
      case split
      /// The divider and "New Tab".
      case boundary
    }

    var kind: Kind
    /// Whether its page is one of a split's, shown as a Today split's row.
    var inSplit = false
  }

  /// What's dragged.
  enum Dragged: Equatable {
    case todayTab(inSplit: Bool)
    case pinnedTab(inSplit: Bool)
    case favorite(inSplit: Bool)
    case folder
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
    guard let row, rows.indices.contains(row) else { return .gap(rows.count) }
    let halves: TabListDropPlace = fraction < 0.5 ? .gap(row) : .gap(row + 1)
    let middle = fraction >= edge && fraction <= 1 - edge
    switch rows[row].kind {
    case .folder(let isOpen):
      // A folder holds no folders; an open folder's row has no middle.
      guard !isOpen, dragged != .folder else { return halves }
      return middle ? .intoFolder(row: row) : halves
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
  static func splits(_ dragged: Dragged, onto target: Row) -> Bool {
    guard !target.inSplit else { return false }
    switch (dragged, target.kind) {
    case (.todayTab(false), .todayTab), (.todayTab(false), .pinnedTab): return true
    case (.pinnedTab(false), .todayTab), (.favorite(false), .todayTab): return true
    default: return false
    }
  }

  /// Whether the place shows the insertion line: between rows.
  var showsLine: Bool {
    if case .gap = self { return true }
    return false
  }
}
