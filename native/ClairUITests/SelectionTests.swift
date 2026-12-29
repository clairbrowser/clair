// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

extension PinWindow {
  /// Adds Today tabs titled `titles`, listed in that order after the ones
  /// there, the first active unless `active` names another.
  @discardableResult
  func addToday(_ titles: String..., active: String? = nil) -> [String: FakeTab] {
    let start = TabListLogic.rows(model.tabs).count
    var tabs: [String: FakeTab] = [:]
    for (index, title) in titles.enumerated() {
      tabs[title] = browser.addTab(
        title: title, url: "https://\(title.lowercased()).example/", at: start + index, activate: false)
    }
    if let tab = tabs[active ?? titles[0]] { browser.activate(tab: tab.tabID) }
    return tabs
  }

  var favoriteTitles: [String] { model.favorites.map(\.title) }
  var selectedTitles: [String] {
    model.selectedRowItems.map { row in
      switch row {
      case .tab(let tab): tab.title
      case .todaySplit(let leading, _): leading.title
      case .pin(let pin, _): pin.title
      case .pinnedSplit(let split, _): split.pins.first?.title ?? ""
      case .folder(let folder): folder.name
      }
    }
  }

  func select(_ rows: SidebarDragItem...) {
    for row in rows { model.toggleSelection(of: row) }
  }

  /// Selects `rows`, as the window they're dragged in has them, and drops
  /// them: a window takes only its own selection.
  func dropSelected(_ rows: [SidebarDragItem], on target: SidebarDropTarget) {
    model.endSelection()
    for row in rows { model.toggleSelection(of: row) }
    controller.drop(.rows(rows), on: target)
  }
}

/// The menu of rows selected together (tab-selection spec, "The menu of
/// selected tabs", "The menu of a selection with a folder" and "Selections in
/// incognito and guest windows").
struct SelectionMenuTests {
  private func commands(_ state: PinsLogic.SelectionMenuState) -> [PinsLogic.MenuCommand?] {
    PinsLogic.selectionMenu(state).map { $0?.command }
  }

  private let todayTabs = PinsLogic.SelectionMenuState(count: 3, allToday: true, sound: .playing)

  @Test func threeTodayTabs() {
    let menu = PinsLogic.selectionMenu(todayTabs)
    #expect(
      menu.map { $0?.command } == [
        .copyLink, .pin, nil, .mute, .duplicate, .moveTo, .newFolderWithItems, nil, .closeTab,
      ])
    // The new wording, with the count in the catalog's plural form.
    #expect(
      menu.map { $0?.title } == [
        "Copy Links", "Pin Tabs", nil, "Mute", "Duplicate", "Move to", "New Folder with 3 Items", nil, "Close Tabs",
      ])
    #expect(menu.allSatisfy { $0?.isEnabled ?? true })
  }

  /// "Pinned tabs" and "Pinned and Today tabs".
  @Test func theLastItemFollowsWhatIsSelected() {
    let pinned = PinsLogic.selectionMenu(PinsLogic.SelectionMenuState(count: 2, allPinned: true, sound: .playing))
    #expect(
      pinned.map { $0?.command } == [
        .copyLink, nil, .mute, .duplicate, .moveTo, .newFolderWithItems, nil, .remove,
      ])
    #expect(pinned.last??.title == "Remove Pins")
    let mixed = PinsLogic.SelectionMenuState(count: 2, sound: .playing)
    #expect(
      commands(mixed) == [.copyLink, nil, .mute, .duplicate, .moveTo, .newFolderWithItems, nil, .closeTab])
  }

  /// "A folder and a tab", "One Space" and "Too deep".
  @Test func aSelectionWithAFolder() {
    var state = PinsLogic.SelectionMenuState(count: 2, tallestFolder: 1, canMoveToSpace: true)
    #expect(commands(state) == [.copyLink, nil, .moveTo, .newFolderWithItems, nil, .remove])
    #expect(PinsLogic.selectionMenu(state).last??.title == "Remove")
    #expect(PinsLogic.selectionMenu(state)[3]?.isEnabled == true)
    state.tallestFolder = Int(ClairMaxFolderDepth)
    #expect(PinsLogic.selectionMenu(state)[3]?.isEnabled == false)
    state.canMoveToSpace = false
    #expect(commands(state) == [.copyLink, nil, .newFolderWithItems, nil, .remove])
  }

  @Test func anIncognitoWindowsMenuHasNoPinFolderOrMoveItem() {
    var state = todayTabs
    state.showsPins = false
    #expect(commands(state) == [.copyLink, nil, .mute, .duplicate, nil, .closeTab])
  }
}

/// Rows selected together in a window: dropping them, their menu's commands
/// and closing them.
@MainActor
struct SelectionCommandTests {
  private func titles(_ items: [any ClairPinnedItem]) -> [String] {
    items.map { $0.pin?.title ?? $0.folder?.name ?? $0.split?.pins.first?.title ?? "" }
  }

