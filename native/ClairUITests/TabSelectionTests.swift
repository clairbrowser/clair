// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// The rules of selecting several rows of the tab list (tab-selection spec).
struct TabSelectionLogicTests {
  /// Today tabs "A" to "G", as tabs 1 to 7.
  private let today: [SidebarDragItem] = (1...7).map { .tab(TabID($0)) }
  private func tab(_ letter: Character) -> SidebarDragItem {
    .tab(TabID(Int(letter.asciiValue ?? 65) - 64))
  }

  private func selected(_ selection: TabSelection, active: SidebarDragItem?, in listed: [SidebarDragItem]? = nil)
    -> [SidebarDragItem]
  {
    TabSelectionLogic.selected(selection, activeRow: active, listed: listed ?? today)
  }

  /// "Adding rows with Cmd+click": two rows, and one taken out again.
  @Test func cmdClickAddsARowAndTakesItOut() {
    var selection = TabSelection()
    selection.toggle(tab("B"), activeRow: tab("A"), listed: today)
    selection.toggle(tab("C"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("B"), tab("C")])
    selection.toggle(tab("B"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("C")])
    // The last one out leaves nothing selected, not even the active tab.
    selection.toggle(tab("C"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")).isEmpty)
    #expect(selection.isEmpty)
  }

  /// "Across the sections", and a pinned tab without a page and a folder,
  /// which are rows like any other.
  @Test func rowsOfEverySectionAreSelectedInTheListsOrder() {
    let listed: [SidebarDragItem] = [.pin("wiki"), .folder("trip"), .tab(1), .tab(2)]
    var selection = TabSelection()
    selection.toggle(.tab(2), activeRow: .tab(1), listed: listed)
    selection.toggle(.folder("trip"), activeRow: .tab(1), listed: listed)
    selection.toggle(.pin("wiki"), activeRow: .tab(1), listed: listed)
    #expect(selected(selection, active: .tab(1), in: listed) == listed)
    // A row that isn't listed, as "New Tab" or a favorite, isn't picked.
    selection.toggle(.pin("favorite"), activeRow: .tab(1), listed: listed)
    #expect(selection.picked.count == 3)
  }

  /// "The active tab's row is selected": with others, until a Cmd+click takes
  /// it out, and with a favorite active the selection is the picked rows
  /// alone.
  @Test func theActiveRowCountsUntilItIsTakenOut() {
    var selection = TabSelection()
    selection.toggle(tab("A"), activeRow: tab("A"), listed: today)
    #expect(selection == TabSelection())
    selection.toggle(tab("B"), activeRow: tab("A"), listed: today)
    selection.toggle(tab("A"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("B")])
    selection.toggle(tab("A"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("B")])
    selection.toggle(tab("C"), activeRow: nil, listed: today)
    #expect(selected(selection, active: nil) == [tab("B"), tab("C")])
  }

  /// A range over it takes it back, and so does the last picked row's going.
  @Test func theActiveRowComesBack() {
    var selection = TabSelection()
    selection.toggle(tab("C"), activeRow: tab("B"), listed: today)
    selection.toggle(tab("B"), activeRow: tab("B"), listed: today)
    selection.extend(to: tab("D"), activeRow: tab("B"), listed: today)
    #expect(selected(selection, active: tab("B")) == [tab("C"), tab("D")])
    selection.extend(to: tab("A"), activeRow: tab("B"), listed: today)
    #expect(selected(selection, active: tab("B")) == [tab("A"), tab("B"), tab("C")])
    selection.toggle(tab("B"), activeRow: tab("B"), listed: today)
    selection.trim(to: [tab("B")])
    #expect(selection.isEmpty && !selection.leavesOutActive)
  }

  /// "Selecting a range with Shift+click": from the active tab, and a second
  /// Shift+click in place of the first.
  @Test func shiftClickSelectsFromTheActiveTabAndReplacesItsRange() {
    var selection = TabSelection()
    selection.extend(to: tab("E"), activeRow: tab("B"), listed: today)
    #expect(selected(selection, active: tab("B")) == [tab("B"), tab("C"), tab("D"), tab("E")])
    selection.extend(to: tab("C"), activeRow: tab("B"), listed: today)
    #expect(selected(selection, active: tab("B")) == [tab("B"), tab("C")])
    // Upwards too.
    selection.extend(to: tab("A"), activeRow: tab("B"), listed: today)
    #expect(selected(selection, active: tab("B")) == [tab("A"), tab("B")])
  }

  /// "After a Cmd+click": the row last added is the anchor, and it stays
  /// selected whatever the range.
  @Test func shiftClickSelectsFromTheRowLastAdded() {
    var selection = TabSelection()
    selection.toggle(tab("C"), activeRow: tab("A"), listed: today)
    selection.extend(to: tab("F"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("C"), tab("D"), tab("E"), tab("F")])
    selection.extend(to: tab("D"), activeRow: tab("A"), listed: today)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("C"), tab("D")])
  }

