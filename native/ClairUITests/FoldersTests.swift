// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

// MARK: The rows (add-tab-folders design D4)

@MainActor
struct FolderRowsTests {
  /// An open pin is listed under a closed folder unless `listed` says not.
  private func pin(
    _ title: String, tab: TabID = ClairTabIDNone, listed: Bool? = nil, folder: FolderID? = nil
  ) -> FakePin {
    let open = tab == ClairTabIDNone ? nil : FakeTab(id: tab, title: title, pinID: title)
    return FakePin(
      id: title, url: "https://\(title.lowercased()).example/", title: title, tab: open, isListed: listed,
      folderID: folder)
  }

  private func folder(_ name: String, open: Bool = true, _ pins: [FakePin] = []) -> FakePinnedItem {
    FakePinnedItem(folder: FakeFolder(id: name, name: name, isOpen: open, pins: pins))
  }

  private func nest(_ name: String, open: Bool = true, _ items: FakePinnedItem...) -> FakePinnedItem {
    FakePinnedItem(folder: FakeFolder(id: name, name: name, isOpen: open, items: items))
  }

  private func item(_ title: String, tab: TabID = ClairTabIDNone, listed: Bool? = nil) -> FakePinnedItem {
    FakePinnedItem(pin: pin(title, tab: tab, listed: listed))
  }

  /// Folders nested `depth` deep, "1" to its number, with `items` in the
  /// innermost.
  private func nested(_ depth: Int, _ items: [FakePinnedItem]) -> FakePinnedItem {
    (1..<depth).reversed().reduce(
      FakePinnedItem(folder: FakeFolder(id: "\(depth)", name: "\(depth)", items: items))
    ) { inner, name in
      nest("\(name)", inner)
    }
  }

  private func titles(_ rows: [PinsLogic.PinnedRow]) -> [String] {
    rows.map { row in
      let indent = String(repeating: "  ", count: row.place.depth)
      switch row {
      case .pin(let pin, _): return indent + pin.title
      case .split(let split, _): return indent + split.pins.map(\.title).joined(separator: "|")
      case .folder(let folder, _): return indent + "[\(folder.name)]"
      }
    }
  }

