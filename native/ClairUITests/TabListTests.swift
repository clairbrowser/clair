// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// The tab list's row changes and how the table shows them.
struct TabListChangeTests {
  private func pin(_ id: String, in folders: String...) -> TabListRow {
    TabListRow(id: "pin-\(id)", kind: .pinned, under: folders)
  }

  private func folder(_ id: String, open: Bool, in folders: String...) -> TabListRow {
    TabListRow(id: "folder-\(id)", kind: .folder(id, isOpen: open), under: folders)
  }

  private let boundary = TabListRow(id: "boundary", kind: .boundary)

  private func today(_ id: Int) -> TabListRow {
    TabListRow(id: "tab-\(id)", kind: .today)
  }

  private func state(_ rows: [TabListRow], collapsed: Bool = false, space: String = "s1") -> TabListChange.State {
    TabListChange.State(space: space, rows: rows, pinsCollapsed: collapsed)
  }

  /// What the folders in a folder list slides with it.
  @Test func anOuterFolderSlidesEverythingUnderIt() {
    // "Docs" holds the open "Drafts" with "Plan", the closed "Notes", which
    // lists "Memo", and "Spec".
    func docs(open: Bool, listing: [TabListRow]) -> TabListChange.State {
      state(
        [folder("docs", open: open)]
          + (open
            ? [
              folder("drafts", open: true, in: "docs"), pin("plan", in: "docs", "drafts"),
              folder("notes", open: false, in: "docs"), pin("memo", in: "docs", "notes"), pin("spec", in: "docs"),
            ] : listing) + [boundary, today(1)])
    }
    let open = docs(open: true, listing: [])
    let empty = docs(open: false, listing: [])
    let closing = TabListChange.between(open, empty, animates: true)
    #expect(closing.removals == IndexSet(1...5))
    #expect(closing.style == .slide(opening: false))
    let opening = TabListChange.between(empty, open, animates: true)
    #expect(opening.insertions == IndexSet(1...5))
    #expect(opening.style == .slide(opening: true))
    // A tab it still lists keeps its row, now under "Docs" alone.
    let listing = docs(open: false, listing: [pin("plan", in: "docs")])
    let kept = TabListChange.between(open, listing, animates: true)
    #expect(kept.removals == IndexSet([1, 3, 4, 5]))
    #expect(kept.insertions.isEmpty)
    #expect(kept.style == .slide(opening: false))
    let back = TabListChange.between(listing, open, animates: true)
    #expect(back.insertions == IndexSet([1, 3, 4, 5]))
    #expect(back.style == .slide(opening: true))
    #expect(back.style.slideDuration == TabListChange.openingDuration)
    #expect(TabListChange.Style.atOnce.slideDuration == nil)
  }

  @Test func theSectionCollapsesAroundTheSelectedTab() {
    // The selected tab stays, out of its folder; every other pinned row goes.
    let expanded = state([pin("a"), folder("f", open: true), pin("b", in: "f"), pin("c"), boundary, today(1)])
    let collapsed = state([TabListRow(id: "pin-b", kind: .pinned), boundary, today(1)], collapsed: true)
    let change = TabListChange.between(expanded, collapsed, animates: true)
    #expect(change.removals == IndexSet([0, 1, 3]))
    #expect(change.insertions.isEmpty)
    #expect(change.style == .slide(opening: false))
    let back = TabListChange.between(collapsed, expanded, animates: true)
    #expect(back.insertions == IndexSet([0, 1, 3]))
    #expect(back.style == .slide(opening: true))
  }

  @Test func aTabAddedWithAToggleChangesAtOnce() {
    let closed = state([folder("f", open: false), boundary, today(1)])
    let open = state([folder("f", open: true), pin("b", in: "f"), boundary, today(1), today(2)])
    let change = TabListChange.between(closed, open, animates: true)
    #expect(change.insertions == IndexSet([1, 4]))
    #expect(change.style == .atOnce)
  }

  @Test func aTabOpeningFadesIn() {
    let two = state([pin("a"), boundary, today(1), today(2)])
    let opened = TabListChange.between(
      two, state([pin("a"), boundary, today(3), today(1), today(2)]), animates: true)
    #expect(opened.insertions == IndexSet([2]))
    #expect(opened.style == .fade(opening: true))
    let pinned = TabListChange.between(
      two, state([pin("a"), pin("b"), boundary, today(1), today(2)]), animates: true)
    #expect(pinned.style == .fade(opening: true))
  }

  @Test func aTabClosingFadesOut() {
    let three = state([folder("f", open: true), pin("b", in: "f"), boundary, today(1), today(2), today(3)])
    let closing = TabListChange.between(
      three, state([folder("f", open: true), pin("b", in: "f"), boundary, today(1), today(3)]), animates: true)
    #expect(closing.removals == IndexSet([4]))
    #expect(closing.style == .fade(opening: false))
    let cleared = TabListChange.between(
      three, state([folder("f", open: true), pin("b", in: "f"), boundary]), animates: true)
    #expect(cleared.removals == IndexSet([3, 4, 5]))
    #expect(cleared.style == .fade(opening: false))
  }