  /// "Among Today tabs" and "Picked in another order".
  @Test func todayTabsLandTogetherInTheListsOrder() {
    let w = PinWindow()
    let tabs = w.addToday("A", "B", "C", "D", "E", "F", "G")
    w.select(.tab(tabs["E"]!.tabID), .tab(tabs["C"]!.tabID))
    #expect(w.selectedTitles == ["A", "C", "E"])
    w.controller.drop(.rows(w.model.selectedRows), on: .today(6))
    #expect(w.todayTitles == ["B", "D", "F", "A", "C", "E", "G"])
    #expect(w.model.activeTabID == tabs["A"]!.tabID)
    // "After a drop nothing is selected but the active tab."
    #expect(w.model.selectedRows.isEmpty)
  }

  /// "Pinned and Today tabs together", and "On the header": pinned last.
  @Test func rowsOfBothSectionsLandWhereOneWould() {
    let w = PinWindow()
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    let tabs = w.addToday("A", "News", "Docs")
    w.dropSelected([.pin(mail), .tab(tabs["News"]!.tabID)], on: .today(3))
    #expect(w.pinTitles.isEmpty)
    #expect(w.todayTitles == ["A", "Docs", "Mail", "News"])
    w.controller.drop(.tab(w.model.tabs[2].tabID), on: .pinned(0))
    #expect(w.pinTitles == ["Mail"])
    // The header's drop: the end of the pinned section.
    w.dropSelected([.tab(tabs["News"]!.tabID), .tab(tabs["Docs"]!.tabID)], on: .pinned(1))
    #expect(w.pinTitles == ["Mail", "News", "Docs"])
    #expect(w.todayTitles == ["A"])
  }

  /// "On the favorites" and "A pinned tab among them".
  @Test func rowsBecomeFavoritesAtThePlaceOfTheDrop() {
    let w = PinWindow()
    w.host.addPin(url: "https://one.example/", title: "One", inSpace: nil)
    w.host.addPin(url: "https://two.example/", title: "Two", inSpace: nil)
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    let tabs = w.addToday("A", "News", "Docs")
    w.dropSelected([.tab(tabs["News"]!.tabID), .tab(tabs["Docs"]!.tabID)], on: .favorites(1))
    #expect(w.favoriteTitles == ["One", "News", "Docs", "Two"])
    #expect(w.todayTitles == ["A"])
    w.dropSelected([.pin(mail), .tab(tabs["A"]!.tabID)], on: .favorites(4))
    #expect(w.favoriteTitles == ["One", "News", "Docs", "Two", "Mail", "A"])
    #expect(w.pinTitles.isEmpty)
  }

  /// "A selection with a folder": below the divider and on the favorites,
  /// nothing moves, not even its tabs; within the pinned section, they land
  /// in order.
  @Test func rowsWithAFolderMoveOnlyWithinThePinnedSection() {
    let w = PinWindow()
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    let trip = w.host.addFolder("Trip")
    let tabs = w.addToday("A", "News")
    let rows: [SidebarDragItem] = [.pin(mail), .folder(trip), .tab(tabs["News"]!.tabID)]
    w.dropSelected(rows, on: .today(2))
    w.dropSelected(rows, on: .favorites(0))
    w.dropSelected(rows, on: .folder(trip, 0))
    #expect(titles(w.model.pinnedItems) == ["Mail", "Trip"])
    #expect(w.todayTitles == ["A", "News"])
    w.dropSelected([.folder(trip), .tab(tabs["News"]!.tabID)], on: .pinned(0))
    #expect(titles(w.model.pinnedItems) == ["Trip", "News", "Mail"])
  }

  /// "Selections in incognito and guest windows": a dropped selection
  /// reorders the window's tabs, and nothing is pinned.
  @Test func anIncognitoWindowReordersItsTabs() {
    let host = FakeHost()
    let browser = FakeBrowser(host: host, profileKind: .incognito)
    let controller = BrowserWindowController(browser: browser, spaces: browser.spaces)
    browser.clairWindow = controller
    let tabs = ["A", "B", "C", "D"].enumerated().map { index, title in
      browser.addTab(title: title, at: index, activate: index == 0)
    }
    controller.model.toggleSelection(of: .tab(tabs[1].tabID))
    controller.drop(.rows([.tab(tabs[0].tabID), .tab(tabs[1].tabID)]), on: .today(4))
    #expect(TabListLogic.rows(controller.model.tabs).map(\.title) == ["C", "D", "A", "B"])
    controller.model.toggleSelection(of: .tab(tabs[1].tabID))
    controller.drop(.rows([.tab(tabs[0].tabID), .tab(tabs[1].tabID)]), on: .pinned(0))
    #expect(host.pins(inSpace: browser.shownSpaceID).isEmpty)
  }