  @Test func anOpenFolderListsItsTabsIndentedUnderIt() {
    let items = [FakePinnedItem(pin: pin("Mail")), folder("Docs", [pin("Spec"), pin("Plan")])]
    #expect(
      titles(PinsLogic.pinnedRows(items, collapsed: false, highlighted: ClairTabIDNone))
        == ["Mail", "[Docs]", "  Spec", "  Plan"])
  }

  @Test func aClosedFolderListsTheTabsTheEngineSays() {
    // Selected or not, as in Arc; an open one it doesn't list, or an unopened
    // one, isn't there.
    let items = [
      folder("Docs", open: false, [pin("Spec", tab: 5), pin("Plan"), pin("Memo", tab: 7, listed: false), pin("Note", tab: 6)])
    ]
    for highlighted in [ClairTabIDNone, 5] {
      #expect(
        titles(PinsLogic.pinnedRows(items, collapsed: false, highlighted: highlighted))
          == ["[Docs]", "  Spec", "  Note"])
    }
    let idle = [folder("Docs", open: false, [pin("Spec"), pin("Plan", tab: 3, listed: false)])]
    #expect(titles(PinsLogic.pinnedRows(idle, collapsed: false, highlighted: ClairTabIDNone)) == ["[Docs]"])
  }

  // MARK: Nested folders (nest-tab-folders D4, D5)

  private func rows(_ items: FakePinnedItem..., collapsed: Bool = false, highlighted: TabID = 5) -> [String] {
    titles(PinsLogic.pinnedRows(items, collapsed: collapsed, highlighted: highlighted))
  }

  @Test func anOpenFolderListsTheFoldersInIt() {
    #expect(
      rows(
        item("Mail"), nest("Docs", item("Spec"), nest("Drafts", item("Plan")), nest("Notes", open: false, item("Memo"))))
        == ["Mail", "[Docs]", "  Spec", "  [Drafts]", "    Plan", "  [Notes]"])
    // A closed folder in an open one lists its own.
    #expect(
      rows(nest("Docs", nest("Notes", open: false, item("Memo", tab: 5), item("Idea", tab: 6, listed: false))))
        == ["[Docs]", "  [Notes]", "    Memo"])
  }

  @Test func aClosedFolderListsTabsAtAnyDepthWithoutTheFoldersInIt() {
    let split = FakePinnedItem(
      split: FakePinnedSplit(id: "split", pins: [pin("News", tab: 8), pin("Feed", tab: 9)]))
    #expect(
      rows(
        nest(
          "Docs", open: false, item("Spec", tab: 5), nest("Drafts", item("Plan", tab: 6), item("Old", tab: 7, listed: false)),
          nest("Notes", open: false, split, item("Memo"))), item("Mail"))
        == ["[Docs]", "  Spec", "  Plan", "  News|Feed", "Mail"])
  }

  @Test func sevenDeep() {
    let items = [nested(7, [item("Plan", tab: 5)])]
    let rows = PinsLogic.pinnedRows(items, collapsed: false, highlighted: 5)
    #expect(rows.map(\.place.depth) == Array(0...7))
    #expect(rows.last?.place.parent?.folderID == "7")
    #expect(TabList.Item.pinned(rows[7]).indent == 112)
    #expect(PinsLogic.height(of: items[0].folder!) == 7)
    #expect(PinsLogic.allFolders(items).map(\.name) == (1...7).map(String.init))
    #expect(PinsLogic.path(toFolder: "3", in: items)?.map(\.name) == ["1", "2", "3"])
    #expect(PinsLogic.path(toFolder: "8", in: items) == nil)
    // A collapsed section lists the selected tab alone, as far in as any.
    let collapsed = PinsLogic.pinnedRows(items, collapsed: true, highlighted: 5)
    #expect(titles(collapsed) == ["Plan"])
    #expect(collapsed[0].place.parent?.folderID == "7")
  }

  @Test func aTabUnderAClosedFolderKeepsItsOwnFolder() {
    let items = [nest("Docs", open: false, nest("Drafts", item("Plan", tab: 5)))]
    let row = PinsLogic.pinnedRows(items, collapsed: false, highlighted: 5)[1]
    #expect(row.place.under.map(\.folderID) == ["Docs"])
    #expect(row.place.parent?.folderID == "Drafts")
  }

  @Test func theTabCommandsCountNestedRows() {
    let items = [nest("Docs", item("S"), nest("Drafts", item("T", tab: 5)))]
    #expect(
      PinsLogic.commandRows(items: items, highlighted: ClairTabIDNone, today: []) == [.pin("S"), .pin("T")])
    let closed = [nest("Docs", open: false, item("S"), nest("Drafts", item("T", tab: 5, listed: false)))]
    #expect(PinsLogic.commandRows(items: closed, highlighted: ClairTabIDNone, today: []).isEmpty)
  }

  @Test func anEmptyFolderListsItsRowAlone() {
    for open in [true, false] {
      #expect(titles(PinsLogic.pinnedRows([folder("Ideas", open: open)], collapsed: false, highlighted: 1)) == ["[Ideas]"])
    }
  }

  @Test func aCollapsedSectionListsOnlyTheActiveRowWithoutItsFolder() {
    let items = [FakePinnedItem(pin: pin("Mail")), folder("Docs", [pin("Spec", tab: 5)])]
    #expect(titles(PinsLogic.pinnedRows(items, collapsed: true, highlighted: 5)) == ["Spec"])
    #expect(PinsLogic.pinnedRows(items, collapsed: true, highlighted: ClairTabIDNone).isEmpty)
    // Folders alone still offer the chevron.
    #expect(PinsLogic.offersCollapse(pinCount: [folder("Ideas")].count, collapsed: false))
  }

  @Test func theIconShowsOpenClosedAndOpenTabs() {
    let open = FakeFolder(id: "a", name: "A", isOpen: true, pins: [pin("Spec", tab: 3)])
    let closed = FakeFolder(id: "b", name: "B", isOpen: false, pins: [pin("Spec")])
    let busy = FakeFolder(id: "c", name: "C", isOpen: false, pins: [pin("Plan"), pin("Spec", tab: 3)])
    #expect(PinsLogic.folderIcon(open) == .open)
    #expect(PinsLogic.folderIcon(closed) == .closed)
    #expect(PinsLogic.folderIcon(busy) == .closedWithOpenTabs)
    // One it doesn't list shows nothing; one deeper in does.
    let unlisted = FakeFolder(id: "d", name: "D", isOpen: false, pins: [pin("Spec", tab: 3, listed: false)])
    #expect(PinsLogic.folderIcon(unlisted) == .closed)
    let outer = FakeFolder(id: "e", name: "E", isOpen: false, items: [nest("F", item("Plan", tab: 4))])
    #expect(PinsLogic.folderIcon(outer) == .closedWithOpenTabs)
  }

  @Test func closeThisFolderShowsOnHoverWhileAClosedFolderListsATab() {
    let busy = FakeFolder(id: "c", name: "C", isOpen: false, pins: [pin("Spec", tab: 3)])
    let open = FakeFolder(id: "c", name: "C", isOpen: true, pins: [pin("Spec", tab: 3)])
    let idle = FakeFolder(id: "d", name: "D", isOpen: false, pins: [pin("Spec"), pin("Plan", tab: 4, listed: false)])
    #expect(PinsLogic.showsCloseFolder(busy, isHovered: true))
    #expect(!PinsLogic.showsCloseFolder(busy, isHovered: false))
    #expect(!PinsLogic.showsCloseFolder(open, isHovered: true))
    #expect(!PinsLogic.showsCloseFolder(idle, isHovered: true))
    #expect(PinsLogic.closeFolderHelp == "Close This Folder")
  }

  @Test func theTabCommandsSkipAClosedFoldersTabs() {
    let items = [FakePinnedItem(pin: pin("P")), folder("Docs", open: false, [pin("S")])]
    let today = [FakeTab(id: 10, title: "X")]
    #expect(PinsLogic.commandRows(items: items, highlighted: ClairTabIDNone, today: today) == [.pin("P"), .tab(10)])
    let open = [FakePinnedItem(pin: pin("P")), folder("Docs", [pin("S")])]
    #expect(
      PinsLogic.commandRows(items: open, highlighted: ClairTabIDNone, today: today) == [.pin("P"), .pin("S"), .tab(10)])
  }

  // MARK: Gaps (D4)

  /// P; F open with a, b; G closed with c and e open, d not; H open and
  /// empty; Q.
  private var sample: [any ClairPinnedItem] {
    [
      FakePinnedItem(pin: pin("P")),
      folder("F", [pin("a", folder: "F"), pin("b", folder: "F")]),
      folder("G", open: false, [pin("c", tab: 9, folder: "G"), pin("d", folder: "G"), pin("e", tab: 10, folder: "G")]),
      folder("H"),
      FakePinnedItem(pin: pin("Q")),
    ]
  }

  private func drop(_ destination: Int, moving: Int? = nil, collapsed: Bool = false) -> PinsLogic.ListDrop? {
    let items = sample
    let rows = PinsLogic.pinnedRows(items, collapsed: collapsed, highlighted: 9)
    return PinsLogic.listDrop(
      destination: destination, rows: rows, items: items, collapsed: collapsed, boundaryCount: 1, today: [],
      movingPinnedRow: moving)
  }

  @Test func gapsAroundFoldersLandInsideOrAfterThem() {
    #expect(titles(PinsLogic.pinnedRows(sample, collapsed: false, highlighted: 9)) == [
      "P", "[F]", "  a", "  b", "[G]", "  c", "  e", "[H]", "Q",
    ])
    #expect(drop(0) == .pinned(0))
    #expect(drop(1) == .pinned(1))
    // Under an open folder's row, between its tabs and below its last.
    #expect(drop(2) == .folder("F", 0))
    #expect(drop(3) == .folder("F", 1))
    #expect(drop(4) == .folder("F", 2))
    // Under a closed folder's row is before the first tab it lists; under
    // each of those is right after it, before any it doesn't list.
    #expect(drop(5) == .folder("G", 0))
    #expect(drop(6) == .folder("G", 1))
    #expect(drop(7) == .folder("G", 3))
    // Under an open, empty folder's row: after it.
    #expect(drop(8) == .pinned(4))
    #expect(drop(9) == .pinned(5))
  }

  @Test func aLiftedRowNoLongerCounts() {
    // P after F's row: first in F.
    #expect(drop(2, moving: 0) == .folder("F", 0))
    // b moved above a.
    #expect(drop(2, moving: 3) == .folder("F", 0))
    // a moved out to the top.
    #expect(drop(0, moving: 2) == .pinned(0))
    // F moved to the end: after Q, among the items without F.
    #expect(drop(9, moving: 1) == .pinned(4))
    // a below b, and b below itself, where it is.
    #expect(drop(4, moving: 2) == .folder("F", 1))
    #expect(drop(4, moving: 3) == .folder("F", 1))
    // Q below itself.
    #expect(drop(9, moving: 8) == .pinned(4))
    // F among its own rows: nowhere.
    for gap in 2...4 { #expect(drop(gap, moving: 1) == nil) }
  }

  @Test func aCollapsedSectionDropsBeforeTheActiveRowOrAtTheEnd() {
    #expect(drop(0, collapsed: true) == .folder("G", 0))
    #expect(drop(1, collapsed: true) == .pinned(5))
  }

  // MARK: Gaps around nested folders (nest-tab-folders D6)

  /// Where a drop at each gap of `items` goes, moving the row `moving`.
  private func drops(_ items: [FakePinnedItem], moving: String? = nil) -> [PinsLogic.ListDrop?] {
    let rows = PinsLogic.pinnedRows(items, collapsed: false, highlighted: ClairTabIDNone)
    let row = moving.flatMap { id in rows.firstIndex { $0.itemID == id } }
    return (0...rows.count).map { gap in
      PinsLogic.listDrop(
        destination: gap, rows: rows, items: items, boundaryCount: 1, today: [], movingPinnedRow: row)
    }
  }

  @Test func aDropBelowTheLastRowGoesInTheInnermostFolder() {
    // "Docs" ends with "Drafts", which ends with "Plan".
    let items = [nest("Docs", item("Spec"), nest("Drafts", item("Plan"))), item("Mail")]
    #expect(
      drops(items)
        == [.pinned(0), .folder("Docs", 0), .folder("Docs", 1), .folder("Drafts", 0), .folder("Drafts", 1), .pinned(2)])
  }

  @Test func aDropBelowAFolderThatListsNothingGoesAfterIt() {
    for drafts in [nest("Drafts"), nest("Drafts", open: false, item("Plan", tab: 5, listed: false))] {
      let items = [nest("Docs", item("Spec"), drafts), item("Mail")]
      #expect(drops(items)[3] == .folder("Docs", 2))
    }
  }

  @Test func aDropUnderAClosedFoldersTabGoesInThatTabsFolder() {
    let items = [nest("Docs", open: false, item("Spec"), nest("Drafts", item("Old"), item("Plan", tab: 5)))]
    // Under the row of "Docs": just before "Plan", in "Drafts".
    #expect(drops(items) == [.pinned(0), .folder("Drafts", 1), .folder("Drafts", 2)])
  }

  @Test func aDraggedFolderLeavesWithItsRows() {
    let items = [
      item("Mail"), nest("Docs", item("Spec"), nest("Drafts", item("Plan"))), nest("Trip", item("Rome")), item("Last"),
    ]
    // Mail, [Docs], Spec, [Drafts], Plan, [Trip], Rome, Last.
    #expect(
      drops(items, moving: "Docs")
        == [
          .pinned(0), .pinned(1), nil, nil, nil, nil, .folder("Trip", 0), .folder("Trip", 1), .pinned(3),
        ])
    #expect(
      drops(items, moving: "Drafts")
        == [
          .pinned(0), .pinned(1), .folder("Docs", 0), .folder("Docs", 1), nil, nil, .folder("Trip", 0),
          .folder("Trip", 1), .pinned(4),
        ])
    // Without rows of its own, below itself is where it is.
    let closed = [nest("Docs", open: false, item("Spec")), item("Mail")]
    #expect(drops(closed, moving: "Docs") == [.pinned(0), .pinned(0), .pinned(1)])
    // And it never goes to Today.
    #expect(
      PinsLogic.listDrop(
        destination: 3, rows: PinsLogic.pinnedRows(closed, collapsed: false, highlighted: ClairTabIDNone),
        items: closed, boundaryCount: 1, today: [], movingPinnedRow: 0) == nil)
  }

  @Test func aFolderGoesNoDeeperThanSeven() {
    // "1" to "6", the sixth holding two tabs, then "Trip" with "Flights".
    let items = [nested(6, [item("A"), item("B")]), nest("Trip", nest("Flights"))]
    let trip = drops(items, moving: "Trip")
    // Under "5", before "6", it's sixth and "Flights" seventh; in "6" it
    // doesn't fit.
    #expect(trip[5] == .folder("5", 0))
    #expect(Array(trip[6...8]) == [nil, nil, nil])
    // "Flights" alone does.
    #expect(Array(drops(items, moving: "Flights")[6...8]) == [.folder("6", 0), .folder("6", 1), .folder("6", 2)])
    // Six folders fit in one, not in the second of two, nor in Today.
    let outer = items[0].folder!
    #expect(PinsLogic.fits(outer, at: .folder("Trip", 0), in: items))
    #expect(!PinsLogic.fits(outer, at: .folder("Flights", 0), in: items))
    #expect(!PinsLogic.fits(outer, at: .today(0), in: items))
  }

  /// Four deep, so only its being inside itself keeps it out.
  @Test func aFolderNeverGoesIntoItself() {
    let items = [nest("Docs", nest("Drafts"))]
    let docs = items[0].folder!
    #expect(!PinsLogic.fits(docs, at: .folder("Drafts", 0), in: items))
    #expect(!PinsLogic.fits(docs, at: .folder("Docs", 0), in: items))
  }

  @Test func aFoldersDragCarriesItsID() {
    #expect(SidebarDragItem(payload: SidebarDragItem.folder("f-1").payload) == .folder("f-1"))
    #expect(SidebarDragItem.folder("f-1").isFolder && !SidebarDragItem.pin("p").isFolder)
  }
}