  /// "Across the divider", every listed row between, and with no anchor a
  /// Shift+click picks the row as a Cmd+click does.
  @Test func shiftClickCrossesTheSectionsAndPicksWithoutAnAnchor() {
    let listed: [SidebarDragItem] = [.pin("mail"), .folder("docs"), .pin("spec"), .tab(1), .tab(2), .tab(3)]
    var selection = TabSelection()
    selection.extend(to: .tab(2), activeRow: .pin("mail"), listed: listed)
    #expect(selected(selection, active: .pin("mail"), in: listed) == Array(listed.prefix(5)))
    var alone = TabSelection()
    alone.extend(to: .tab(2), activeRow: nil, listed: listed)
    #expect(selected(alone, active: nil, in: listed) == [.tab(2)])
  }

  /// "The selection belongs to a window": a row that leaves the list leaves
  /// the selection, and doesn't come back with its row.
  @Test func aRowThatLeavesTheListLeavesTheSelection() {
    var selection = TabSelection()
    selection.toggle(tab("B"), activeRow: tab("A"), listed: today)
    selection.toggle(tab("C"), activeRow: tab("A"), listed: today)
    let without = today.filter { $0 != tab("B") }
    #expect(selected(selection, active: tab("A"), in: without) == [tab("A"), tab("C")])
    selection.trim(to: without)
    #expect(selected(selection, active: tab("A")) == [tab("A"), tab("C")])
    // Its last picked row gone, nothing is selected.
    #expect(selected(selection, active: tab("A"), in: [tab("A")]).isEmpty)
  }

  /// A row listed under a selected folder goes with its folder.
  @Test func aDragLeavesOutTheRowsOfASelectedFolder() {
    let selected: [SidebarDragItem] = [.folder("docs"), .pin("spec"), .folder("drafts"), .pin("mail"), .tab(1)]
    let under: [String: [FolderID]] = ["pin:spec": ["docs"], "folder:drafts": ["docs"], "pin:mail": ["other"]]
    let dragged = TabSelectionLogic.dragged(selected) { under[$0.payload] ?? [] }
    #expect(dragged == [.folder("docs"), .pin("mail"), .tab(1)])
  }
}

/// What several rows dragged together carry.
struct SelectionDragItemTests {
  @Test func severalRowsKeepTheirOrderThroughThePayload() {
    let rows = SidebarDragItem.rows([.pin("p-1"), .folder("f-1"), .tab(7)])
    #expect(rows.payload == "rows:pin:p-1,folder:f-1,tab:7")
    #expect(SidebarDragItem(payload: rows.payload) == rows)
    #expect(rows.holdsFolder && !rows.isFolder && !rows.isTabOrPin)
    #expect(!SidebarDragItem.rows([.tab(1), .tab(2)]).holdsFolder)
  }