  /// "Copy Links": one URL per line, in the list's order, a folder's tabs
  /// and both pages of a split included.
  @Test func copyLinksCopiesEveryRowsLinks() {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs")
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    w.host.addPin(url: "https://plan.example/", title: "Plan", folder: docs)
    let tabs = w.addToday("Mail", "News", "Left", "Right")
    w.browser.makeSplit(tabs["Left"]!.tabID, with: tabs["Right"]!.tabID)
    w.browser.activate(tab: tabs["Mail"]!.tabID)
    w.select(.folder(docs), .tab(tabs["Left"]!.tabID))
    NSPasteboard.general.clearContents()
    w.controller.performOnSelection(.copyLinks)
    #expect(
      NSPasteboard.general.string(forType: .string)
        == [
          "https://spec.example/", "https://plan.example/", "https://mail.example/", "https://left.example/",
          "https://right.example/",
        ].joined(separator: "\n"))
    #expect(w.model.selectedRows.isEmpty)
  }

  /// A regression: Copy Links copied a pinned tab's page as the pins' last
  /// update had it, so the URL before its last navigation, where the window
  /// had heard of the newer one.
  @Test func copyLinksReadsAPinnedTabsPageAsItIsNow() {
    let w = PinWindow()
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.pin(tab: docs.tabID)
    let pinID = w.model.pins[0].pinID
    let tabs = w.addToday("Mail")
    // The tab changes, and the engine hasn't posted the pins again.
    w.browser.change(w.host.boundTab(of: pinID)!.with(title: "Guide", url: "https://docs.example/guide"))
    w.select(.pin(pinID))
    #expect(w.model.activeTabID == tabs["Mail"]!.tabID)
    NSPasteboard.general.clearContents()
    w.controller.performOnSelection(.copyLinks)
    #expect(NSPasteboard.general.string(forType: .string) == "https://docs.example/guide\nhttps://mail.example/")
  }

  /// A regression: Move to Space moved a pinned tab selected with its
  /// folder out of the folder, to the other Space's pinned section, where a
  /// drag keeps it in its folder.
  @Test func moveToSpaceKeepsARowInItsSelectedFolder() throws {
    let w = PinWindow()
    let work = try #require(w.host.addSpaces("Work").first)
    let trip = w.host.addFolder("Trip")
    let map = w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.addToday("A")
    w.select(.folder(trip), .pin(map), .pin(mail))
    w.controller.performOnSelection(.moveToSpace(work))
    let moved = w.host.pinnedItems(inSpace: work)
    #expect(titles(moved) == ["Trip", "Mail"])
    #expect(moved.first?.folder.map { titles($0.items) } == ["Map"])
  }

  /// Rows dragged together land by their places in the list of the window
  /// they were selected in: another window, whose list and Space may be
  /// others, takes none of them, rather than some.
  @Test func anotherWindowsSelectionIsRefusedWhole() {
    let w = PinWindow()
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    let tabs = w.addToday("A", "News")
    let rows = SidebarDragItem.rows([.pin(mail), .tab(tabs["News"]!.tabID)])
    #expect(!w.model.takesDrop(of: rows))
    w.controller.drop(rows, on: .today(2))
    w.controller.drop(rows, on: .favorites(0))
    #expect(w.pinTitles == ["Mail"])
    #expect(w.todayTitles == ["A", "News"])
    #expect(w.favoriteTitles.isEmpty)
    w.select(.pin(mail), .tab(tabs["News"]!.tabID))
    #expect(w.model.takesDrop(of: rows))
  }

  /// A regression: rows moved out of their folder, and splits separated, by
  /// another window while the dialog asked stayed behind.
  @Test func removeTakesTheRowsItAskedAboutWhereverTheyAre() throws {
    let w = PinWindow()
    let trip = w.host.addFolder("Trip")
    let map = w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    let split = w.host.addSplit(("https://a.example/", "Alpha"), ("https://b.example/", "Beta"))
    let tabs = w.addToday("News", "Left", "Right", "Docs")
    w.browser.makeSplit(tabs["Left"]!.tabID, with: tabs["Right"]!.tabID)
    w.browser.activate(tab: tabs["News"]!.tabID)
    w.select(.folder(trip), .pin(map), .pin(split[0]), .tab(tabs["Left"]!.tabID))
    w.controller.performOnSelection(.remove)
    let dialog = try #require(w.controller.dialogs.showing)
    w.host.movePin(map, toSpace: FakeHost.homeID, folder: nil, at: 0)
    w.host.separatePinnedSplit(try #require(w.model.pinnedItems.compactMap(\.split).first).pinnedSplitID)
    w.browser.separateSplit(of: tabs["Left"]!.tabID)
    dialog.answer(.accepted)
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.todayTitles == ["Docs"])
  }

  /// "Pin Tabs": in the list's order.
  @Test func pinTabsKeepsTheListsOrder() {
    let w = PinWindow()
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    let tabs = w.addToday("News", "Docs", "A")
    w.select(.tab(tabs["Docs"]!.tabID))
    #expect(w.model.selectionMenuState.allToday)
    w.controller.performOnSelection(.pin)
    #expect(w.pinTitles == ["Mail", "News", "Docs"])
  }

  /// "Move to › Favorites": last, in the list's order.
  @Test func moveToFavoritesKeepsTheListsOrder() {
    let w = PinWindow()
    w.host.addPin(url: "https://one.example/", title: "One", inSpace: nil)
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    let tabs = w.addToday("A", "News")
    w.browser.activate(tab: tabs["News"]!.tabID)
    w.select(.pin(mail))
    w.controller.performOnSelection(.pinToFavorites)
    #expect(w.favoriteTitles == ["One", "Mail", "News"])
    #expect(w.pinTitles.isEmpty && w.todayTitles == ["A"])
  }

  /// "Remove Pins": the pins go, none joins Today, and the open page closes,
  /// with no dialog.
  @Test func removePinsRemovesThePinsAndTheirPages() {
    let w = PinWindow()
    let docs = w.host.addPin(url: "https://docs.example/", title: "Docs")
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.host.addSplit(("https://a.example/", "Alpha"), ("https://b.example/", "Beta"))
    w.addToday("News")
    w.browser.openPin(mail)
    let page = w.model.activeTabID
    let split = w.model.pinnedItems.compactMap(\.split)[0].pins[0].pinID
    w.select(.pin(docs), .pin(split))
    #expect(w.model.selectionMenuState.allPinned && w.model.selectionMenuState.count == 3)
    w.controller.performOnSelection(.remove)
    #expect(w.controller.dialogs.showing == nil)
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.todayTitles == ["News"])
    #expect(w.host.tab(page) == nil)
    #expect(w.model.selectedRows.isEmpty)
  }

  /// "A folder, a pinned tab and a Today tab": empty folders are removed
  /// without asking.
  @Test func removeWithEmptyFoldersDoesNotAsk() {
    let w = PinWindow()
    let trip = w.host.addFolder("Trip")
    w.host.addFolder("Drafts", in: trip)
    let docs = w.host.addPin(url: "https://docs.example/", title: "Docs")
    let tabs = w.addToday("A", "News")
    w.browser.activate(tab: tabs["News"]!.tabID)
    w.select(.folder(trip), .pin(docs))
    w.controller.performOnSelection(.remove)
    #expect(w.controller.dialogs.showing == nil)
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.todayTitles == ["A"])
  }

  /// "A folder with tabs", "Cancel" and "Two folders with tabs": one dialog
  /// for them all, and Cancel leaves everything, the selection too.
  @Test func removeAsksOnceForFoldersWithTabs() throws {
    let w = PinWindow()
    let trip = w.host.addFolder("Trip")
    let nested = w.host.addFolder("Hotels", in: trip)
    w.host.addPin(url: "https://hotel.example/", title: "Hotel", folder: nested)
    let work = w.host.addFolder("Work")
    let plan = w.host.addPin(url: "https://plan.example/", title: "Plan", folder: work)
    w.host.setFolder(work, open: true)
    w.addToday("News", "Docs")
    // "Plan" is selected with its folder, and goes with it.
    w.select(.folder(trip), .folder(work), .pin(plan))
    w.controller.performOnSelection(.remove)
    let dialog = try #require(w.controller.dialogs.showing)
    #expect(dialog.page.title == "Remove 4 items?")
    dialog.answer(.cancelled)
    #expect(titles(w.model.pinnedItems) == ["Trip", "Work"])
    #expect(w.todayTitles == ["News", "Docs"])
    #expect(w.model.selectedRows.count == 4)
    w.controller.performOnSelection(.remove)
    try #require(w.controller.dialogs.showing).answer(.accepted)
    #expect(w.controller.dialogs.showing == nil)
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.todayTitles == ["Docs"])
    #expect(w.model.selectedRows.isEmpty)
  }

  /// "Move to a Space": the Today tabs keep their order in the other Space.
  @Test func moveToSpaceKeepsTheOrder() throws {
    let w = PinWindow()
    let work = try #require(w.host.addSpaces("Work").first)
    let tabs = w.addToday("News", "Docs", "A")
    w.select(.tab(tabs["Docs"]!.tabID))
    #expect(w.model.selectionMenuState.canMoveToSpace)
    w.controller.performOnSelection(.moveToSpace(work))
    #expect(w.host.list(work).map(\.title) == ["News", "Docs"])
  }

  /// "Unmute", and Mute for the open pages only.
  @Test func muteActsOnEveryOpenPage() {
    let w = PinWindow()
    let wiki = w.host.addPin(url: "https://wiki.example/", title: "Wiki")
    let tabs = w.addToday("A", "News")
    w.select(.pin(wiki), .tab(tabs["News"]!.tabID))
    #expect(w.model.selectionMenuState.sound == .none)
    w.controller.performOnSelection(.setMuted(true))
    #expect(w.browser.commands.suffix(2) == ["mute \(tabs["A"]!.tabID)", "mute \(tabs["News"]!.tabID)"])
    for tab in tabs.values { w.browser.change(tab.with(isMuted: true)) }
    w.select(.tab(tabs["News"]!.tabID))
    #expect(w.model.selectionMenuState.sound == .muted)
  }

  /// "New Folder with N Items": an open folder at the end of the pinned
  /// section, the rows in it in the list's order, Today tabs pinned, and its
  /// name in a field. A selected folder goes in with what it holds.
  @Test func newFolderHoldsTheSelectedRows() throws {
    let w = PinWindow()
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    let trip = w.host.addFolder("Trip")
    w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    let tabs = w.addToday("A", "G", "F")
    w.select(.tab(tabs["F"]!.tabID), .tab(tabs["G"]!.tabID), .folder(trip))
    w.model.toggleSelection(of: .tab(tabs["F"]!.tabID))
    // The folder "Trip", "A", which is active, and "G".
    #expect(w.model.selectionMenuState.count == 3)
    w.controller.performOnSelection(.newFolder)
    let folder = try #require(w.model.pinnedItems.last?.folder)
    #expect(titles(w.model.pinnedItems) == ["Mail", "Untitled"])
    #expect(folder.isOpen)
    #expect(titles(folder.items) == ["Trip", "A", "G"])
    #expect(folder.items.first?.folder.map { PinsLogic.pins(of: $0).map(\.title) } == ["Map"])
    #expect(w.todayTitles == ["F"])
    #expect(w.model.renaming?.row == .folder(folder.folderID))
    #expect(w.model.selectedRows.isEmpty)
  }

  /// "Closing a selection": Cmd+W closes every selected tab, a pinned tab's
  /// page closes and its pin stays, and a folder stays as it is. With one row
  /// or none selected, Cmd+W is the engine's.
  @Test func cmdWClosesTheSelectedTabs() {
    let w = PinWindow()
    let wiki = w.host.addPin(url: "https://wiki.example/", title: "Wiki")
    let trip = w.host.addFolder("Trip")
    w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    let tabs = w.addToday("Mail", "Docs", "Blog")
    #expect(!w.controller.closeSelection())
    w.browser.openPin(wiki)
    w.browser.activate(tab: tabs["Mail"]!.tabID)
    #expect(w.model.pins.first?.tabID != ClairTabIDNone)
    w.select(.pin(wiki), .folder(trip), .tab(tabs["Docs"]!.tabID))
    #expect(w.controller.closeSelection())
    #expect(w.todayTitles == ["Blog"])
    #expect(w.pinTitles == ["Wiki", "Map"])
    #expect(w.model.pins.first?.tabID == ClairTabIDNone)
    #expect(w.model.selectedRows.isEmpty)
    #expect(!w.controller.closeSelection())
  }

  /// "A selected tab closes" and "A row's close button": the row leaves the
  /// selection, and the others stay selected.
  @Test func aRowClosedAloneLeavesTheOthersSelected() {
    let w = PinWindow()
    let tabs = w.addToday("M", "K", "L", "Z")
    w.select(.tab(tabs["K"]!.tabID), .tab(tabs["L"]!.tabID))
    w.controller.close(tab: tabs["L"]!.tabID)
    #expect(w.selectedTitles == ["M", "K"])
    #expect(w.controller.closeSelection())
    #expect(w.todayTitles == ["Z"])
  }

  /// "Two windows": each has its own selection.
  @Test func eachWindowHasItsOwnSelection() {
    let w = PinWindow()
    let tabs = w.addToday("Mail", "News")
    let other = FakeBrowser(host: w.host)
    let second = BrowserWindowController(browser: other, spaces: other.spaces)
    other.clairWindow = second
    w.select(.tab(tabs["News"]!.tabID))
    #expect(w.selectedTitles == ["Mail", "News"])
    #expect(second.model.selectedRows.isEmpty)
  }

  /// The pill of several rows has a second pill's edge and the count's
  /// red disc, which one row's has not.
  @Test func theDraggedPillShowsTheCount() throws {
    let size = NSSize(width: 212, height: Metrics.Row.pitch)
    func bitmap(count: Int?) throws -> NSBitmapImageRep {
      let image = TabListTable.liftedImage(of: nil, size: size, isDark: false, count: count)
      return try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
    }
    let one = try bitmap(count: nil)
    let three = try bitmap(count: 3)
    let scale = CGFloat(three.pixelsWide) / (size.width + 2 * TabListTable.dragImagePadding)
    // In the disc, left of its number: the pill's top-leading corner.
    let padding = TabListTable.dragImagePadding
    let x = Int((padding + TabListTable.DragBadge.inset - 6) * scale)
    let y = Int((padding + Metrics.Row.pillInset + TabListTable.DragBadge.inset) * scale)
    let red = try #require(three.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
    #expect(red.redComponent > 0.8 && red.greenComponent < 0.5 && red.alphaComponent > 0.9)
    #expect((one.colorAt(x: x, y: y)?.alphaComponent ?? 0) < 0.5)
    // The second pill's edge, past the first's trailing end.
    let edge = Int((padding + size.width + TabListTable.DragBadge.stack.width - 2) * scale)
    let middle = Int((padding + Metrics.Row.pitch / 2 + TabListTable.DragBadge.stack.height) * scale)
    #expect((three.colorAt(x: edge, y: middle)?.alphaComponent ?? 0) > 0.8)
    #expect((one.colorAt(x: edge, y: middle)?.alphaComponent ?? 0) < 0.5)
    // A second count draws another number.
    #expect(try bitmap(count: 4).tiffRepresentation != three.tiffRepresentation)
  }
}