// MARK: Menus and dialogs (add-tab-folders design D6, D7, D10)

@MainActor
struct FolderMenuTests {
  @Test func thePlusMenuOffersNewFolderAfterNewSpace() {
    #expect(SpacesLogic.plusMenu(showsSpaces: true) == [.newSpace, .newFolder, .divider, .newTab])
    #expect(SpacesLogic.plusMenu(showsSpaces: false) == [.newTab])
  }

  @Test func theFolderMenuOffersMoveToSpaceWithTwoSpaces() {
    let titles = { (canMove: Bool) in
      PinsLogic.folderMenu(name: "Docs", canNest: true, canMoveToSpace: canMove).map { $0?.title }
    }
    let first = ["New Nested Folder…", "Turn “Docs” into Space", nil, "Rename…", nil, "Duplicate"]
    #expect(titles(true) == first + ["Move to Space", nil, "Delete"])
    #expect(titles(false) == first + [nil, "Delete"])
  }

  @Test func newNestedFolderIsDisabledAtTheLimit() {
    let folder = FakeFolder(id: "docs", name: "Docs")
    let entry = { (canNest: Bool) in
      FolderMenus.items(folder: folder, canNest: canNest, moveTargets: [], actions: nil).first
    }
    guard case .action("New Nested Folder…", _) = entry(true) else { Issue.record("not offered"); return }
    guard case .disabled("New Nested Folder…") = entry(false) else { Issue.record("not disabled"); return }
  }