  /// One row that isn't a row refuses them all, and so does a single row.
  @Test(arguments: ["rows:", "rows:tab:1", "rows:tab:1,", "rows:tab:1,bogus:2", "rows:tab:1,tab:x", "rows:tab:1,rows:tab:2"])
  func aBadPayloadIsRefused(payload: String) {
    #expect(SidebarDragItem(payload: payload) == nil)
  }
}

/// The plan of calls for rows dropped together (tab-selection spec, "Dropping
/// a selection between rows" and "A selection with a folder").
struct SelectionDropPlanTests {
  typealias Call = SelectionDrop.Call
  typealias Node = SelectionDrop.Node

  private func today(_ count: Int) -> [SelectionDrop.TodayRow] {
    (1...count).map { SelectionDrop.TodayRow(tab: TabID($0)) }
  }

  private func pin(_ id: String, tabs: Int = 1) -> Node { .pins(id: id, pins: [id], tabCount: tabs) }

  /// Runs a plan's Today calls on a list of tabs, as the engine does.
  private func run(_ calls: [Call], on tabs: [TabID]) -> [TabID] {
    var tabs = tabs
    for case .moveTab(let tabID, let index) in calls {
      tabs.removeAll { $0 == tabID }
      tabs.insert(tabID, at: index)
    }
    return tabs
  }

  /// "Among Today tabs": "A", "C" and "E" between "F" and "G".
  @Test func todayTabsLandTogetherInTheListsOrder() throws {
    let state = SelectionDrop.State(today: today(7))
    let calls = try #require(SelectionDrop.plan(rows: [.tab(1), .tab(3), .tab(5)], target: .today(6), state: state))
    #expect(run(calls, on: Array(1...7)) == [2, 4, 6, 1, 3, 5, 7])
    // Above them all, and on one of their own rows.
    let up = try #require(SelectionDrop.plan(rows: [.tab(3), .tab(5)], target: .today(0), state: state))
    #expect(run(up, on: Array(1...7)) == [3, 5, 1, 2, 4, 6, 7])
    let own = try #require(SelectionDrop.plan(rows: [.tab(3), .tab(5)], target: .today(2), state: state))
    #expect(run(own, on: Array(1...7)) == [1, 2, 3, 5, 4, 6, 7])
  }

