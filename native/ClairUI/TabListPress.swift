// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// What a press of the primary mouse button on a row of the tab list does,
/// and to the rows selected with Cmd+click and Shift+click. The table takes
/// the press.
enum TabListPress {
  /// How much smaller a pressed row draws, about its centre: about 1 pt each
  /// side.
  static let rowScale: CGFloat = 0.992
  /// A pressed favorite's tile, the same way.
  static let scale: CGFloat = 0.99
  /// How a pressed row or tile goes to that size and back, a little past it
  /// each way.
  static let spring = SpringCurve(response: 0.2, dampingRatio: 0.5)
  /// A row whose − closes its page and keeps the row jumps to this size, and
  /// comes back without a bounce.
  static let kickScale: CGFloat = 0.9
  static let kickSpring = SpringCurve(response: 0.576, dampingRatio: 1)

  /// A row of the list, as a press sees it.
  enum RowKind: Equatable {
    /// A Today tab's row; its speaker shows while the tab plays or is muted,
    /// 14 pt further in while it records. With a Peek, its × is before the
    /// Peek's badge, which is the row's to press.
    case todayTab(showsSpeaker: Bool, isRecording: Bool = false, hasPeek: Bool = false)
    /// A pinned tab's row; navigated away from its pinned URL, its icon is
    /// the Back to Pinned URL button, which moves in with the icon while it
    /// records. Its speaker shows as a Today tab's, after the "/" while
    /// navigated away, and its button as a Today tab's with a Peek.
    case pinnedTab(navigated: Bool, showsSpeaker: Bool = false, isRecording: Bool = false, hasPeek: Bool = false)
    /// A Today split's row: with a × on each chip while it's selected
    /// (`closesChips`), and otherwise one × at its trailing end.
    case todaySplit(closesChips: Bool)
    /// A pinned split's row, with − or × at its trailing end.
    case pinnedSplit
    /// A named split's row, Today's or pinned, one row with its button at
    /// its trailing end (split-view spec, "The named split's row").
    case namedSplit
    /// A folder's row; while it's closed and lists a tab, Close This Folder
    /// (−) shows at its trailing end on hover.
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

  /// What a press does to the rows selected with others.
  enum Picks: Equatable {
    /// Nothing: a row's button, "New Tab", a rename field, a Control-click.
    case keeps
    /// Command: adds the row, or takes it out.
    case toggles
    /// Shift: selects from the anchor to the row.
    case extends
    /// A row outside the selection: the selection ends on the press.
    case endsOnPress
    /// A row selected with others: nothing while the button is down, so the
    /// press can drag them all. Released without a drag, the selection ends
    /// and the press does then what `selects` says and the row's click.
    case endsOnRelease
  }

  struct Effect: Equatable {
    var shrinks = false
    /// What the press makes active: on the press, or on release where
    /// `picks` is `.endsOnRelease`.
    var selects = Selection.none
    /// Whether moving the pointer with the button down lifts the row.
    var drags = false
    var picks = Picks.keeps
  }

  /// What a press `point` from the top-leading corner of a row of `size`
  /// does. The row's pill is inset `Metrics.Row.inset` each side, and its
  /// content `indent` more on the leading side in a folder. The row's
  /// buttons, at the places their metrics give, take the press themselves;
  /// Control opens the row's menu, and a rename field takes its own clicks.
  ///
  /// With `command` or `shift` held, a row that can be selected is picked
  /// and nothing else: its tab stays as it is, and a folder stays open or
  /// closed. A press on a row selected with others
  /// (`isSelectedWithOthers`) waits for the release. Any other press on a
  /// row ends the selection first. A double-click's second press
  /// (`clickCount`) shrinks no tab or split.
  static func effect(
    of kind: RowKind, at point: CGPoint, in size: CGSize, indent: CGFloat = 0, clickCount: Int = 1,
    control: Bool = false, command: Bool = false, shift: Bool = false, isSelectedWithOthers: Bool = false,
    isRenaming: Bool = false
  ) -> Effect {
    var effect = plainEffect(of: kind, at: point, in: size, indent: indent, control: control, isRenaming: isRenaming)
    // What takes the press itself, and "New Tab", are as ever, whatever is
    // held.
    guard effect.drags else { return effect }
    if command || shift {
      return Effect(picks: command ? .toggles : .extends)
    }
    if clickCount > 1 { effect.shrinks = false }
    effect.picks = isSelectedWithOthers ? .endsOnRelease : .endsOnPress
    return effect
  }

