// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// The tab list's row the primary mouse button is down on, which draws a
/// little smaller (migrate-sidebar-to-appkit D8).
@MainActor
@Observable
final class TabListPress {
  var id: String?

  /// How much smaller a pressed row draws, about its centre: Arc's, about
  /// 1 pt each side of a row.
  static let scale: CGFloat = 0.99

  /// A row of the list, as a press sees it.
  enum RowKind: Equatable {
    /// A Today tab's row; its speaker shows while the tab plays or is muted.
    case todayTab(showsSpeaker: Bool)
    /// A pinned tab's row; navigated away from its pinned URL, its icon is
    /// the Back to Pinned URL button.
    case pinnedTab(navigated: Bool)
    /// A Today split's row, with a × on each chip.
    case todaySplit
    /// A pinned split's row, with − or × at its trailing end.
    case pinnedSplit
    /// A folder's row; while any of its tabs is open, Close This Folder (−)
    /// shows at its trailing end on hover.
    case folder(showsClose: Bool)
    /// The divider, `dividerHeight` tall, over "New Tab".
    case boundary(dividerHeight: CGFloat)
  }

  /// What a press selects.
  enum Selection: Equatable {
    case none
    /// The row's tab or pinned tab.
    case row
    /// A split's chip, by its index.
    case chip(Int)
  }

  struct Effect: Equatable {
    var shrinks = false
    var selects = Selection.none
    /// Whether moving the pointer with the button down lifts the row.
    var drags = false
  }

  /// What a press `point` from the top-leading corner of a row of `size`
  /// does (D8, D12). The row's pill is inset `Metrics.Row.inset` each side,
  /// and its content `indent` more on the leading side in a folder. The
  /// row's buttons, at the places their metrics give, take the press
  /// themselves; Control opens the row's menu, and a rename field takes its
  /// own clicks.
  static func effect(
    of kind: RowKind, at point: CGPoint, in size: CGSize, indent: CGFloat = 0, control: Bool = false,
    isRenaming: Bool = false
  ) -> Effect {
    guard !control, !isRenaming, point.x >= 0, point.x < size.width, point.y >= 0, point.y < size.height else {
      return Effect()
    }
    let pillMinX = Metrics.Row.inset + indent
    let pillMaxX = size.width - Metrics.Row.inset
    // The close, − or × button at the pill's trailing end.
    let trailingButton = point.x >= pillMaxX - Metrics.Row.closeTrailing - Metrics.Row.closeSize
    switch kind {
    case .todayTab(let showsSpeaker):
      if trailingButton { return Effect() }
      if showsSpeaker {
        let speakerMinX = pillMinX + Metrics.Row.horizontalPadding + Metrics.Row.iconSize + Metrics.Row.speakerLeading
        if point.x >= speakerMinX && point.x < speakerMinX + Metrics.Row.closeSize { return Effect() }
      }
      return Effect(shrinks: true, selects: .row, drags: true)
    case .pinnedTab(let navigated):
      if trailingButton { return Effect() }
      if navigated {
        // Arc's 38 pt button, from 10 pt before the icon (PinRow).
        let buttonMinX = pillMinX + Metrics.Row.horizontalPadding - Metrics.PinnedRow.backButtonLeading
        if point.x >= buttonMinX && point.x < buttonMinX + Metrics.PinnedRow.backButtonSize { return Effect() }
      }
      return Effect(shrinks: true, selects: .row, drags: true)
    case .todaySplit, .pinnedSplit:
      // The chips share the pill; each Today chip has its × at its trailing
      // end, a pinned split's button is the row's.
      let contentMinX = pillMinX + Metrics.Split.inset
      let contentMaxX = pillMaxX - Metrics.Split.inset
      let chipWidth = (contentMaxX - contentMinX - Metrics.Split.chipGap) / 2
      let chip = point.x < contentMinX + chipWidth + Metrics.Split.chipGap / 2 ? 0 : 1
      if kind == .pinnedSplit {
        if point.x >= contentMaxX - Metrics.Row.closeSize { return Effect() }
      } else {
        let chipMaxX = contentMinX + chipWidth * CGFloat(chip + 1) + Metrics.Split.chipGap * CGFloat(chip)
        if point.x >= chipMaxX - 1 - Metrics.Row.closeSize && point.x < chipMaxX { return Effect() }
      }
      return Effect(shrinks: true, selects: .chip(chip), drags: true)
    case .folder(let showsClose):
      // A folder opens or closes on release, and keeps its size, as in Arc;
      // it's dragged from anywhere but its − button.
      return showsClose && trailingButton ? Effect() : Effect(drags: true)
    case .boundary(let dividerHeight):
      // "New Tab" shrinks, and opens the command bar on release.
      return point.y >= dividerHeight ? Effect(shrinks: true) : Effect()
    }
  }
}

/// A split a dragged tab would make with a row, which the row previews
/// (migrate-sidebar-to-appkit D9).
@MainActor
@Observable
final class TabListDropState {
  struct Split: Equatable {
    /// The target row's ID.
    var id: String
    /// The side the dragged tab would take.
    var side: SplitSide
  }

  var split: Split?
}