  @Test func aTabReduceMotionOrAnotherSpaceIsAtOnce() {
    let one = state([boundary, today(1)])
    let two = state([boundary, today(2), today(1)])
    #expect(TabListChange.between(one, two, animates: false).style == .atOnce)
    let elsewhere = state([boundary, today(2), today(1)], space: "s2")
    #expect(TabListChange.between(one, elsewhere, animates: true).style == .atOnce)
    #expect(TabListChange.between(two, one, animates: true).style == .fade(opening: false))
  }

  @Test func otherChangesAreAtOnce() {
    // A reorder, a tab replaced by another (as tabs joining a split), a
    // folder coming, and the first rows of a new list.
    let three = state([boundary, today(1), today(2), today(3)])
    let moved = TabListChange.between(three, state([boundary, today(3), today(1), today(2)]), animates: true)
    #expect(!moved.isEmpty)
    #expect(moved.style == .atOnce)
    let replaced = TabListChange.between(three, state([boundary, today(4), today(3)]), animates: true)
    #expect(replaced.style == .atOnce)
    let folderAdded = TabListChange.between(
      three, state([folder("f", open: false), boundary, today(1), today(2), today(3)]), animates: true)
    #expect(folderAdded.style == .atOnce)
    #expect(TabListChange.between(state([]), three, animates: true).style == .atOnce)
    #expect(TabListChange.between(three, three, animates: true).isEmpty)
  }

  // MARK: The slide

  typealias Run = TabListChange.Slide.Run

  /// A folder's rows are one run: as far up as they're tall together, with
  /// the rows below them, from under the folder's row, which stays.
  @Test func aFoldersRowsSlideAsOneBlock() {
    let slide = TabListChange.slide(moving: IndexSet(1...3), heights: [41, 41, 41, 41, 58, 41])
    #expect(slide.distances == [0, 123, 123, 123, 123, 123])
    #expect(slide.runs == [Run(rows: 1..<4, height: 123, edgeDistance: 0)])
  }

  /// A row that stays among them, as the tab a closed folder lists, splits
  /// them: what's below it comes from under it, and it moves with what's
  /// above. First or last, it leaves one run.
  @Test func aRowThatStaysSplitsTheRuns() {
    let heights: [CGFloat] = [41, 41, 41, 41, 41, 58]
    let middle = TabListChange.slide(moving: IndexSet([1, 2, 4]), heights: heights)
    #expect(middle.distances == [0, 82, 82, 82, 123, 123])
    #expect(
      middle.runs == [
        Run(rows: 1..<3, height: 82, edgeDistance: 0), Run(rows: 4..<5, height: 41, edgeDistance: 82),
      ])
    let first = TabListChange.slide(moving: IndexSet(2...4), heights: heights)
    #expect(first.distances == [0, 0, 123, 123, 123, 123])
    #expect(first.runs == [Run(rows: 2..<5, height: 123, edgeDistance: 0)])
    let last = TabListChange.slide(moving: IndexSet(1...3), heights: heights)
    #expect(last.distances == [0, 123, 123, 123, 123, 123])
  }

  /// The pinned section's first rows have no row above them to come from
  /// under, and nothing moves in a list where nothing comes or goes.
  @Test func theFirstRowsComeFromTheListsTop() {
    let collapsed = TabListChange.slide(moving: IndexSet([0, 1, 3]), heights: [41, 41, 41, 41, 58])
    #expect(collapsed.distances == [82, 82, 82, 123, 123])
    #expect(collapsed.runs.map(\.edgeDistance) == [0, 82])
    let still = TabListChange.slide(moving: IndexSet(), heights: [41, 58])
    #expect(still.distances == [0, 0])
    #expect(still.runs.isEmpty)
  }

  /// Thirty rows go thirty rows' way in the time two take, as in Arc.
  @Test func manyRowsGoFurtherInTheSameTime() {
    let slide = TabListChange.slide(moving: IndexSet(1...30), heights: Array(repeating: 41, count: 32))
    #expect(slide.distances[31] == 1230)
    #expect(slide.runs.first?.height == 1230)
    #expect(TabListChange.Style.slide(opening: true).slideDuration == TabListChange.openingDuration)
  }
}

/// Where a drag over the list lands.
struct TabListDropPlaceTests {
  typealias Row = TabListDropPlace.Row
  private let today = TabListDropPlace.Dragged.todayTab(inSplit: false)

  private func place(
    _ rows: [Row], over row: Int?, _ fraction: CGFloat, leading: Bool = false,
    dragged: TabListDropPlace.Dragged = .todayTab(inSplit: false), from draggedRow: Int? = nil
  ) -> TabListDropPlace {
    TabListDropPlace.place(
      rows: rows, over: row, fraction: fraction, leading: leading, dragged: dragged, draggedRow: draggedRow)
  }

  /// Open or closed, listing rows or none.
  @Test(arguments: [true, false])
  func theMiddleOfAFolderTakesTheDrop(listsItems: Bool) {
    let rows = [Row(kind: .pinnedTab), Row(kind: .folder(listsItems: listsItems)), Row(kind: .boundary)]
    #expect(place(rows, over: 1, 0.1) == .gap(1))
    #expect(place(rows, over: 1, 0.24) == .gap(1))
    #expect(place(rows, over: 1, 0.25) == .intoFolder(row: 1))
    #expect(place(rows, over: 1, 0.5) == .intoFolder(row: 1))
    #expect(place(rows, over: 1, 0.75) == .intoFolder(row: 1))
    #expect(place(rows, over: 1, 0.8) == .gap(2))
  }