  @Test func aFoldersNameKeepsItsOwnWhenEmptied() {
    #expect(PinsLogic.folderNameChange(draft: " Trip ", current: "Untitled") == .rename("Trip"))
    #expect(PinsLogic.folderNameChange(draft: "  ", current: "Untitled") == .unchanged)
    #expect(PinsLogic.folderNameChange(draft: "Untitled", current: "Untitled") == .unchanged)
  }

  @Test func newFolderIsTheTabsMenusItemAfterThePinItems() {
    let titles = TabsMenu().menu.items.map(\.title)
    #expect(Array(titles.prefix(3)) == ["Pin Tab", "Pin to Favorites", "New Folder…"])
    #expect(PinsLogic.title(of: .newFolder, in: PinsLogic.MenuState()) == "New Folder…")
    // Disabled in incognito and guest windows.
    #expect(!PinsLogic.isEnabled(.newFolder, in: PinsLogic.MenuState(showsPins: false)))
    #expect(PinsLogic.isEnabled(.newFolder, in: PinsLogic.MenuState()))
  }

  @Test func theNewFolderDialogNeedsAName() throws {
    let state = ProfileNameState()
    var page = PinDialogs.newFolderPage(state: state)
    #expect(page.title == "New Folder…")
    #expect(page.buttons.map(\.title) == ["Cancel", "Create"])
    #expect(page.buttons.last?.isEnabled == false)
    state.text = "  "
    page = PinDialogs.newFolderPage(state: state)
    #expect(page.buttons.last?.isEnabled == false)
    state.text = "Inbox"
    page = PinDialogs.newFolderPage(state: state)
    #expect(page.buttons.last?.isEnabled == true)
  }