/// Selecting in the window's own list: the press, the rows' look and what
/// ends the selection.
@MainActor
@Suite(.serialized)
struct SelectionListTests {
  let w = PinWindow(suite: "SelectionListTests")
  let wiki: PinID
  let trip: FolderID
  let tabs: [String: FakeTab]

  /// The pinned tab "Wiki", with no page, the closed folder "Trip", and
  /// Today's "Mail", which is active, "News", "Docs" and "Blog".
  init() {
    wiki = w.host.addPin(url: "https://wiki.example/", title: "Wiki")
    trip = w.host.addFolder("Trip", open: false)
    tabs = w.addToday("Mail", "News", "Docs", "Blog")
    w.controller.resize(to: NSSize(width: 1200, height: 800))
    settle(until: { (try? row("Blog")) != nil })
  }

  var root: NSView { w.controller.rootViewController.view }

  /// Whether as many cells show as selected as the model has rows selected.
  var listShowsTheSelection: Bool {
    guard let table = try? table() else { return false }
    let shown = (0..<table.numberOfRows).count { index in
      (table.view(atColumn: 0, row: index, makeIfNecessary: true) as? TabListCell)?.isSelected == true
    }
    return shown == w.model.selectedRows.count
  }

  /// Lets the list follow the model: turns of the run loop, each followed by
  /// a layout, until `condition` holds, the list showing the model's
  /// selection where none is given. One turn at least, for the effects the
  /// model runs a turn later, and two seconds at most.
  func settle(until condition: () -> Bool) {
    for turn in 0..<200 {
      // What's still missing after two turns takes time of its own.
      if turn < 2 { runLoopTurn() } else { RunLoop.main.run(until: .now + 0.01) }
      root.layoutSubtreeIfNeeded()
      if condition() { return }
    }
  }