  @Test func aSplitsRowHasHalves() {
    let rows = [Row(kind: .split), Row(kind: .boundary)]
    #expect(place(rows, over: 0, 0.3) == .gap(0))
    #expect(place(rows, over: 0, 0.6) == .gap(1))
  }

  /// The pinned section ends at the middle of the divider, and "New Tab" is
  /// the top of Today, whole, with a divider above it or none.
  @Test func newTabIsTheTopOfToday() {
    let rows = [Row(kind: .pinnedTab), Row(kind: .boundary, dividerShare: 0.3), Row(kind: .todayTab)]
    #expect(place(rows, over: 1, 0.14) == .gap(1))
    #expect(place(rows, over: 1, 0.16) == .gap(2))
    #expect(place(rows, over: 1, 0.4) == .gap(2))
    #expect(place([Row(kind: .boundary), Row(kind: .todayTab)], over: 0, 0) == .gap(1))
  }

  /// Into a folder it fits in, and nowhere in the middle of one it doesn't,
  /// whose edges are still the gaps beside it.
  @Test func aFolderDraggedOverAFolder() {
    for (depth, height, fits) in [(6, 1, true), (6, 2, false), (7, 1, false), (1, 6, true), (1, 7, false)] {
      let rows = [Row(kind: .folder(listsItems: false, depth: depth))]
      let dragged = TabListDropPlace.Dragged.folder(height: height)
      #expect(place(rows, over: 0, 0.5, dragged: dragged) == (fits ? .intoFolder(row: 0) : .nowhere))
      #expect(place(rows, over: 0, 0.1, dragged: dragged) == .gap(0))
      #expect(place(rows, over: 0, 0.9, dragged: dragged) == .gap(1))
      // A tab goes into the seventh too.
      #expect(place(rows, over: 0, 0.5) == .intoFolder(row: 0))
    }
    // Its own row's middle is nowhere, and it doesn't split a tab's row.
    let own = [Row(kind: .folder(listsItems: false))]
    #expect(place(own, over: 0, 0.5, dragged: .folder(height: 1), from: 0) == .nowhere)
    #expect(place([Row(kind: .pinnedTab)], over: 0, 0.5, dragged: .folder(height: 1)) == .gap(1))
  }

  /// The line starts as far in as the row above it, or as the first row a
  /// folder lists under its own.
  @Test func theLineStartsAtItsFoldersRows() {
    let rows = [
      Row(kind: .folder(listsItems: true)), Row(kind: .folder(listsItems: false, depth: 2)), Row(kind: .pinnedTab),
      Row(kind: .boundary),
    ]
    #expect((0...4).map { TabListDropPlace.lineRow(at: $0, in: rows) } == [nil, 1, 1, 2, 3])
  }

  @Test func noRowIsTheEndOfToday() {
    let rows = [Row(kind: .boundary), Row(kind: .todayTab), Row(kind: .todayTab)]
    #expect(place(rows, over: nil, 0) == .gap(3))
    #expect(place(rows, over: 7, 0) == .gap(3))
  }

  @Test func aRowMovedWithinTheListKeepsItsHalves() {
    let rows = [Row(kind: .boundary), Row(kind: .todayTab), Row(kind: .todayTab)]
    // Its own row: no split, the nearer gap.
    #expect(place(rows, over: 1, 0.45, from: 1) == .gap(1))
    #expect(place(rows, over: 1, 0.55, from: 1) == .gap(2))
    #expect(place(rows, over: 2, 0.1, from: 1) == .gap(2))
  }

  @Test func aTabsMiddleMakesASplitOnThePointersSide() {
    let rows = [Row(kind: .pinnedTab), Row(kind: .boundary), Row(kind: .todayTab), Row(kind: .todayTab)]
    #expect(place(rows, over: 2, 0.5, leading: true, from: 3) == .split(row: 2, side: .leading))
    #expect(place(rows, over: 2, 0.5, leading: false, from: 3) == .split(row: 2, side: .trailing))
    #expect(place(rows, over: 2, 0.2, from: 3) == .gap(2))
    #expect(place(rows, over: 2, 0.8, from: 3) == .gap(3))
    // A Today tab on a pinned tab.
    #expect(place(rows, over: 0, 0.5, from: 3) == .split(row: 0, side: .trailing))
  }