  @Test func theDeleteConfirmationIsWordedForClair() {
    let page = PinDialogs.deleteFolderPage(name: "Inbox")
    #expect(page.title == "Delete your “Inbox” folder?")
    #expect(page.message == "Deleting this folder removes the tabs inside it.")
    #expect(page.buttons.map(\.title) == ["Cancel", "Delete Folder"])
    #expect(page.buttons.last?.role == .destructive)
  }

  @Test func aSpaceWithFoldersAsksBeforeDeleting() {
    #expect(SpacesLogic.deletionNeedsConfirmation(tabCount: 0, folderCount: 1))
    #expect(!SpacesLogic.deletionNeedsConfirmation(tabCount: 0, folderCount: 0))
    #expect(SpacesLogic.deletionMessage(tabCount: 0, folderCount: 1) == "Deleting it removes its folder.")
    #expect(SpacesLogic.deletionMessage(tabCount: 0, folderCount: 2) == "Deleting it removes its 2 folders.")
    #expect(SpacesLogic.deletionMessage(tabCount: 2, folderCount: 1) == "Deleting it closes its 2 tabs and removes its folder.")
  }
}

// MARK: The window (add-tab-folders design D4, D6 to D8, D10, D11)

@MainActor
struct FolderWindowTests {
  @Test func newFolderAddsUntitledLastWithItsNameInAField() {
    let w = PinWindow()
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.host.addPin(url: "https://docs.example/", title: "Docs")
    w.controller.newFolder()
    let folder = w.model.pinnedItems.last?.folder
    #expect(folder?.name == "Untitled")
    #expect(folder?.isOpen == true)
    #expect(w.model.pinnedItems.count == 3)
    #expect(w.model.renaming?.row == .folder(folder?.folderID ?? ""))
    #expect(w.model.renaming?.selectsAll == true)
    // Return keeps the name.
    w.controller.endRenaming(.folder(folder?.folderID ?? ""), change: .rename("Trip"))
    #expect(w.model.pinnedItems.last?.folder?.name == "Trip")
    #expect(w.model.renaming == nil)
  }