  /// A regression: a tab the engine won't pin, about:blank's, took a place
  /// in the plan, so the rows after it landed one place too far.
  @Test func aTabTheEngineWontPinTakesNoPlace() {
    var state = SelectionDrop.State(pinned: [pin("x"), pin("y")], today: today(3))
    state.unpinnable = [1]
    let rows: [SidebarDragItem] = [.tab(1), .tab(2), .tab(3)]
    #expect(
      SelectionDrop.plan(rows: rows, target: .pinned(0), state: state)
        == [.pin(tab: 2, folder: nil, at: 0), .pin(tab: 3, folder: nil, at: 1)])
    #expect(
      SelectionDrop.plan(rows: rows, target: .favorites(4), state: state)
        == [.favorite(tab: 2, at: 4), .favorite(tab: 3, at: 5)])
    // Among Today tabs it moves as any tab.
    #expect(SelectionDrop.plan(rows: [.tab(1), .tab(2)], target: .today(3), state: state)?.count == 2)
    // What the window's list says of its tabs: a split counts both panes.
    #expect(PinsLogic.isPinnable(URL(string: "https://a.example/")) && PinsLogic.isPinnable(URL(string: "chrome://settings")))
    #expect(!PinsLogic.isPinnable(URL(string: "about:blank")) && !PinsLogic.isPinnable(nil))
  }

  /// "Where they already are": no call at all.
  @Test func rowsDroppedWhereTheyAreMakeNoCall() {
    let state = SelectionDrop.State(today: today(4))
    for index in 0...2 {
      #expect(SelectionDrop.plan(rows: [.tab(1), .tab(2)], target: .today(index), state: state) == [])
    }
    let pinned = SelectionDrop.State(pinned: [pin("a"), pin("b"), pin("c")])
    #expect(SelectionDrop.plan(rows: [.pin("a"), .pin("b")], target: .pinned(1), state: pinned) == [])
  }

  /// A row with a Peek or a split's other pane counts its tabs, and an
  /// unpinned split brings two.
  @Test func indexesCountTheTabsARowStandsFor() {
    var state = SelectionDrop.State(pinned: [pin("mail"), .pins(id: "split", pins: ["l", "r"], tabCount: 2)], today: today(3))
    state.today[0].tabCount = 2
    // "Pinned and Today tabs together", below the last Today tab, four tabs.
    #expect(
      SelectionDrop.plan(rows: [.pin("mail"), .pin("l"), .tab(1)], target: .today(4), state: state)
        == [.unpin("mail", to: 4), .unpin("l", to: 5), .moveTab(1, to: 5)])
  }

  /// "Into the pinned section" and "Into a folder": each tab pinned after the
  /// one before.
  @Test func todayTabsArePinnedInOrder() {
    let state = SelectionDrop.State(pinned: [pin("mail"), .folder(id: "docs", items: [])], today: today(3))
    #expect(
      SelectionDrop.plan(rows: [.tab(3), .tab(1)], target: .pinned(1), state: state)
        == [.pin(tab: 3, folder: nil, at: 1), .pin(tab: 1, folder: nil, at: 2)])
    #expect(
      SelectionDrop.plan(rows: [.tab(1), .tab(2)], target: .folder("docs", 0), state: state)
        == [.pin(tab: 1, folder: "docs", at: 0), .pin(tab: 2, folder: "docs", at: 1)])
  }

  /// A pinned row that sits before the place lowers it as it leaves, and a
  /// split moves by the pin the row is named by.
  @Test func pinnedRowsMoveWithTheIndexTheyNeed() {
    let state = SelectionDrop.State(
      pinned: [pin("a"), pin("b"), .pins(id: "split", pins: ["l", "r"], tabCount: 2), pin("c"), pin("d")],
      today: today(1))
    // "a" and the split to the end, with a Today tab.
    #expect(
      SelectionDrop.plan(rows: [.pin("a"), .pin("l"), .tab(1)], target: .pinned(5), state: state)
        == [.movePin("a", folder: nil, at: 4), .movePin("l", folder: nil, at: 4), .pin(tab: 1, folder: nil, at: 5)])
    // Onto a place among themselves: the first row that stays is what they
    // land before.
    #expect(
      SelectionDrop.plan(rows: [.pin("b"), .pin("c")], target: .pinned(1), state: state)
        == [.movePin("c", folder: nil, at: 2)])
  }

  /// "Within the pinned section" and "A folder and a tab in it": a folder
  /// moves with what's in it, and a selected row in it isn't moved twice.
  @Test func aFolderMovesWithItsRows() {
    let state = SelectionDrop.State(
      pinned: [pin("mail"), .folder(id: "docs", items: [pin("spec")]), .folder(id: "trip", items: [])], today: today(1))
    #expect(
      SelectionDrop.plan(rows: [.folder("trip"), .tab(1)], target: .pinned(0), state: state)
        == [.moveFolder("trip", folder: nil, at: 0), .pin(tab: 1, folder: nil, at: 1)])
    #expect(
      SelectionDrop.plan(rows: [.folder("docs"), .pin("spec")], target: .pinned(3), state: state)
        == [.moveFolder("docs", folder: nil, at: 2)])
  }

  /// "Below the divider", "Into itself" and deeper than folders nest: no
  /// plan, and nothing moves. The favorites and a tab's row take none either.
  @Test func aFolderGoesOnlyWhereItCan() {
    func nest(_ depth: Int) -> Node { .folder(id: "f\(depth)", items: depth > 1 ? [nest(depth - 1)] : []) }
    let state = SelectionDrop.State(
      pinned: [.folder(id: "trip", items: [.folder(id: "inner", items: [])]), nest(Int(ClairMaxFolderDepth) - 1), pin("mail")],
      today: today(2))
    let rows: [SidebarDragItem] = [.folder("trip"), .pin("mail"), .tab(1)]
    #expect(SelectionDrop.plan(rows: rows, target: .today(2), state: state) == nil)
    #expect(SelectionDrop.plan(rows: rows, target: .favorites(0), state: state) == nil)
    #expect(SelectionDrop.plan(rows: rows, target: .folder("trip", 0), state: state) == nil)
    #expect(SelectionDrop.plan(rows: rows, target: .folder("inner", 0), state: state) == nil)
    // "trip" is two deep: it fits in the fifth folder down, not the sixth.
    #expect(SelectionDrop.plan(rows: rows, target: .folder("f2", 0), state: state) != nil)
    #expect(SelectionDrop.plan(rows: rows, target: .folder("f1", 0), state: state) == nil)
    #expect(SelectionDrop.plan(rows: [.tab(1), .tab(2)], target: .split(onto: .tab(2), side: .leading), state: state) == nil)
  }

  /// "On the favorites": each row after the one before, at the place of the
  /// drop.
  @Test func rowsBecomeFavoritesInOrder() {
    let state = SelectionDrop.State(pinned: [pin("mail")], today: today(2))
    #expect(
      SelectionDrop.plan(rows: [.pin("mail"), .tab(2)], target: .favorites(1), state: state)
        == [.movePinToFavorites("mail", at: 1), .favorite(tab: 2, at: 2)])
  }
}