  /// split-view, "Resting on a tab's row": a split waits for the drag to rest
  /// on one row's middle; until then the row has halves.
  @Test func aSplitWaitsForTheDragToRest() {
    var rest = TabListSplitRest()
    func isDone(on row: String?, at time: TimeInterval) -> Bool { rest.isDone(on: row, at: time) }
    #expect(!isDone(on: "a", at: 10))
    #expect(!isDone(on: "a", at: 10.1))
    #expect(isDone(on: "a", at: 10.25))
    #expect(isDone(on: "a", at: 11))
    // Another row, or leaving the middle, starts again.
    #expect(!isDone(on: "b", at: 11.1))
    #expect(!isDone(on: nil, at: 11.2))
    #expect(!isDone(on: "b", at: 11.4))
    let rows = [Row(kind: .todayTab)]
    for (fraction, gap) in [(0.4, 0), (0.6, 1)] {
      #expect(
        TabListDropPlace.place(
          rows: rows, over: 0, fraction: fraction, leading: true, dragged: today, draggedRow: nil, makesSplits: false)
          == .gap(gap))
    }
  }

  @Test(arguments: [
    (TabListDropPlace.Dragged.todayTab(inSplit: false), Row(kind: .todayTab), true),
    (.todayTab(inSplit: false), Row(kind: .pinnedTab), true),
    (.pinnedTab(inSplit: false), Row(kind: .todayTab), true),
    (.favorite(inSplit: false), Row(kind: .todayTab), true),
    // And what makes no split.
    (.pinnedTab(inSplit: false), Row(kind: .pinnedTab), false),
    (.todayTab(inSplit: true), Row(kind: .todayTab), false),
    (.todayTab(inSplit: false), Row(kind: .split), false),
    (.folder(height: 1), Row(kind: .todayTab), false),
  ])
  func thePairsThatSplit(dragged: TabListDropPlace.Dragged, target: Row, splits: Bool) {
    #expect(TabListDropPlace.splits(dragged, onto: target) == splits)
    let expected: TabListDropPlace = splits ? .split(row: 0, side: .trailing) : .gap(1)
    #expect(place([target], over: 0, 0.55, dragged: dragged) == expected)
  }
}

/// What a press on a row does.
@MainActor
struct TabListPressTests {
  /// A row as wide as Arc's sidebar.
  private let size = CGSize(width: 228, height: Metrics.Row.pitch)
  private let selectsAndShrinks = TabListPress.Effect(shrinks: true, selects: .row, drags: true, picks: .endsOnPress)

  private func effect(
    _ kind: TabListPress.RowKind, x: CGFloat, y: CGFloat = 20, indent: CGFloat = 0, control: Bool = false,
    renaming: Bool = false, height: CGFloat = Metrics.Row.pitch
  ) -> TabListPress.Effect {
    TabListPress.effect(
      of: kind, at: CGPoint(x: x, y: y), in: CGSize(width: size.width, height: height), indent: indent,
      control: control, isRenaming: renaming)
  }

  @Test func theTrailingButtonTakesItsPress() {
    // The close or − button: 26 pt, 5 pt from the pill's end, 8 pt in.
    for kind in [TabListPress.RowKind.todayTab(showsSpeaker: false), .pinnedTab(navigated: false), .pinnedSplit] {
      #expect(effect(kind, x: 228 - 8 - 5 - 13) == TabListPress.Effect())
      #expect(effect(kind, x: 228 - 8 - 2) == TabListPress.Effect())
    }
    #expect(effect(.pinnedTab(navigated: false), x: 228 - 8 - 5 - 26 - 2) == selectsAndShrinks)
  }

  /// With a Peek, the button is before the badge, and a press on the badge is
  /// the row's; with no room for both, the button is at the pill's end.
  @Test func aPeeksBadgeLeavesItsPressToTheRow() {
    let badge: CGFloat = 228 - 8 - 6 - 12
    for kind in [
      TabListPress.RowKind.todayTab(showsSpeaker: false, hasPeek: true), .pinnedTab(navigated: false, hasPeek: true),
    ] {
      #expect(effect(kind, x: badge) == selectsAndShrinks)
      #expect(effect(kind, x: badge - 12 - 2 - 12) == TabListPress.Effect())
      #expect(effect(kind, x: badge - 12 - 2 - 24 - 1) == selectsAndShrinks)
      #expect(effect(kind, x: 228 - 8 - 5 - 13, indent: 7 * Metrics.Folder.indent + 64) == TabListPress.Effect())
    }
  }

  @Test func theSpeakerTakesItsPressWhileItShows() {
    // From 8 + 9 + 18 + 4.5 pt, 26 pt wide.
    let speaker: CGFloat = 8 + 9 + 18 + 4.5 + 13
    #expect(effect(.todayTab(showsSpeaker: true), x: speaker) == TabListPress.Effect())
    #expect(effect(.todayTab(showsSpeaker: false), x: speaker) == selectsAndShrinks)
    #expect(effect(.todayTab(showsSpeaker: true), x: 20) == selectsAndShrinks)
  }

  /// While the row records, its icon, and the speaker after it, are 14 pt
  /// further in, and so is the press the speaker takes; a press on the icon
  /// selects the row.
  @Test func aRecordingRowsSpeakerIsFurtherIn() {
    let favicon: CGFloat = 8 + 23 + 9
    let speaker: CGFloat = 8 + 23 + 18 + 4.5 + 13
    #expect(effect(.todayTab(showsSpeaker: true, isRecording: true), x: favicon) == selectsAndShrinks)
    #expect(effect(.todayTab(showsSpeaker: true, isRecording: true), x: speaker) == TabListPress.Effect())
    // Not recording, the speaker is where the icon is then.
    #expect(effect(.todayTab(showsSpeaker: true), x: favicon) == TabListPress.Effect())
  }