  func settle() {
    settle { listShowsTheSelection }
  }

  func table() throws -> TabListTableView {
    func find(_ view: NSView) -> TabListTableView? {
      if let table = view as? TabListTableView { return table }
      return view.subviews.lazy.compactMap(find).first
    }
    return try #require(find(root))
  }

  func row(_ title: String) throws -> Int {
    let table = try table()
    return try #require(
      (0..<table.numberOfRows).first { index in
        (table.view(atColumn: 0, row: index, makeIfNecessary: true) as? TabListCell)?.box.accessibilityLabel()
          == title
      })
  }

  func cell(_ title: String) throws -> TabListCell {
    try #require(try table().view(atColumn: 0, row: try row(title), makeIfNecessary: true) as? TabListCell)
  }

  func event(_ type: NSEvent.EventType, on title: String, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
    let table = try table()
    let rect = table.rect(ofRow: try row(title))
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: table.convert(NSPoint(x: rect.minX + 80, y: rect.midY), to: nil),
        modifierFlags: modifiers, timestamp: 0, windowNumber: w.controller.browserWindow.windowNumber, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1))
  }

  /// Presses and releases on `title`'s row, with `modifiers` held.
  func click(_ title: String, _ modifiers: NSEvent.ModifierFlags = []) throws {
    let coordinator = try #require(try table().coordinator)
    _ = coordinator.mouseDown(try event(.leftMouseDown, on: title, modifiers), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, on: title, modifiers))
    settle()
  }

  var activeTitle: String? { w.model.activeTab?.title }

  /// "Adding rows with Cmd+click": the active tab stays, a pinned tab opens
  /// no page and a folder stays closed.
  @Test func cmdClickSelectsAndNothingElse() throws {
    let before = w.browser.commands
    try click("News", .command)
    try click("Wiki", .command)
    try click("Trip", .command)
    #expect(w.selectedTitles == ["Wiki", "Trip", "Mail", "News"])
    #expect(activeTitle == "Mail")
    #expect(w.browser.commands == before)
    #expect(w.model.pins.first?.tabID == ClairTabIDNone)
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == false)
    // "New Tab" opens the command bar, as a click without Command does.
    let table = try table()
    let coordinator = try #require(table.coordinator)
    let boundary = table.rect(ofRow: try #require((0..<table.numberOfRows).first { table.view(atColumn: 0, row: $0, makeIfNecessary: true) is BoundaryCell }))
    let newTab = { (type: NSEvent.EventType) in
      try #require(
        NSEvent.mouseEvent(
          with: type, location: table.convert(NSPoint(x: boundary.minX + 80, y: boundary.maxY - 20), to: nil),
          modifierFlags: .command, timestamp: 0, windowNumber: self.w.controller.browserWindow.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    _ = coordinator.mouseDown(try newTab(.leftMouseDown), isFirstClick: false)
    coordinator.mouseUp(try newTab(.leftMouseUp))
    #expect(w.model.commandBar?.mode == .newTab)
    #expect(w.selectedTitles.count == 4)
  }

  /// "Selecting a range with Shift+click", across the divider.
  @Test func shiftClickSelectsToTheRow() throws {
    try click("Docs", .shift)
    #expect(w.selectedTitles == ["Mail", "News", "Docs"])
    try click("Wiki", .shift)
    #expect(w.selectedTitles == ["Wiki", "Trip", "Mail"])
    #expect(activeTitle == "Mail")
  }

  /// "A press on a selected row": nothing while the button is down; on
  /// release its tab is active, alone.
  @Test func aPressOnASelectedRowWaitsForTheRelease() throws {
    try click("News", .command)
    try click("Docs", .command)
    let coordinator = try #require(try table().coordinator)
    _ = coordinator.mouseDown(try event(.leftMouseDown, on: "News"), isFirstClick: false)
    settle { (try? cell("News").isPressed) == true }
    #expect(activeTitle == "Mail")
    #expect(w.selectedTitles == ["Mail", "News", "Docs"])
    #expect(try cell("News").isPressed)
    coordinator.mouseUp(try event(.leftMouseUp, on: "News"))
    settle { activeTitle == "News" && w.model.selectedRows.isEmpty }
    #expect(activeTitle == "News")
    #expect(w.model.selectedRows.isEmpty)
  }

  /// "The active tab's row", and a selected folder, which opens on release.
  @Test func aClickOnTheActiveRowOrAFolderEndsTheSelection() throws {
    try click("News", .command)
    try click("Mail")
    #expect(activeTitle == "Mail")
    #expect(w.model.selectedRows.isEmpty)
    try click("Trip", .command)
    try click("News", .command)
    try click("Trip")
    #expect(w.model.selectedRows.isEmpty)
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == true)
    #expect(activeTitle == "Mail")
  }

  /// "Clicking another row", on the release, and "Empty space".
  @Test func aClickOutsideEndsTheSelection() throws {
    try click("News", .command)
    try click("Docs", .command)
    let coordinator = try #require(try table().coordinator)
    _ = coordinator.mouseDown(try event(.leftMouseDown, on: "Blog"), isFirstClick: false)
    #expect(activeTitle == "Mail")
    #expect(w.selectedTitles == ["Mail", "News", "Docs"])
    coordinator.mouseUp(try event(.leftMouseUp, on: "Blog"))
    #expect(activeTitle == "Blog")
    #expect(w.model.selectedRows.isEmpty)
    settle()
    try click("News", .command)
    #expect(w.selectedTitles == ["News", "Blog"])
    // Below the last row.
    let table = try table()
    let below = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown,
        location: table.convert(NSPoint(x: 80, y: table.rect(ofRow: table.numberOfRows - 1).maxY + 30), to: nil),
        modifierFlags: [], timestamp: 0, windowNumber: w.controller.browserWindow.windowNumber, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1))
    #expect(!coordinator.mouseDown(below, isFirstClick: false))
    #expect(w.model.selectedRows.isEmpty)
    #expect(activeTitle == "Blog")
  }

  /// Another active tab and another Space end the selection, a turn
  /// later; a menu doesn't, and a right click on a row outside the selection
  /// opens that row's own.
  @Test func anotherTabOrSpaceEndsTheSelectionAndAMenuDoesNot() throws {
    let work = try #require(w.host.addSpaces("Work").first)
    try click("News", .command)
    try click("Docs", .command)
    let coordinator = try #require(try table().coordinator)
    let menu = try #require(coordinator.menu(for: try event(.rightMouseDown, on: "Docs")))
    #expect(menu.items.first?.title == "Copy Links")
    #expect(menu.items.contains { $0.title == "New Folder with 3 Items" })
    let own = try #require(coordinator.menu(for: try event(.rightMouseDown, on: "Blog")))
    #expect(own.items.contains { $0.title == "Rename…" } && own.items.contains { $0.title == "Close Tabs Below" })
    settle()
    #expect(w.selectedTitles == ["Mail", "News", "Docs"])
    // Cmd+2, as the engine reports it.
    w.browser.activate(tab: tabs["Blog"]!.tabID)
    settle { w.model.selectedRows.isEmpty }
    #expect(w.model.selectedRows.isEmpty)
    try click("News", .command)
    #expect(w.selectedTitles == ["News", "Blog"])
    w.controller.showSpace(work)
    settle { w.model.selection.isEmpty }
    #expect(w.model.selection.isEmpty)
  }

  /// "Its folder closes": a row that leaves the list isn't selected when it
  /// comes back.
  @Test func aRowThatLeftTheListStaysOut() throws {
    w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    w.host.setFolder(trip, open: true)
    settle { (try? row("Map")) != nil }
    try click("Map", .command)
    try click("News", .command)
    #expect(w.selectedTitles == ["Map", "Mail", "News"])
    w.host.setFolder(trip, open: false)
    settle { w.selectedTitles == ["Mail", "News"] && listShowsTheSelection }
    #expect(w.selectedTitles == ["Mail", "News"])
    w.host.setFolder(trip, open: true)
    settle { (try? row("Map")) != nil }
    #expect(w.selectedTitles == ["Mail", "News"])
  }

  /// sidebar, "A row let go in its own place": all of a row is its place, an
  /// open folder's too, with its tabs listed under it. It's clicked there,
  /// which ends a selection, and nowhere else: not in itself, nor where it
  /// moves. A pinned tab right under a folder's last one went into the folder
  /// from the upper half of its own row.
  @Test func aRowLetGoInItsOwnPlaceIsClicked() throws {
    w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    w.host.setFolder(trip, open: true)
    let plan = w.host.addPin(url: "https://plan.example/", title: "Plan")
    settle { (try? row("Plan")) != nil && (try? row("Map")) != nil }
    let news = try #require(tabs["News"]).tabID
    try click("News", .command)
    let table = try table()
    let coordinator = try #require(table.coordinator)
    let isOpen = { self.w.model.spaces.folder(self.trip)?.isOpen }
    func drop(_ item: SidebarDragItem? = nil, _ id: String? = nil, on title: String, _ fraction: CGFloat) throws -> Bool {
      let drag = FakeDrag(item ?? .folder(trip), over: table)
      let rect = table.rect(ofRow: try row(title))
      drag.point = NSPoint(x: rect.midX, y: rect.minY + rect.height * fraction)
      coordinator.draggedClick = id ?? "folder-\(trip)"
      defer { settle() }
      return coordinator.tableView(table, acceptDrop: drag, row: 0, dropOperation: .above)
    }
    #expect(try row("Plan") == row("Map") + 1)
    #expect(try !drop(on: "Map", 0.6))
    #expect(isOpen() == true && !w.model.selectedRows.isEmpty)
    #expect(try drop(on: "Trip", 0.9))
    #expect(isOpen() == false && w.model.selectedRows.isEmpty)
    #expect(try drop(on: "Trip", 0.5))
    #expect(isOpen() == true)
    #expect(try drop(.pin(plan), "pin-\(plan)", on: "Plan", 0.1))
    #expect(activeTitle == "Plan")
    #expect(try drop(.tab(news), "tab-\(news)", on: "News", 0.1))
    #expect(activeTitle == "News")
    #expect(!(w.host.commands + w.browser.commands).contains { $0.hasPrefix("move") })
    #expect(try drop(on: "Wiki", (try row("Wiki")) < (try row("Trip")) ? 0.1 : 0.9))
    #expect(isOpen() == true)
    #expect(w.host.commands.count { $0.hasPrefix("moveFolder") } == 1)
  }

  /// The cell of the row with `id` in the list.
  func cell(id: String) throws -> TabListCell {
    let table = try table()
    return try #require(
      (0..<table.numberOfRows).lazy.compactMap { index in
        table.view(atColumn: 0, row: index, makeIfNecessary: true) as? TabListCell
      }.first { $0.rowID == id })
  }

  /// Each kind of row: a selected row shows the selection's fill, darker
  /// than the hover's, after a layout pass, with nothing telling it, and
  /// loses it with the selection. The active tab's row keeps its own.
  @Test func selectedRowsShowTheSelectionsFill() throws {
    // A Today split, a split the user named, and a pinned split.
    let more = w.addToday("Left", "Right", "One", "Two", active: "Left")
    w.browser.makeSplit(more["Left"]!.tabID, with: more["Right"]!.tabID)
    w.browser.makeSplit(more["One"]!.tabID, with: more["Two"]!.tabID)
    w.host.setSplitName("Pair", forTab: more["One"]!.tabID)
    w.host.addSplit(("https://a.example/", "Alpha"), ("https://b.example/", "Beta"))
    w.browser.activate(tab: tabs["Mail"]!.tabID)
    settle { (try? cell(id: "tab-\(more["One"]!.tabID)")) != nil && (try? cell("Mail").isActiveRow) == true }
    let pinnedSplit = try #require(w.model.pinnedItems.compactMap(\.split).first)
    let pinnedSplitRow = try #require(pinnedSplit.pins.first?.pinID)
    let rows: [(String, SidebarDragItem, TabListCell.Type)] = [
      ("tab-\(tabs["News"]!.tabID)", .tab(tabs["News"]!.tabID), TabCell.self),
      ("pin-\(wiki)", .pin(wiki), PinCell.self), ("folder-\(trip)", .folder(trip), FolderCell.self),
      ("tab-\(more["Left"]!.tabID)", .tab(more["Left"]!.tabID), SplitCell.self),
      ("tab-\(more["One"]!.tabID)", .tab(more["One"]!.tabID), NamedSplitCell.self),
      ("split-\(pinnedSplit.pinnedSplitID)", .pin(pinnedSplitRow), SplitCell.self),
    ]
    for (id, _, type) in rows {
      #expect(Swift.type(of: try cell(id: id)) == type, "\(id)")
      #expect(try cell(id: id).pill.fill == nil, "\(id)")
    }
    for (_, row, _) in rows { w.model.toggleSelection(of: row) }
    settle()
    for (id, _, _) in rows {
      #expect(try cell(id: id).pill.fill === SidebarFill.selectedColor, "\(id)")
    }
    // The active tab's row keeps its own look, selected or not.
    let active = try cell("Mail")
    #expect(active.isSelected)
    #expect(active.pill.fill != nil && active.pill.fill !== SidebarFill.selectedColor && active.pill.hasShadow)
    w.model.endSelection()
    settle()
    for (id, _, _) in rows {
      #expect(try cell(id: id).pill.fill == nil, "\(id)")
    }
  }

  /// "Lifting three rows" and "A selection makes no split": a drag from a
  /// selected row carries them all, in the list's order, and the page's
  /// zones take none of it.
  @Test func aDragCarriesTheSelectionAndThePageTakesNone() throws {
    try click("Docs", .command)
    try click("News", .command)
    let table = try table()
    let coordinator = try #require(table.coordinator)
    let rows = SidebarDragItem.rows(w.model.selectedRows)
    #expect(coordinator.parent.selectionDrag == rows)
    #expect(coordinator.parent.selectionCount == 3)
    #expect(coordinator.parent.selectionLead == (try row("Mail")))
    #expect(coordinator.parent.rows[try row("Blog")].isSelectedWithOthers == false)
    let drop = w.controller.pageArea.pageDrop
    let point = CGPoint(x: drop.bounds.width * 0.75, y: drop.bounds.midY)
    #expect(drop.zone?(.tab(tabs["News"]!.tabID), point) != nil)
    #expect(drop.zone?(rows, point) == nil)
    // Over a tab's row: the place between rows, and no split.
    #expect(coordinator.parent.dragged(rows)?.0 == .several(folderHeight: 0, rows: [try row("Mail"), try row("News"), try row("Docs")]))
    #expect(coordinator.parent.target(.gap(table.numberOfRows), rows, nil) == .today(4))
    // With the folder among them, nothing below the divider.
    try click("Trip", .command)
    let withFolder = SidebarDragItem.rows(w.model.selectedRows)
    #expect(coordinator.parent.target(.gap(table.numberOfRows), withFolder, nil) == nil)
    #expect(coordinator.parent.target(.gap(0), withFolder, nil) == .pinned(0))
  }
}
