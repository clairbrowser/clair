// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// A row the tab list scrolls into view by itself: the one of the tab that
/// becomes active or of one opened behind it, by as little as shows it whole,
/// and a folder's that is being named, to the middle.
struct TabListReveal: Equatable {
  enum Place: Equatable {
    /// At the edge it was past.
    case nearest
    case middle

    /// How long the scroll takes.
    var duration: TimeInterval { self == .nearest ? TabListChange.fadeDuration : 0.25 }
  }

  /// The row's ID.
  let row: String
  let place: Place

  /// What the list may scroll to.
  struct Subjects: Equatable {
    /// A tab, and its row's ID while it's listed.
    struct Tab: Equatable {
      var id = ClairTabIDNone
      var row: String?
    }

    /// The tab whose row is the active one.
    var active = Tab()
    /// The tab the window opened last, active or not.
    var opened = Tab()
    /// The row of a folder whose name is a field.
    var namedFolder: String?
  }

  /// What the list scrolls to once `old`, or nothing for a list that has just
  /// come, has become `new`. The active tab's row only as the tab becomes
  /// active or its row comes: one that moves, as it's pinned, takes the list
  /// nowhere.
  static func next(from old: Subjects?, to new: Subjects) -> TabListReveal? {
    if let row = new.namedFolder, row != old?.namedFolder { return TabListReveal(row: row, place: .middle) }
    if let row = new.active.row, new.active.id != old?.active.id || old?.active.row == nil {
      return TabListReveal(row: row, place: .nearest)
    }
    if let old, let row = new.opened.row, new.opened.id != old.opened.id {
      return TabListReveal(row: row, place: .nearest)
    }
    return nil
  }

  /// Where a list that shows `visible` of `contentHeight` scrolls its top to
  /// for the row across `row`, or nil when the row shows whole already.
  static func top(
    showing row: ClosedRange<CGFloat>, at place: Place, visible: ClosedRange<CGFloat>, contentHeight: CGFloat
  ) -> CGFloat? {
    let height = visible.upperBound - visible.lowerBound
    guard row.lowerBound < visible.lowerBound || row.upperBound > visible.upperBound else { return nil }
    let top =
      switch place {
      case .middle: (row.lowerBound + row.upperBound - height) / 2
      // Its top wins in a list shorter than the row.
      case .nearest: row.lowerBound < visible.lowerBound ? row.lowerBound : min(row.lowerBound, row.upperBound - height)
      }
    let clamped = min(max(0, top), max(0, contentHeight - height))
    return abs(clamped - visible.lowerBound) > 0.5 ? clamped : nil
  }
}