  /// A navigated pinned tab's Back to Pinned URL, the pill's leading 36 pt, or while it records 30 pt from the dot's end: a press on the
  /// dot selects the row.
  @Test func aRecordingPinsBackButtonLeavesTheDotToTheRow() {
    let dot: CGFloat = 8 + 9 + 4
    #expect(effect(.pinnedTab(navigated: true), x: dot) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: true, isRecording: true), x: dot) == selectsAndShrinks)
    for x: CGFloat in [8 + 17, 8 + 32, 8 + 46.5] {
      #expect(effect(.pinnedTab(navigated: true, isRecording: true), x: x) == TabListPress.Effect(), "at \(x)")
    }
    #expect(effect(.pinnedTab(navigated: true, isRecording: true), x: 8 + 47.5) == selectsAndShrinks)
  }

  @Test func aSplitsChipIsTheHalfUnderThePress() {
    let chip = { (index: Int) in
      TabListPress.Effect(shrinks: true, selects: .chip(index), drags: true, picks: .endsOnPress)
    }
    #expect(effect(.todaySplit(closesChips: true), x: 40) == chip(0))
    #expect(effect(.todaySplit(closesChips: true), x: 140) == chip(1))
    #expect(effect(.pinnedSplit, x: 40) == chip(0))
    // Each chip's × at its trailing end, while the split is selected.
    #expect(effect(.todaySplit(closesChips: true), x: 228 - 8 - 4 - 10) == TabListPress.Effect())
    #expect(effect(.todaySplit(closesChips: true), x: 114 - 1.5 - 10) == TabListPress.Effect())
    // Regression: a split that wasn't selected kept the leading chip's ×
    // from the press, so a press near the row's middle did nothing. It has
    // the row's × alone, at its trailing end.
    #expect(effect(.todaySplit(closesChips: false), x: 114 - 1.5 - 10) == chip(0))
    #expect(effect(.todaySplit(closesChips: false), x: 228 - 8 - 4 - 10) == TabListPress.Effect())
  }

  /// split-view spec, "The named split's row": one row, its button at its
  /// trailing end, selected and dragged from anywhere else.
  @Test func aNamedSplitIsOneRow() {
    let selects = TabListPress.Effect(shrinks: true, selects: .row, drags: true, picks: .endsOnPress)
    for x: CGFloat in [20, 105, 140, 228 - 8 - 5 - 27] {
      #expect(effect(.namedSplit, x: x) == selects)
    }
    #expect(effect(.namedSplit, x: 228 - 8 - 5 - 10) == TabListPress.Effect())
  }

  @Test func aFolderNeitherShrinksNorSelectsButDrags() {
    #expect(effect(.folder(showsClose: false), x: 60) == TabListPress.Effect(drags: true, picks: .endsOnPress))
    // Close This Folder takes its press; without it, the row's end drags.
    #expect(effect(.folder(showsClose: true), x: 228 - 8 - 5 - 13) == TabListPress.Effect())
    #expect(effect(.folder(showsClose: false), x: 228 - 8 - 5 - 13) == TabListPress.Effect(drags: true, picks: .endsOnPress))
  }

  /// In a pill just wide enough for its icon, seven folders deep at the
  /// sidebar's narrowest, the icon selects the tab and the rest of the
  /// button's place is the button's.
  @Test func aPillWithNoRoomForBothSharesItWithTheButton() {
    let narrow = CGSize(width: 164, height: Metrics.Row.pitch)
    let press = { (x: CGFloat) in
      TabListPress.effect(
        of: .pinnedTab(navigated: false), at: CGPoint(x: x, y: 20), in: narrow, indent: 7 * Metrics.Folder.indent)
    }
    // The pill is from 120 to 156: the icon until 134, then the button.
    #expect(press(121) == selectsAndShrinks)
    #expect(press(133) == selectsAndShrinks)
    #expect(press(135) == TabListPress.Effect())
    #expect(press(155) == TabListPress.Effect())
  }

  /// A pinned tab's speaker takes its press as a Today tab's does, after the
  /// "/" while navigated away.
  @Test func aPinnedTabsSpeakerTakesItsPress() {
    let speaker: CGFloat = 8 + 9 + 18 + 4.5 + 13
    #expect(effect(.pinnedTab(navigated: false, showsSpeaker: true), x: speaker) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: false), x: speaker) == selectsAndShrinks)
    #expect(effect(.pinnedTab(navigated: true, showsSpeaker: true), x: 8 + 9 + 18 + 10 + 25) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: true, showsSpeaker: true), x: 8 + 9 + 18 + 10 + 27) == selectsAndShrinks)
  }

  @Test func backToPinnedURLTakesItsPress() {
    // A navigated-away pin's icon is a button: the pill's leading 36 pt.
    let icon: CGFloat = 8 + 9 + 9
    #expect(effect(.pinnedTab(navigated: true), x: icon) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: true), x: 8 + 35) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: true), x: 8 + 37) == selectsAndShrinks)
    #expect(effect(.pinnedTab(navigated: true), x: 120) == selectsAndShrinks)
    #expect(effect(.pinnedTab(navigated: false), x: icon) == selectsAndShrinks)
  }