  /// What a press does to the row itself.
  private static func plainEffect(
    of kind: RowKind, at point: CGPoint, in size: CGSize, indent: CGFloat, control: Bool, isRenaming: Bool
  ) -> Effect {
    guard !control, !isRenaming, point.x >= 0, point.x < size.width, point.y >= 0, point.y < size.height else {
      return Effect()
    }
    let pillMinX = Metrics.Row.inset + indent
    let pillMaxX = size.width - Metrics.Row.inset
    // The close, − or × button at the pill's trailing end, or before a Peek's
    // badge. In a pill with no room for both, the icon moves over the button's
    // end, and takes the press there.
    let (isIndented, hasPeek) =
      switch kind {
      case .todayTab(_, let isRecording, let hasPeek), .pinnedTab(_, _, let isRecording, let hasPeek):
        (isRecording, hasPeek)
      default: (false, false)
      }
    let place = Metrics.Row.button(
      inPill: pillMaxX - pillMinX, iconEnd: Metrics.Row.iconStart(isRecording: isIndented) + Metrics.Row.iconSize,
      hasPeek: hasPeek)
    let buttonMinX = pillMaxX - place.trailing - place.size
    // The rest of the pill after the button is the button's, but for a badge.
    let buttonMaxX = place.trailing == Metrics.Row.closeTrailing ? size.width : buttonMinX + place.size
    let iconMinX = { (isRecording: Bool) in
      min(
        pillMinX + Metrics.Row.iconStart(isRecording: isRecording),
        buttonMinX + Metrics.Row.iconOverButton - Metrics.Row.iconSize)
    }
    let trailingButton = { (isRecording: Bool) in
      point.x >= max(buttonMinX, iconMinX(isRecording) + Metrics.Row.iconSize) && point.x < buttonMaxX
    }
    // The speaker, where the pill has room for it before the button.
    let speaker = { (isRecording: Bool, gap: CGFloat) -> Bool in
      let minX = pillMinX + Metrics.Row.iconStart(isRecording: isRecording) + Metrics.Row.iconSize + gap
      let maxX = minX + Metrics.Row.closeSize
      return maxX <= buttonMinX && point.x >= minX && point.x < maxX
    }
    switch kind {
    case .todayTab(let showsSpeaker, let isRecording, _):
      if trailingButton(isRecording) { return Effect() }
      if showsSpeaker && speaker(isRecording, Metrics.Row.speakerLeading) { return Effect() }
      return Effect(shrinks: true, selects: .row, drags: true)
    case .namedSplit:
      return trailingButton(false) ? Effect() : Effect(shrinks: true, selects: .row, drags: true)
    case .pinnedTab(let navigated, let showsSpeaker, let isRecording, _):
      if trailingButton(isRecording) { return Effect() }
      let speakerGap = navigated ? Metrics.PinnedRow.slashWidth : Metrics.Row.speakerLeading
      if showsSpeaker && speaker(isRecording, speakerGap) { return Effect() }
      if navigated {
        // Arc's 38 pt button, from 10 pt before the icon (PinCell), or
        // while it records, from the dot's end.
        let button = Metrics.PinnedRow.backButton(isRecording: isRecording)
        let backMinX = iconMinX(isRecording) - button.leading
        if point.x >= backMinX && point.x < backMinX + button.size { return Effect() }
      }
      return Effect(shrinks: true, selects: .row, drags: true)
    case .todaySplit, .pinnedSplit:
      // The chips share the pill; each chip of a selected Today split has its
      // × at its trailing end, and any other split's button is the row's.
      let contentMinX = pillMinX + Metrics.Split.inset
      let contentMaxX = pillMaxX - Metrics.Split.inset
      let chipWidth = (contentMaxX - contentMinX - Metrics.Split.chipGap) / 2
      let chip = point.x < contentMinX + chipWidth + Metrics.Split.chipGap / 2 ? 0 : 1
      if kind != .todaySplit(closesChips: true) {
        if point.x >= contentMaxX - Metrics.Row.closeSize { return Effect() }
      } else {
        let chipMaxX = contentMinX + chipWidth * CGFloat(chip + 1) + Metrics.Split.chipGap * CGFloat(chip)
        if point.x >= chipMaxX - 1 - Metrics.Row.closeSize && point.x < chipMaxX { return Effect() }
      }
      return Effect(shrinks: true, selects: .chip(chip), drags: true)
    case .folder(let showsClose):
      // A folder opens or closes on release, and keeps its size, as in Arc;
      // it's dragged from anywhere but its − button.
      return showsClose && trailingButton(false) ? Effect() : Effect(drags: true)
    case .boundary(let dividerHeight):
      // "New Tab" shrinks, and opens the command bar on release.
      return point.y >= dividerHeight ? Effect(shrinks: true) : Effect()
    }
  }
}
