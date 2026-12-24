// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// One row of the tab list, as `TabListChange` compares them
/// (migrate-sidebar-to-appkit D3).
struct TabListRow: Equatable {
  enum Kind: Equatable {
    /// A pinned tab or pinned split.
    case pinned
    /// A folder's row.
    case folder(String, isOpen: Bool)
    /// The divider and "New Tab".
    case boundary
    /// A Today tab or Today split.
    case today
  }

  let id: String
  let kind: Kind
  /// The folders it's listed under, outermost first (nest-tab-folders D7).
  var under: [String] = []

  /// Whether it's a tab's or a split's row, not a folder's or the boundary.
  var isTab: Bool {
    switch kind {
    case .pinned, .today: true
    case .folder, .boundary: false
    }
  }

  /// Whether it's a row of the pinned section.
  var isPinned: Bool {
    switch kind {
    case .pinned, .folder: true
    case .boundary, .today: false
    }
  }
}

/// The difference between the tab list's rows before and after an update,
/// and how the table shows it (migrate-sidebar-to-appkit D3): a slide for a
/// folder opening or closing and for the pinned section collapsing or
/// expanding, a fade for tabs that come or go, at once for everything else.
struct TabListChange: Equatable {
  enum Style: Equatable {
    /// The rows that go slide up under the row above them, and the rows that
    /// come slide down from under it, the rows below following.
    case slide(opening: Bool)
    /// The rows that come fade in where they go, and the rows that go fade
    /// out where they were, the rows below sliding to make room or close the
    /// gap, as Arc does when a tab opens or closes.
    case fade(opening: Bool)
    case atOnce

    /// How long a slide lasts, or nil for what doesn't slide.
    var slideDuration: TimeInterval? {
      if case .slide(let opening) = self {
        return opening ? TabListChange.openingDuration : TabListChange.closingDuration
      }
      return nil
    }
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

  /// Arc's lengths, as recorded at 60 fps (docs/reference/arc-folders.md):
  /// about 200 ms opening and 250 ms closing, ease-out.
  static let openingDuration: TimeInterval = 0.2
  static let closingDuration: TimeInterval = 0.22
  /// Arc's length for a tab's row coming or going, as recorded at 60 fps:
  /// about 100 ms, ease-out.
  static let fadeDuration: TimeInterval = 0.1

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
    let toggled = toggledFolders(old.rows, new.rows)
    if old.pinsCollapsed != new.pinsCollapsed {
      slides = \.isPinned
    } else {
      slides = { row in row.under.contains(where: toggled.contains) }
    }
    if removed.allSatisfy(slides) && inserted.allSatisfy(slides) {
      change.style = .slide(opening: !inserted.isEmpty)
    } else if old.pinsCollapsed == new.pinsCollapsed, toggled.isEmpty, removed.isEmpty || inserted.isEmpty,
      (removed + inserted).allSatisfy(\.isTab)
    {
      // Tabs that only open or only close, nothing else changing with them.
      change.style = .fade(opening: !inserted.isEmpty)
    }
    return change
  }

  // MARK: The slide (animate-folder-open-and-close D1)

  /// How the rows of a list move in a slide: of the new list for rows that
  /// come, of the old one for rows that go. The rows that come or go form
  /// runs of neighbours. Each run moves as one with the first row after it
  /// that stays, and is hidden above the lower edge of the row before it that
  /// stays, so a folder's tabs come from under its row as a block. The time
  /// is the same for any number of rows, so a long run moves faster, as in
  /// Arc.
  struct Slide: Equatable {
    /// Neighbouring rows that come or go together.
    struct Run: Equatable {
      var rows: Range<Int>
      /// The rows' heights together, which is how far the run moves under
      /// its edge.
      var height: CGFloat
      /// How far its edge, the lower edge of the staying row before it,
      /// moves: the heights of the runs above it.
      var edgeDistance: CGFloat
    }

    /// For each row of the list, how far above its place among all the rows
    /// it is while none of the runs show.
    var distances: [CGFloat] = []
    var runs: [Run] = []
  }

  /// The slide of a list whose rows are `heights` tall, the rows at `moving`
  /// coming or going.
  static func slide(moving: IndexSet, heights: [CGFloat]) -> Slide {
    var slide = Slide()
    var above: CGFloat = 0
    var index = 0
    while index < heights.count {
      guard moving.contains(index) else {
        slide.distances.append(above)
        index += 1
        continue
      }
      var end = index
      while end < heights.count, moving.contains(end) { end += 1 }
      let height = heights[index..<end].reduce(0, +)
      slide.runs.append(Slide.Run(rows: index..<end, height: height, edgeDistance: above))
      above += height
      slide.distances.append(contentsOf: Array(repeating: above, count: end - index))
      index = end
    }
    return slide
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