  @Test func newTabShrinksAndActsOnRelease() {
    let height = Metrics.Row.pitch + Metrics.Divider.height
    #expect(
      effect(.boundary(dividerHeight: Metrics.Divider.height), x: 60, y: 30, height: height)
        == TabListPress.Effect(shrinks: true))
    // The divider and Clear.
    #expect(
      effect(.boundary(dividerHeight: Metrics.Divider.height), x: 60, y: 8, height: height) == TabListPress.Effect())
    #expect(effect(.boundary(dividerHeight: 0), x: 60, y: 8) == TabListPress.Effect(shrinks: true))
  }

  @Test func controlARenameOrAPressOutsideDoNothing() {
    #expect(effect(.todayTab(showsSpeaker: false), x: 40, control: true) == TabListPress.Effect())
    #expect(effect(.pinnedTab(navigated: false), x: 40, renaming: true) == TabListPress.Effect())
    #expect(effect(.todayTab(showsSpeaker: false), x: -2) == TabListPress.Effect())
    #expect(effect(.todayTab(showsSpeaker: false), x: 40, y: 60) == TabListPress.Effect())
  }

  // MARK: Rows selected together

  /// Every kind of row that can be selected, with where a press takes the
  /// row and what it does unheld.
  private static let selectable: [(TabListPress.RowKind, TabListPress.Selection, shrinks: Bool)] = [
    (.todayTab(showsSpeaker: false), .row, true), (.pinnedTab(navigated: false), .row, true),
    (.todaySplit(closesChips: false), .chip(0), true), (.pinnedSplit, .chip(0), true), (.namedSplit, .row, true),
    (.folder(showsClose: false), .none, false),
  ]

  /// `tab-selection`, "What can be selected": Command toggles and Shift
  /// extends, with no shrink, no tab made active and no drag; a row selected
  /// with others waits for the release; any other row ends the selection.
  @Test func aPressPicksEndsOrWaits() {
    for (kind, selects, shrinks) in Self.selectable {
      let press = { (command: Bool, shift: Bool, selected: Bool) in
        TabListPress.effect(
          of: kind, at: CGPoint(x: 40, y: 20), in: self.size, command: command, shift: shift,
          isSelectedWithOthers: selected)
      }
      for selected in [false, true] {
        #expect(press(true, false, selected) == TabListPress.Effect(picks: .toggles), "\(kind)")
        #expect(press(false, true, selected) == TabListPress.Effect(picks: .extends), "\(kind)")
        // Command wins over Shift.
        #expect(press(true, true, selected) == TabListPress.Effect(picks: .toggles), "\(kind)")
      }
      #expect(
        press(false, false, true)
          == TabListPress.Effect(shrinks: shrinks, selects: selects, drags: true, picks: .endsOnRelease), "\(kind)")
      #expect(
        press(false, false, false)
          == TabListPress.Effect(shrinks: shrinks, selects: selects, drags: true, picks: .endsOnPress), "\(kind)")
    }
  }

  /// sidebar, "Pressing a row": the second press of a double-click shrinks no
  /// tab or split, but "New Tab".
  @Test func aDoubleClicksSecondPressShrinksNoTab() {
    for (kind, _, _) in Self.selectable {
      let second = TabListPress.effect(of: kind, at: CGPoint(x: 40, y: 20), in: size, clickCount: 2)
      #expect(!second.shrinks && second.drags, "\(kind)")
    }
    #expect(TabListPress.effect(of: .boundary(dividerHeight: 0), at: CGPoint(x: 40, y: 20), in: size, clickCount: 2).shrinks)
  }

  /// "New Tab", a row's button, a rename field and a Control-click are as
  /// they are with nothing held, and leave the selection alone.
  @Test(arguments: [(false, false), (true, false), (false, true)])
  func whatTakesItsOwnPressIgnoresTheModifiers(command: Bool, shift: Bool) {
    let press = { (kind: TabListPress.RowKind, x: CGFloat, y: CGFloat, control: Bool, renaming: Bool) in
      TabListPress.effect(
        of: kind, at: CGPoint(x: x, y: y), in: CGSize(width: 228, height: y > 41 ? 58 : Metrics.Row.pitch),
        control: control, command: command, shift: shift, isSelectedWithOthers: true, isRenaming: renaming)
    }
    let tab = TabListPress.RowKind.todayTab(showsSpeaker: false)
    // "New Tab", under a 17 pt divider, and the divider itself.
    #expect(press(.boundary(dividerHeight: 17), 40, 45, false, false) == TabListPress.Effect(shrinks: true))
    #expect(press(.boundary(dividerHeight: 17), 40, 8, false, false) == TabListPress.Effect())
    // The close button, a rename field and a Control-click.
    #expect(press(tab, 228 - 8 - 5 - 13, 20, false, false) == TabListPress.Effect())
    #expect(press(tab, 40, 20, false, true) == TabListPress.Effect())
    #expect(press(tab, 40, 20, true, false) == TabListPress.Effect())
  }
}

/// A tab dropped on a tab's row makes a split.
@MainActor
struct TabListSplitDropTests {
  @Test(arguments: [SplitSide.leading, .trailing])
  func aTodayTabOnATodayTab(side: SplitSide) {
    let w = PinWindow(suite: "aTodayTabOnATodayTab\(side.rawValue)")
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.drop(.tab(docs.tabID), on: .split(onto: .tab(news.tabID), side: side))
    let tab = w.host.tab(news.tabID)
    #expect(tab?.splitPartnerID == docs.tabID)
    // The dropped tab takes the side the pointer was on, and the focus.
    #expect(tab?.isLeadingPane == (side == .trailing))
    #expect(w.browser.activeTabID == docs.tabID)
  }