/// Where several rows dragged over the list would land.
struct SelectionDropPlaceTests {
  typealias Row = TabListDropPlace.Row

  private func place(_ rows: [Row], over row: Int?, _ fraction: CGFloat, _ dragged: TabListDropPlace.Dragged)
    -> TabListDropPlace
  {
    TabListDropPlace.place(rows: rows, over: row, fraction: fraction, leading: true, dragged: dragged, draggedRow: nil)
  }

  /// "A selection makes no split": the middle of a tab's row is the nearer
  /// place between rows.
  @Test func severalRowsMakeNoSplit() {
    let rows = [Row(kind: .pinnedTab), Row(kind: .boundary), Row(kind: .todayTab), Row(kind: .todayTab)]
    let dragged = TabListDropPlace.Dragged.several(folderHeight: 0, rows: [3])
    #expect(place(rows, over: 2, 0.4, dragged) == .gap(2))
    #expect(place(rows, over: 2, 0.6, dragged) == .gap(3))
    #expect(place(rows, over: 0, 0.5, dragged) == .gap(1))
    #expect(!TabListDropPlace.splits(dragged, onto: Row(kind: .todayTab)))
  }

  /// "A selection with a folder": nowhere below the divider, in a selected
  /// folder, or deeper than folders nest; without a folder, anywhere.
  @Test func rowsWithAFolderStayInThePinnedSection() {
    let rows = [
      Row(kind: .folder(listsItems: false)), Row(kind: .folder(listsItems: false, depth: 6)), Row(kind: .pinnedTab),
      Row(kind: .boundary), Row(kind: .todayTab),
    ]
    let folder = TabListDropPlace.Dragged.several(folderHeight: 2, rows: [0, 4])
    #expect(place(rows, over: 2, 0.9, folder) == .gap(3))
    #expect(place(rows, over: 3, 0.9, folder) == .nowhere)
    #expect(place(rows, over: 4, 0.2, folder) == .nowhere)
    #expect(place(rows, over: nil, 0, folder) == .nowhere)
    #expect(place(rows, over: 0, 0.5, folder) == .nowhere)
    #expect(place(rows, over: 1, 0.5, folder) == .nowhere)
    let tabs = TabListDropPlace.Dragged.several(folderHeight: 0, rows: [2, 4])
    #expect(place(rows, over: 1, 0.5, tabs) == .intoFolder(row: 1))
    #expect(place(rows, over: nil, 0, tabs) == .gap(5))
  }
}