  /// nest-tab-folders D8.
  @Test func newNestedFolderOpensTheFolderAndAddsOneLast() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    w.host.setFolder(docs, open: false)
    w.controller.newNestedFolder(in: docs)
    let outer = w.model.pinnedItems.first?.folder
    #expect(outer?.isOpen == true)
    #expect(outer?.items.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Spec", "Untitled"])
    let nested = outer?.items.last?.folder
    #expect(nested?.isOpen == true)
    #expect(nested?.parentFolderID == docs)
    #expect(w.model.renaming == RowRename(row: .folder(nested?.folderID ?? ""), selectsAll: true, caret: nil)
      || w.model.renaming?.row == .folder(nested?.folderID ?? ""))
    w.controller.endRenaming(.folder(nested?.folderID ?? ""), change: .rename("Drafts"))
    #expect(w.model.pinnedItems.first?.folder?.items.last?.folder?.name == "Drafts")
    // Closing the outer folder ends a rename in it.
    w.controller.newNestedFolder(in: nested?.folderID ?? "")
    #expect(w.model.renaming != nil)
    w.host.setFolder(docs, open: false)
    #expect(w.model.renaming == nil)
  }

  /// The menu of the seventh folder, and the store, refuse an eighth.
  @Test func foldersNestSevenDeep() {
    let w = PinWindow()
    var folder = w.host.addFolder("1")
    for name in 2...7 { folder = w.host.addFolder("\(name)", in: folder) }
    #expect(w.model.spaces.folders(inSpace: FakeHost.homeID).map(\.name) == (1...7).map(String.init))
    w.controller.newNestedFolder(in: folder)
    #expect(w.model.spaces.folders(inSpace: FakeHost.homeID).count == 7)
    #expect(w.model.renaming == nil)
    let trip = w.host.addFolder("Trip")
    w.controller.drop(.folder(trip), on: .folder(folder, 0))
    #expect(w.model.pinnedItems.last?.folder?.folderID == trip)
  }

  @Test func escapeKeepsUntitled() {
    let w = PinWindow()
    w.controller.newFolder()
    let folderID = w.model.pinnedItems.last?.folder?.folderID ?? ""
    w.controller.endRenaming(.folder(folderID), change: .unchanged)
    #expect(w.model.pinnedItems.last?.folder?.name == "Untitled")
  }

  @Test func newFolderGoesLastWhateverIsSelected() {
    let w = PinWindow()
    let a = w.browser.addTab(title: "A", url: "https://a.example/")
    w.controller.pin(tab: a.tabID)
    w.host.addPin(url: "https://b.example/", title: "B")
    w.host.addPin(url: "https://c.example/", title: "C")
    w.controller.newFolder()
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["A", "B", "C", "Untitled"])
  }

  @Test func tabsNewFolderAsksForTheName() throws {
    let w = PinWindow()
    w.controller.perform(.newFolder)
    let dialog = try #require(w.controller.dialogs.showing)
    #expect(dialog.page.title == "New Folder…")
    let state = try #require(PinDialogs.nameState(of: dialog))
    state.text = "Inbox"
    #expect(dialog.page.buttons.last?.isEnabled == true)
    dialog.answer(.accepted)
    #expect(w.model.pinnedItems.last?.folder?.name == "Inbox")
    #expect(w.model.pinnedItems.last?.folder?.isOpen == true)
    // No name field follows.
    #expect(w.model.renaming == nil)
  }

  @Test func cancellingTheDialogAddsNothing() throws {
    let w = PinWindow()
    w.controller.perform(.newFolder)
    try #require(w.controller.dialogs.showing).answer(.cancelled)
    #expect(w.model.pinnedItems.isEmpty)
  }

  @Test func aClickOpensAndClosesAFolder() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.controller.toggleFolder(docs)
    #expect(w.model.pinnedItems.first?.folder?.isOpen == false)
    w.controller.toggleFolder(docs)
    #expect(w.model.pinnedItems.first?.folder?.isOpen == true)
  }

  @Test func dropsLandInFolders() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    let tab = w.browser.addTab(title: "Plan", url: "https://plan.example/")
    // A Today tab on the folder's row: its first tab.
    w.controller.drop(.tab(tab.tabID), on: .folder(docs, 0))
    #expect(w.model.pinnedItems.first?.folder.map { PinsLogic.pins(of: $0).map(\.title) } == ["Plan", "Spec"])
    // A favorite on the folder's row leaves the grid.
    let calendar = w.host.addPin(url: "https://cal.example/", title: "Calendar", inSpace: nil)
    w.controller.drop(.pin(calendar), on: .folder(docs, 0))
    #expect(w.model.favorites.isEmpty)
    #expect(w.model.pinnedItems.first?.folder.flatMap { PinsLogic.pins(of: $0).first }?.title == "Calendar")
    // A tab dragged out above the folder.
    let spec = w.model.pins.first { $0.title == "Spec" }?.pinID ?? ""
    w.controller.drop(.pin(spec), on: .pinned(0))
    #expect(w.model.pinnedItems.first?.pin?.title == "Spec")
    // The folder below the divider, or into itself, stays.
    let other = w.host.addFolder("Other")
    w.controller.drop(.folder(docs), on: .today(0))
    w.controller.drop(.folder(docs), on: .folder(docs, 0))
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Spec", "Docs", "Other"])
    // Reordered at the top level.
    w.controller.drop(.folder(other), on: .pinned(0))
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Other", "Spec", "Docs"])
    // Into another folder, with everything in it, and out again.
    w.controller.drop(.folder(docs), on: .folder(other, 0))
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Other", "Spec"])
    let nested = w.model.pinnedItems.first?.folder?.items.first?.folder
    #expect(nested?.folderID == docs)
    #expect(nested.map { PinsLogic.pins(of: $0).map(\.title) } == ["Calendar", "Plan"])
    w.controller.drop(.folder(docs), on: .pinned(0))
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Docs", "Other", "Spec"])
  }

  @Test func deletingAnEmptyFolderDoesntAsk() {
    let w = PinWindow()
    let ideas = w.host.addFolder("Ideas")
    w.controller.deleteFolder(ideas)
    #expect(w.controller.dialogs.showing == nil)
    #expect(w.model.pinnedItems.isEmpty)
  }

  /// nest-tab-folders: a tab at any depth asks, folders alone don't.
  @Test func deletingNestedFoldersAsksOnlyForTabs() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    let drafts = w.host.addFolder("Drafts", in: docs)
    w.controller.deleteFolder(docs)
    #expect(w.controller.dialogs.showing == nil)
    #expect(w.model.pinnedItems.isEmpty)
    w.host.restoreRemovedFolder()
    #expect(w.model.pinnedItems.first?.folder?.items.first?.folder?.folderID == drafts)
    w.host.addPin(url: "https://plan.example/", title: "Plan", folder: drafts)
    w.controller.deleteFolder(docs)
    try #require(w.controller.dialogs.showing).answer(.accepted)
    #expect(w.model.pinnedItems.isEmpty)
  }

  /// nest-tab-folders D10: only what a window shows stays under a folder that
  /// closes, and one shown since joins it.
  @Test func aFolderThatClosesListsTheShownTab() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    let spec = w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    let plan = w.host.addPin(url: "https://plan.example/", title: "Plan", folder: docs)
    let mail = w.browser.addTab(title: "Mail")
    w.controller.openPin(plan)
    w.controller.openPin(spec)
    let listed = {
      PinsLogic.pinnedRows(w.model.pinnedItems, collapsed: false, highlighted: ClairTabIDNone).compactMap { $0.pin?.title }
    }
    w.controller.toggleFolder(docs)
    #expect(listed() == ["Spec"])
    w.browser.activate(tab: mail.tabID)
    #expect(listed() == ["Spec"])
    w.controller.openPin(plan)
    #expect(listed() == ["Spec", "Plan"])
    // Closed again from another tab, it lists nothing.
    w.browser.activate(tab: mail.tabID)
    w.controller.toggleFolder(docs)
    w.controller.toggleFolder(docs)
    #expect(listed().isEmpty)
    #expect(w.host.boundTab(of: spec) != nil)
    w.controller.openPin(plan)
    // Close This Folder closes the page it lists alone.
    w.controller.closeTabs(inFolder: docs)
    #expect(w.host.boundTab(of: plan) == nil)
    #expect(w.host.boundTab(of: spec) != nil)
  }

  /// Each closed folder has its own listing: one that closes around another
  /// and opens again leaves it as it was.
  @Test func anOuterFolderLeavesWhatAClosedOneInItLists() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    let drafts = w.host.addFolder("Drafts", in: docs, open: false)
    let plan = w.host.addPin(url: "https://plan.example/", title: "Plan", folder: drafts)
    let mail = w.browser.addTab(title: "Mail")
    let listed = {
      PinsLogic.pinnedRows(w.model.pinnedItems, collapsed: false, highlighted: ClairTabIDNone).map(\.itemID)
    }
    w.controller.openPin(plan)
    w.browser.activate(tab: mail.tabID)
    #expect(listed() == [docs, drafts, plan])
    w.controller.toggleFolder(docs)
    #expect(listed() == [docs])
    w.controller.toggleFolder(docs)
    #expect(listed() == [docs, drafts, plan])
  }

  /// Close This Folder on an open pinned split closes both its pages and
  /// keeps the split.
  @Test func closeThisFolderKeepsAPinnedSplitWhole() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    let pins = w.host.addSplit(("https://a.example/", "A"), ("https://b.example/", "B"), folder: docs)
    w.controller.openPin(pins[0])
    w.controller.toggleFolder(docs)
    w.controller.closeTabs(inFolder: docs)
    #expect(pins.allSatisfy { w.host.boundTab(of: $0) == nil })
    let split = try #require(w.model.pinnedItems.first?.folder?.items.first?.split)
    #expect(split.pins.map(\.pinID) == pins)
  }

  /// A tab that plays in a closed folder is listed while it does.
  @Test func aPlayingTabIsListedWhileItPlays() throws {
    let w = PinWindow()
    let music = w.host.addFolder("Music")
    let song = w.host.addPin(url: "https://song.example/", title: "Song", folder: music)
    let mail = w.browser.addTab(title: "Mail")
    w.controller.openPin(song)
    w.browser.activate(tab: mail.tabID)
    w.controller.toggleFolder(music)
    let count = { PinsLogic.pinnedRows(w.model.pinnedItems, collapsed: false, highlighted: ClairTabIDNone).count }
    #expect(count() == 1)
    let tab = try #require(w.host.boundTab(of: song))
    w.host.replace(tab.with(isAudible: true))
    #expect(count() == 2)
    w.host.replace(tab.with(isAudible: false))
    #expect(count() == 1)
  }

  @Test func deletingAFolderWithTabsAsksFirst() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    w.controller.deleteFolder(docs)
    let dialog = try #require(w.controller.dialogs.showing)
    #expect(dialog.page.title == "Delete your “Docs” folder?")
    dialog.answer(.cancelled)
    #expect(w.model.pinnedItems.count == 1)
    w.controller.deleteFolder(docs)
    try #require(w.controller.dialogs.showing).answer(.accepted)
    #expect(w.model.pinnedItems.isEmpty)
    // Restore Last Closed Tab brings it back with its tab.
    w.host.restoreRemovedFolder()
    #expect(w.model.pinnedItems.first?.folder.map { PinsLogic.pins(of: $0).map(\.title) } == ["Spec"])
  }

  @Test func duplicateAddsACopyRightAfter() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.controller.duplicateFolder(docs)
    #expect(w.model.pinnedItems.map { $0.pin?.title ?? $0.folder?.name ?? "" } == ["Docs", "Docs", "Mail"])
    #expect(w.model.pinnedItems[1].folder.map { PinsLogic.pins(of: $0).map(\.title) } == ["Spec"])
    #expect(w.model.pinnedItems[1].folder?.isOpen == false)
  }

  /// nest-tab-folders: everything in the folder comes along.
  @Test func nestedFoldersComeAlong() {
    let w = PinWindow()
    let work = w.host.addSpaces("Work")[0]
    let docs = w.host.addFolder("Docs")
    let drafts = w.host.addFolder("Drafts", in: docs)
    w.host.addPin(url: "https://plan.example/", title: "Plan", folder: drafts)
    w.controller.duplicateFolder(docs)
    let copy = w.model.pinnedItems[1].folder?.items.first?.folder
    #expect(copy?.name == "Drafts" && copy?.isOpen == false && copy?.folderID != drafts)
    #expect(copy.map { PinsLogic.pins(of: $0).map(\.title) } == ["Plan"])
    w.controller.moveFolder(drafts, toSpace: work)
    #expect(w.model.pinnedItems[0].folder?.items.isEmpty == true)
    #expect(w.host.pinnedItems(inSpace: work).first?.folder.map { PinsLogic.pins(of: $0).map(\.title) } == ["Plan"])
    let copied = w.model.pinnedItems[1].folder?.folderID ?? ""
    w.controller.turnFolderIntoSpace(copied)
    #expect(w.model.shownSpace?.name == "Docs")
    #expect(w.model.pinnedItems.map { $0.folder?.name } == ["Drafts"])
    #expect(w.pinTitles == ["Plan"])
  }

  @Test func movingAFolderShowsTheNotice() {
    let w = PinWindow()
    let work = w.host.addSpaces("Work")[0]
    let docs = w.host.addFolder("Docs")
    w.controller.moveFolder(docs, toSpace: work)
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.host.folderRecords(inSpace: work).map(\.name) == ["Docs"])
    #expect(w.model.notice.notice?.text == "Folder was moved to Work")
  }

  @Test func turningAFolderIntoASpaceShowsIt() {
    let w = PinWindow()
    let trip = w.host.addFolder("Trip")
    w.host.addPin(url: "https://flights.example/", title: "Flights", folder: trip)
    w.host.addPin(url: "https://hotels.example/", title: "Hotels", folder: trip)
    w.controller.turnFolderIntoSpace(trip)
    #expect(w.host.spaces.last?.name == "Trip")
    #expect(w.model.shownSpace?.name == "Trip")
    #expect(w.pinTitles == ["Flights", "Hotels"])
    #expect(w.host.folderRecords(inSpace: FakeHost.homeID).isEmpty)
  }

  @Test func theSidebarsOwnMenuOffersTheHeadersItems() throws {
    let w = PinWindow()
    let space = try #require(w.model.shownSpace)
    let titles = SpaceHeaderView.menuItems(for: space, model: w.model, actions: w.controller).map(\.title)
    #expect(titles == SpacesLogic.headerMenu(spaceCount: 1, hasIcon: space.icon != nil).map { $0?.title })
    #expect(titles.contains("New Folder"))
  }

  @Test func deletingASpaceWithAnEmptyFolderAsks() throws {
    let w = PinWindow()
    let work = w.host.addSpaces("Work")[0]
    w.host.addFolder("Ideas", inSpace: work)
    _ = w.model.spaces.pinnedItems(inSpace: work)
    w.controller.deleteSpace(work)
    let dialog = try #require(w.controller.dialogs.showing)
    #expect(dialog.page.message == "Deleting it removes its folder.")
    dialog.answer(.accepted)
    #expect(w.host.spaces.count == 1)
    #expect(w.host.folderRecords(inSpace: work).isEmpty)
  }
}