  /// split-view, "On a pinned tab": a pinned split in the pinned tab's place,
  /// its page open or not, in the section or in a folder.
  @Test(arguments: [true, false], [true, false])
  func aTodayTabOnAPinnedTabMakesAPinnedSplit(isOpen: Bool, inFolder: Bool) throws {
    let w = PinWindow(suite: "aTodayTabOnAPinnedTab\(isOpen)\(inFolder)")
    let folder = inFolder ? w.host.addFolder("Work") : nil
    w.host.addPin(url: "https://first.example/", title: "First", folder: folder)
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail", folder: folder)
    w.host.addPin(url: "https://last.example/", title: "Last", folder: folder)
    if isOpen { w.browser.openPin(mail) }
    let page = w.model.spaces.pin(mail)?.tabID ?? ClairTabIDNone
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.drop(.tab(docs.tabID), on: .split(onto: .pin(mail), side: .trailing))
    let items = folder.flatMap { w.model.spaces.folder($0)?.items } ?? w.model.pinnedItems
    #expect(items.count == 3)
    let split = try #require(items[1].split)
    #expect(split.pins.map(\.url.absoluteString) == ["https://mail.example/", "https://docs.example/"])
    #expect(split.pins[1].tabID == docs.tabID)
    // It's the pin it was, with the page it had.
    #expect(split.pins[0].pinID == mail)
    if isOpen { #expect(split.pins[0].tabID == page) }
    #expect(w.browser.activeTabID == docs.tabID)
    #expect(w.model.tabs.isEmpty)
  }

  /// A regression: the pinned tab was unpinned before the split was pinned,
  /// so one the engine refused to pin lost it. A refused drop leaves it as it
  /// was, and makes a Today split with a copy. Away from its pinned URL, it's
  /// pinned there still.
  @Test func aRefusedPinnedSplitKeepsThePinnedTab() throws {
    let w = PinWindow()
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.browser.openPin(mail)
    let page = try #require(w.model.spaces.pin(mail)?.tabID)
    w.host.replace(try #require(w.host.tab(page)).with(url: "https://mail.example/away"))
    let blank = w.browser.addTab(title: "Blank", url: "about:blank")
    w.controller.drop(.tab(blank.tabID), on: .split(onto: .pin(mail), side: .leading))
    #expect(w.pinTitles == ["Mail"] && w.model.spaces.pin(mail)?.tabID == page)
    #expect(!w.browser.commands.contains { $0.hasPrefix("unpin") })
    #expect(w.host.tab(blank.tabID)?.isLeadingPane == true)
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.drop(.tab(docs.tabID), on: .split(onto: .pin(mail), side: .leading))
    let split = try #require(w.model.pinnedItems.first?.split)
    #expect(split.pins.map(\.url.absoluteString) == ["https://docs.example/", "https://mail.example/"])
    #expect(split.pins[1].tabID == page)
  }

  @Test func aFavoriteOnATodayTabSplitsWithACopy() throws {
    let w = PinWindow()
    let calendar = w.host.addPin(url: "https://cal.example/", title: "Calendar", inSpace: nil)
    w.browser.openPin(calendar)
    let pinTab = w.model.spaces.pin(calendar)?.tabID ?? ClairTabIDNone
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    w.controller.drop(.pin(calendar), on: .split(onto: .tab(news.tabID), side: .leading))
    let copy = try #require(w.host.tab(w.host.tab(news.tabID)?.splitPartnerID ?? ClairTabIDNone))
    #expect(copy.tabID != pinTab && copy.pinID == nil && copy.isLeadingPane)
    #expect(w.browser.activeTabID == copy.tabID)
    // The favorite keeps its page, outside the split.
    #expect(w.host.tab(pinTab)?.splitPartnerID == ClairTabIDNone)
    #expect(w.model.spaces.pin(calendar)?.tabID == pinTab)
  }

  @Test func aTabOnItselfMakesNothing() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    w.controller.drop(.tab(news.tabID), on: .split(onto: .tab(news.tabID), side: .leading))
    #expect(w.host.tab(news.tabID)?.splitPartnerID == ClairTabIDNone)
  }

  @Test func anIncognitoWindowSplitsItsTabs() {
    let host = FakeHost()
    let browser = FakeBrowser(host: host, profileKind: .incognito)
    let controller = BrowserWindowController(browser: browser, spaces: browser.spaces)
    browser.clairWindow = controller
    let a = browser.addTab(title: "A")
    let b = browser.addTab(title: "B")
    controller.drop(.tab(b.tabID), on: .split(onto: .tab(a.tabID), side: .trailing))
    #expect(host.tab(a.tabID)?.splitPartnerID == b.tabID)
  }
}

/// The favorites drop zone forgives an overshoot.
struct FavoritesOvershootTests {
  @Test func theZonesAreaReachesTenPointsAboveIt() {
    let size = CGSize(width: 212, height: FavoritesBoxView.minimumHeight)
    let zone = FavoritesBoxView.dropArea(in: size, isDropZone: true)
    #expect(zone.minY == -10)
    #expect(zone.maxY == size.height)
    #expect(zone.contains(CGPoint(x: 100, y: -8)))
    #expect(!zone.contains(CGPoint(x: 100, y: -14)))
    // Not the box that shows while a profile has none.
    #expect(FavoritesBoxView.dropArea(in: size, isDropZone: false) == CGRect(origin: .zero, size: size))
  }
}

/// A gap in Today is placed by counting each row's family once, as
/// `TabListLogic.rowFamily` lists it.
struct TodayGapTests {
  @Test func familiesCountTheirPeeksAndSplits() {
    // A plain tab, a tab with its Peek, a split whose trailing pane has a
    // Peek, and another plain tab.
    let today: [any ClairTab] = [
      FakeTab(id: 1), FakeTab(id: 2, peekID: 3), FakeTab(id: 3, peekParentID: 2),
      FakeTab(id: 4, splitPartnerID: 5, isLeadingPane: true),
      FakeTab(id: 5, peekID: 6, splitPartnerID: 4, isLeadingPane: false), FakeTab(id: 6, peekParentID: 5),
      FakeTab(id: 7),
    ]
    let rows = TabListLogic.rows(today)
    #expect(rows.map(\.tabID) == [1, 2, 4, 7])
    for gap in 0...rows.count {
      let expected = rows.prefix(gap).reduce(0) { $0 + TabListLogic.rowFamily($1.tabID, in: today).count }
      #expect(
        PinsLogic.listDrop(destination: gap + 1, rows: [], items: [], boundaryCount: 1, today: today)
          == .today(expected))
    }
  }
}

/// Which rows show a rename field, which the table leaves its clicks to.
@MainActor
struct TabListRenameRowsTests {
  @Test func aTodaySplitsRowIsRenamedByEitherPane() {
    let news = FakeTab(id: 1, splitPartnerID: 2, isLeadingPane: true)
    let splitRow = TabList.Item.tab(news)
    #expect(splitRow.isRenamed(by: RowRename(row: .split(1)), panes: [1, 2]))
    #expect(splitRow.isRenamed(by: RowRename(row: .tab(2)), panes: [1, 2]))
    // A pin's rename, or none.
    #expect(!splitRow.isRenamed(by: RowRename(row: .pin("mail")), panes: [1, 2]))
    #expect(!splitRow.isRenamed(by: nil, panes: [1, 2]))
    // Each protected row takes no press.
    #expect(
      TabListPress.effect(of: .todaySplit(closesChips: true), at: CGPoint(x: 60, y: 20), in: CGSize(width: 228, height: 41), isRenaming: true)
        == TabListPress.Effect())
  }
}

/// What the list scrolls to by itself, and how far (sidebar spec, "Scrolling to
/// the active tab").
struct TabListRevealTests {
  typealias Subjects = TabListReveal.Subjects

  private func subjects(
    active: (TabID, String?) = (1, "tab-1"), opened: (TabID, String?) = (ClairTabIDNone, nil), named: String? = nil
  ) -> Subjects {
    Subjects(
      active: Subjects.Tab(id: active.0, row: active.1), opened: Subjects.Tab(id: opened.0, row: opened.1),
      namedFolder: named)
  }

  private func row(from old: Subjects?, to new: Subjects) -> String? { TabListReveal.next(from: old, to: new)?.row }

  @Test func theTabThatBecomesActive() {
    let first = subjects()
    #expect(row(from: nil, to: first) == "tab-1")
    #expect(row(from: first, to: first) == nil)
    #expect(row(from: first, to: subjects(active: (2, "tab-2"))) == "tab-2")
    // Pinned, it has another row, and the list stays.
    #expect(row(from: first, to: subjects(active: (1, "pin-a"))) == nil)
    // Without a row, as a favorite, nothing; its row coming later, that.
    let unlisted = subjects(active: (3, nil))
    #expect(row(from: first, to: unlisted) == nil)
    #expect(row(from: unlisted, to: subjects(active: (3, "pin-c"))) == "pin-c")
  }

  @Test func aTabOpenedBehind() {
    let opened = subjects(opened: (5, "tab-5"))
    #expect(row(from: subjects(), to: opened) == "tab-5")
    #expect(row(from: opened, to: opened) == nil)
    // Not one opened before the list came, nor another Space's.
    #expect(row(from: nil, to: opened) == "tab-1")
    #expect(row(from: subjects(), to: subjects(opened: (6, nil))) == nil)
  }

  @Test func aFolderBeingNamedGoesToTheMiddle() {
    let named = subjects(active: (2, "tab-2"), named: "folder-f")
    #expect(TabListReveal.next(from: subjects(), to: named) == TabListReveal(row: "folder-f", place: .middle))
    #expect(row(from: named, to: named) == nil)
  }

  /// 400 pt of a list 1000 pt tall, scrolled to 300.
  @Test func itScrollsAsLittleAsShowsTheRow() {
    func top(_ row: CGFloat, _ place: TabListReveal.Place = .nearest) -> CGFloat? {
      TabListReveal.top(showing: row...(row + 41), at: place, visible: 300...700, contentHeight: 1000)
    }
    #expect(top(300) == nil && top(659) == nil)
    #expect(top(280) == 280)
    #expect(top(680) == 321)
    #expect(top(0) == 0 && top(959) == 600)
    #expect(top(800, .middle) == 600 && top(720, .middle) == 540.5)
    #expect(top(400, .middle) == nil && top(10, .middle) == 0)
  }
}
