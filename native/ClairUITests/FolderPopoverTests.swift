// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

// MARK: The list

@MainActor
struct FolderPopoverListTests {
  private func pin(_ title: String, url: String? = nil, tab: TabID = ClairTabIDNone, name: String? = nil) -> FakePin {
    let url = url ?? "https://\(title.lowercased()).example/"
    let open = tab == ClairTabIDNone ? nil : FakeTab(id: tab, title: title, url: url, pinID: title)
    return FakePin(id: title, url: url, title: title, name: name, tab: open)
  }

  private func item(_ pin: FakePin) -> FakePinnedItem { FakePinnedItem(pin: pin) }

  private func folder(_ name: String, _ items: FakePinnedItem...) -> FakeFolder {
    FakeFolder(id: name, name: name, isOpen: false, items: items)
  }

  private func rows(_ folder: FakeFolder, highlighted: TabID = ClairTabIDNone) -> [FolderPopoverRow] {
    FolderPopoverList.rows(of: folder, highlighted: highlighted) { PinsLogic.tab(of: $0) }
  }

  private func titles(_ rows: [FolderPopoverRow]) -> [String] { rows.map(\.title) }

  /// "The order": the sidebar's, whichever was shown last; a name stands
  /// for the title.
  @Test func theOrderIsTheSidebars() {
    let docs = folder("Docs", item(pin("Spec", name: "My spec")), item(pin("Plan", tab: 5)))
    #expect(titles(rows(docs, highlighted: 5)) == ["My spec", "Plan"])
  }

  /// "Nested folders": flat, without the folders in it.
  @Test func nestedFoldersAreListedFlat() {
    let drafts = FakePinnedItem(folder: folder("Drafts", item(pin("Plan"))))
    let empty = FakePinnedItem(folder: folder("Empty"))
    let docs = folder("Docs", item(pin("Spec")), drafts, empty, item(pin("Notes")))
    #expect(titles(rows(docs)) == ["Spec", "Plan", "Notes"])
    // A folder that holds only an empty folder has nothing to show.
    #expect(!FolderPopoverList.showsPopover(for: folder("Outer", empty)))
    #expect(FolderPopoverList.showsPopover(for: docs))
    #expect(!FolderPopoverList.showsPopover(for: FakeFolder(id: "Open", name: "Open", isOpen: true, items: [drafts])))
  }

  /// "A split": one row for both pages, found by either, with the split's
  /// button.
  @Test func aSplitHasOneRow() {
    let split = FakePinnedItem(
      split: FakePinnedSplit(id: "split", pins: [pin("News", tab: 8), pin("Plan", tab: 9)]))
    let docs = folder("Docs", split)
    let shown = rows(docs, highlighted: 8)
    #expect(shown.map(\.titles) == [["News", "Plan"]] && shown.map(\.icons.count) == [2])
    // Shown, by either page: − closes both.
    #expect(rows(docs, highlighted: 9).map(\.button) == [.closeKeepingPin])
    #expect(shown.map(\.button) == [.closeKeepingPin])
    #expect(shown.map(\.buttonAction) == [.closeSplit(8)])
    #expect(shown.map(\.choice) == [.showSplit(8)])
    #expect(FolderPopoverList.filter(shown, by: "plan").count == 1)
    // Not shown: × removes the split.
    let other = rows(docs, highlighted: 3)
    #expect(other.map(\.button) == [.removePin])
    #expect(other.map(\.buttonAction) == [.removePin("News")])
    // Closed: a click opens it. With a name, it reads that alone.
    let named = FakePinnedSplit(id: "s", pins: [pin("A"), pin("B")], name: "Reading")
    let closed = rows(folder("Docs", FakePinnedItem(split: named)))
    #expect(closed.map(\.choice) == [.openPin("A")])
    #expect(closed.map(\.titles) == [["Reading"]] && closed.map(\.icons.count) == [2])
  }

  /// "Buttons on the popover's rows": − on the selected tab, × on any
  /// other, its page open or not.
  @Test func theSelectedTabHasMinusAndAnyOtherX() {
    let docs = folder("Docs", item(pin("Spec", tab: 5)), item(pin("Plan", tab: 6)), item(pin("Notes")))
    let shown = rows(docs, highlighted: 5)
    #expect(shown.map(\.button) == [.closeKeepingPin, .removePin, .removePin])
    #expect(shown.map(\.buttonAction) == [.closeKeepingPin("Spec"), .removePin("Plan"), .removePin("Notes")])
    #expect(shown.map(\.choice) == [.openPin("Spec"), .openPin("Plan"), .openPin("Notes")])
  }

  /// "Searching a folder": by title in any case, by URL, the letters
  /// together, and all of them again once it's empty.
  @Test func searching() {
    let docs = folder(
      "Docs", item(pin("Walnut")), item(pin("Kiwi")), item(pin("Spec", url: "https://docs.example/spec")),
      item(pin("Plan", url: "https://wiki.example/plan")))
    let all = rows(docs)
    #expect(titles(FolderPopoverList.filter(all, by: "WAL")) == ["Walnut"])
    #expect(titles(FolderPopoverList.filter(all, by: "wiki")) == ["Plan"])
    #expect(FolderPopoverList.filter(all, by: "ir").isEmpty)
    #expect(titles(FolderPopoverList.filter(all, by: "")) == ["Walnut", "Kiwi", "Spec", "Plan"])
  }

  /// An open page's URL counts, as well as the pinned one.
  @Test func searchingFindsTheOpenPagesURL() {
    let away = FakePin(
      id: "Spec", url: "https://docs.example/spec", title: "Spec",
      tab: FakeTab(id: 4, title: "Elsewhere", url: "https://other.example/"), isAtPinnedURL: false)
    let all = rows(folder("Docs", item(away), item(pin("Plan"))))
    #expect(titles(FolderPopoverList.filter(all, by: "other.example")) == ["Elsewhere"])
    #expect(titles(FolderPopoverList.filter(all, by: "Spec")) == ["Elsewhere"])
  }

  /// "Down and Up": round the ends.
  @Test func theHighlightGoesRoundTheEnds() {
    var index: Int? = 0
    index = FolderPopoverList.move(index, by: 1, count: 3)
    index = FolderPopoverList.move(index, by: -1, count: 3)
    index = FolderPopoverList.move(index, by: -1, count: 3)
    #expect(index == 2)
    #expect(FolderPopoverList.move(2, by: 1, count: 3) == 0)
    #expect(FolderPopoverList.move(nil, by: 1, count: 0) == nil)
  }

  /// The tabs change under the highlight: it keeps its tab, or else the
  /// row now in its place.
  @Test func theHighlightKeepsItsTab() {
    let before = rows(folder("Docs", item(pin("A")), item(pin("B")), item(pin("C"))))
    let removed = rows(folder("Docs", item(pin("A")), item(pin("C"))))
    #expect(FolderPopoverList.keptHighlight(id: before[2].id, index: 2, in: removed) == 1)
    #expect(FolderPopoverList.keptHighlight(id: before[1].id, index: 1, in: removed) == 1)
    #expect(FolderPopoverList.keptHighlight(id: before[2].id, index: 2, in: []) == nil)
  }
}

// MARK: Its place and size

struct FolderPopoverPlacementTests {
  private let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
  private let window = NSRect(x: 100, y: 0, width: 1000, height: 900)

  private func frame(rowMidY: CGFloat, tabs: Int, window: NSRect? = nil, trailing: CGFloat = 340) -> NSRect {
    Metrics.FolderPopover.frame(
      row: NSRect(x: 110, y: rowMidY - 20, width: 220, height: 40), sidebarTrailing: trailing,
      window: window ?? self.window, screen: screen, tabCount: tabs)
  }

  /// One tab, six and fourteen: six at most before it scrolls.
  @Test(arguments: [(1, 94.0), (6, 299.0), (14, 299.0)])
  func itsHeight(tabs: Int, height: Double) {
    let shown = frame(rowMidY: 450, tabs: tabs).height
    #expect(abs(shown - height) < 0.01, "\(shown)")
  }

  @Test func itsCentredOnTheRowBesideTheSidebar() {
    let shown = frame(rowMidY: 450, tabs: 2)
    #expect(shown.midY == 450)
    #expect(shown.minX == 345)
    #expect(shown.width == 239)
  }

  /// The room between them spans the gap, as tall as the row and the
  /// popover together.
  @Test func theRoomBetweenTheRowAndThePopover() {
    let row = NSRect(x: 110, y: 430, width: 220, height: 40)
    let popover = frame(rowMidY: 450, tabs: 2)
    #expect(
      Metrics.FolderPopover.between(row: row, popover: popover)
        == NSRect(x: 330, y: popover.minY, width: 15, height: popover.height))
  }

  @Test func itStaysInsideTheWindowNearItsTopAndBottom() {
    #expect(frame(rowMidY: 880, tabs: 8).maxY == 892)
    #expect(frame(rowMidY: 20, tabs: 8).minY == 8)
  }

  @Test func inAShortWindowItsAsTallAsTheWindowAllows() {
    let short = NSRect(x: 100, y: 300, width: 1000, height: 200)
    let shown = frame(rowMidY: 400, tabs: 14, window: short)
    #expect(shown.height == 184)
    #expect(shown.minY == 308)
  }

  @Test func itStaysOnTheScreen() {
    #expect(frame(rowMidY: 450, tabs: 2, trailing: 1400).maxX == 1440)
  }

  /// A window partly below the screen: inside both the window and the
  /// screen, scrolling sooner (a review finding).
  @Test func inAWindowPartlyOffTheScreenItStaysInItsVisiblePart() {
    let low = NSRect(x: 100, y: -350, width: 1000, height: 600)
    let shown = frame(rowMidY: 80, tabs: 6, window: low)
    #expect(shown.minY >= 8 && shown.maxY <= 242, "\(shown)")
  }
}

// MARK: When it shows and goes

/// A clock that moves only when the test moves it.
@MainActor
final class FolderPopoverTestClock: FolderPopoverClock {
  private var now: Duration = .zero
  private var nextID = 0
  private var pending: [(at: Duration, id: Int, body: @MainActor () -> Void)] = []

  func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> FolderPopoverTimer {
    nextID += 1
    let id = nextID
    pending.append((now + delay, id, body))
    return FolderPopoverTimer { [weak self] in self?.pending.removeAll { $0.id == id } }
  }

  /// Runs what's due by then, in order.
  func advance(by duration: Duration) {
    let end = now + duration
    while let next = pending.filter({ $0.at <= end }).min(by: { $0.at < $1.at }) {
      pending.removeAll { $0.id == next.id }
      now = next.at
      next.body()
    }
    now = end
  }
}

/// What the controller showed and hid.
@MainActor
final class RecordingFolderPopover: FolderPopoverPresenting {
  private(set) var events: [String] = []
  private(set) var shown: FolderID?
  /// Whether a panel is readied for the rest under way.
  private(set) var isPrepared = false
  var isPointerBetweenRowAndPopover = false

  func showPopover(of folderID: FolderID, beside row: NSView) {
    events.append("show \(folderID)")
    shown = folderID
    isPrepared = false
  }

  func hidePopover() {
    events.append("hide")
    shown = nil
  }

  func preparePopover(beside row: NSView) {
    isPrepared = true
  }

  func cancelPreparation() {
    isPrepared = false
  }
}

@MainActor
struct FolderPopoverControllerTests {
  let w = PinWindow()
  let clock = FolderPopoverTestClock()
  let presenter = RecordingFolderPopover()
  let controller: FolderPopoverController
  let docs: FolderID
  let trip: FolderID
  let row = NSView()
  let otherRow = NSView()
  /// Whether a press, a menu or another window keeps it from showing.
  private let blocked = Blocked()

  private final class Blocked { var isBlocked = false }

  init() {
    docs = w.host.addFolder("Docs", open: false)
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    trip = w.host.addFolder("Trip", open: false)
    w.host.addPin(url: "https://map.example/", title: "Map", folder: trip)
    // A test's window can't be made key everywhere.
    w.model.isWindowKey = true
    controller = FolderPopoverController(model: w.model, clock: clock)
    controller.presenter = presenter
    let blocked = blocked
    controller.isBlocked = { blocked.isBlocked }
  }

  private func rest(on folderID: FolderID, row: NSView? = nil) {
    controller.rowHoverChanged(folderID, isHovered: true, row: row ?? self.row)
    clock.advance(by: .milliseconds(500))
  }

  /// Lets the model's effects run.
  private func turn() {
    runLoopTurn()
  }

  @Test func restingOnAClosedFolderShowsIt() {
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    clock.advance(by: .milliseconds(399))
    #expect(presenter.shown == nil)
    clock.advance(by: .milliseconds(1))
    #expect(presenter.events == ["show \(docs)"])
  }

  /// A rest readies the panel, which passing over gives up, and an open
  /// folder's doesn't.
  @Test func aRestReadiesThePanelWhichPassingOverGivesUp() {
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    #expect(presenter.isPrepared)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    #expect(!presenter.isPrepared)
    w.host.setFolder(docs, open: true)
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    #expect(!presenter.isPrepared)
  }

  /// "Passing over".
  @Test func passingOverShowsNothing() {
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    clock.advance(by: .milliseconds(200))
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    clock.advance(by: .seconds(1))
    #expect(presenter.events.isEmpty)
  }

  /// "Closing the folder": the click starts a new rest.
  @Test func closingTheFolderUnderThePointerShowsIt() {
    w.host.setFolder(docs, open: true)
    rest(on: docs)
    #expect(presenter.events.isEmpty)
    w.host.setFolder(docs, open: false)
    controller.rowClicked(docs)
    clock.advance(by: .milliseconds(500))
    #expect(presenter.events == ["show \(docs)"])
  }

  /// "An open folder" and "No tabs".
  @Test func anOpenOrEmptyFolderShowsNothing() {
    w.host.setFolder(docs, open: true)
    rest(on: docs)
    let empty = w.host.addFolder("Empty", open: false)
    w.host.addFolder("Inner", in: empty)
    w.host.setFolder(empty, open: false)
    rest(on: empty)
    #expect(presenter.events.isEmpty)
  }

  /// "A drag", and a menu or another window, which the window tells it.
  @Test func aDragShowsNothing() {
    blocked.isBlocked = true
    rest(on: docs)
    #expect(presenter.events.isEmpty)
  }

  /// "Renaming".
  @Test func aFolderBeingRenamedShowsNothing() {
    w.controller.beginRenaming(RowRename(row: .folder(docs)))
    rest(on: docs)
    #expect(presenter.events.isEmpty)
  }

  /// "Into the popover", and back onto the row.
  @Test func itStaysWhileThePointerIsOnTheRowOrInIt() {
    rest(on: docs)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    clock.advance(by: .milliseconds(60))
    controller.pointerInPopoverChanged(true)
    clock.advance(by: .seconds(1))
    controller.pointerInPopoverChanged(false)
    clock.advance(by: .milliseconds(60))
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    clock.advance(by: .seconds(1))
    #expect(presenter.events == ["show \(docs)"])
  }

  /// "Leaving".
  @Test func itGoesAMomentAfterThePointerLeaves() {
    rest(on: docs)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    clock.advance(by: .milliseconds(99))
    #expect(presenter.shown == docs)
    clock.advance(by: .milliseconds(1))
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// "Slowly into the popover": the pointer between the row and the popover
  /// keeps it, however long it takes, and it goes a grace after the pointer
  /// leaves that room.
  @Test func thePointerBetweenTheRowAndThePopoverKeepsIt() {
    rest(on: docs)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    presenter.isPointerBetweenRowAndPopover = true
    clock.advance(by: .seconds(1))
    #expect(presenter.shown == docs)
    presenter.isPointerBetweenRowAndPopover = false
    clock.advance(by: .milliseconds(100))
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// "Leaving once it's used": it stays until Esc, and other rows do nothing
  /// meanwhile. The next one starts afresh.
  @Test func usingItHoldsIt() {
    rest(on: docs)
    controller.hold()
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    rest(on: trip, row: otherRow)
    clock.advance(by: .seconds(2))
    #expect(presenter.events == ["show \(docs)"])
    controller.rowHoverChanged(trip, isHovered: false, row: otherRow)
    controller.escape()
    #expect(presenter.events == ["show \(docs)", "hide"])
    rest(on: docs)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    clock.advance(by: .milliseconds(100))
    #expect(presenter.events == ["show \(docs)", "hide", "show \(docs)", "hide"])
  }

  /// "Another folder".
  @Test func anotherFoldersRowShowsItsOwn() {
    rest(on: docs)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    controller.rowHoverChanged(trip, isHovered: true, row: otherRow)
    clock.advance(by: .milliseconds(500))
    #expect(presenter.events == ["show \(docs)", "hide", "show \(trip)"])
  }

  /// A row crossed on the way, whose events came late and ended after the
  /// row the pointer rests on began, didn't end the rest on it (a bug the
  /// probe found).
  @Test func aRowCrossedOnTheWayLeavesTheRestOnTheRow() {
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    controller.rowHoverChanged(trip, isHovered: true, row: otherRow)
    controller.rowHoverChanged(trip, isHovered: false, row: otherRow)
    clock.advance(by: .milliseconds(500))
    #expect(presenter.events == ["show \(docs)"])
  }

  /// The shown row's leaving, reported after another row's arrival, still
  /// starts its grace when that row's folder can't show one (a review
  /// finding).
  @Test func theShownRowsLateLeavingStartsItsGrace() {
    rest(on: docs)
    w.host.setFolder(trip, open: true)
    controller.rowHoverChanged(trip, isHovered: true, row: otherRow)
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    clock.advance(by: .milliseconds(500))
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// "Opening the folder".
  @Test func openingTheFolderClosesIt() {
    rest(on: docs)
    w.host.setFolder(docs, open: true)
    controller.rowClicked(docs)
    clock.advance(by: .milliseconds(500))
    turn()
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// The folder opens, from its menu or the keyboard: it goes too.
  @Test func theFolderOpeningElsewhereClosesIt() {
    rest(on: docs)
    w.host.setFolder(docs, open: true)
    turn()
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// "The folder's menu", a click outside or a choice.
  @Test func dismissingClosesItAtOnce() {
    rest(on: docs)
    controller.hold()
    controller.dismiss()
    #expect(presenter.events == ["show \(docs)", "hide"])
  }

  /// Esc: not again until the pointer has left the row, even after a click.
  @Test func afterEscItWaitsForThePointerToLeave() {
    rest(on: docs)
    controller.escape()
    clock.advance(by: .seconds(1))
    controller.rowClicked(docs)
    clock.advance(by: .seconds(1))
    #expect(presenter.events == ["show \(docs)", "hide"])
    controller.rowHoverChanged(docs, isHovered: false, row: row)
    rest(on: docs)
    #expect(presenter.events == ["show \(docs)", "hide", "show \(docs)"])
  }
}

// MARK: The folder's row

@MainActor
struct FolderRowHoverTests {
  /// The row reports its hover, as not hovered while it's renamed.
  @Test func theRowReportsItsHoverButNotWhileRenamed() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs", open: false)
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    let folder = try #require(w.model.pinnedItems.first?.folder)
    let cell = FolderCell(frame: NSRect(x: 0, y: 0, width: 240, height: Metrics.Row.pitch))
    let window = NSWindow(
      contentRect: cell.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = cell
    cell.show(.folder(FolderCell.Content(folder: folder, actions: w.controller)), id: "folder-\(docs)", indent: 0)
    cell.box.takePointer()
    cell.box.hover.update()
    #expect(w.controller.folderPopover.restingOn == docs)
    let rename = RowRename(row: .folder(docs))
    cell.show(
      .folder(FolderCell.Content(folder: folder, rename: rename, actions: w.controller)), id: "folder-\(docs)",
      indent: 0)
    #expect(w.controller.folderPopover.restingOn == nil)
  }

  /// The row stays lit while its folder's popover shows, with the pointer
  /// gone from it, and only its own.
  @Test func theRowStaysLitWhileItsPopoverShows() throws {
    let w = PinWindow()
    let docs = w.host.addFolder("Docs", open: false)
    let trip = w.host.addFolder("Trip", open: false)
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
    let folder = try #require(w.model.pinnedItems.first { $0.folder?.folderID == docs }?.folder)
    let cell = FolderCell(frame: NSRect(x: 0, y: 0, width: 240, height: Metrics.Row.pitch))
    let window = NSWindow(
      contentRect: cell.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = cell
    cell.show(
      .folder(FolderCell.Content(folder: folder, actions: w.controller, model: w.model)), id: "folder-\(docs)",
      indent: 0)
    cell.layoutSubtreeIfNeeded()
    #expect(cell.pill.fill == nil)
    w.model.folderPopoverFolder = docs
    cell.layoutSubtreeIfNeeded()
    // Nor does its tooltip show over the popover.
    #expect(cell.pill.fill == SidebarFill.hoverColor && cell.box.titleTooltip == nil)
    w.model.folderPopoverFolder = trip
    cell.layoutSubtreeIfNeeded()
    #expect(cell.pill.fill == nil && cell.box.titleTooltip == TitleTooltip(title: "Docs", hint: .rename))
  }
}

// MARK: The panel

/// What the popover asked the window to do.
@MainActor
final class RecordingFolderPopoverActions: FolderPopoverActions {
  private(set) var calls: [String] = []

  func openPin(_ pinID: PinID) { calls.append("openPin \(pinID)") }
  func showSplit(of tabID: TabID) { calls.append("showSplit \(tabID)") }
  func removePin(_ pinID: PinID) { calls.append("removePin \(pinID)") }
  func closeKeepingPin(_ pinID: PinID) { calls.append("closeKeepingPin \(pinID)") }
  func closeSplit(of tabID: TabID) { calls.append("closeSplit \(tabID)") }
  func copyLink(ofPin pinID: PinID) { calls.append("copyLink \(pinID)") }
  func copyLinks(ofPins pinIDs: [PinID]) { calls.append("copyLinks \(pinIDs.joined(separator: " "))") }
}

@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct FolderPopoverViewTests {
  let w = PinWindow()
  let docs: FolderID
  let actions = RecordingFolderPopoverActions()
  /// The windows the tests' views are in, kept until the process ends.
  private static var windows: [NSWindow] = []

  init() {
    docs = w.host.addFolder("Docs", open: false)
  }

  @discardableResult
  /// Pins `titles` in the folder, at URLs whose letters only their titles
  /// share: "example" holds "pl".
  private func add(_ titles: String...) -> [PinID] {
    titles.map { w.host.addPin(url: "https://\($0.lowercased()).test/", title: $0, folder: docs) }
  }

  /// The popover's content, in a window, at its size for its tabs.
  private func popover(actions: (any FolderPopoverActions)? = nil) -> FolderPopoverView {
    let view = FolderPopoverView(model: w.model, folderID: docs, actions: actions ?? self.actions)
    view.layoutSubtreeIfNeeded()
    let size = NSSize(width: Metrics.FolderPopover.width, height: Metrics.FolderPopover.height(tabCount: view.tabCount))
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    Self.windows.append(window)
    view.layoutSubtreeIfNeeded()
    return view
  }

  private func type(_ text: String, in view: FolderPopoverView) {
    view.field.stringValue = text
    view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: view.field))
    view.layoutSubtreeIfNeeded()
  }

  private func titles(_ view: FolderPopoverView) -> [String] { view.rows.map(\.title) }

  /// Text an input method is composing holds the popover, as typed text
  /// does (a review finding).
  @Test func textBeingComposedHoldsIt() throws {
    add("Spec")
    let view = popover()
    var uses = 0
    view.onUse = { uses += 1 }
    let window = try #require(view.window)
    window.makeFirstResponder(view.field)
    let editor = try #require(view.field.currentEditor() as? NSTextView)
    let changed = Notification(name: NSControl.textDidChangeNotification, object: view.field)
    editor.setMarkedText("k", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    view.controlTextDidChange(changed)
    #expect(uses == 1)
  }

  private func rowView(_ index: Int, in view: FolderPopoverView) throws -> FolderPopoverRowView {
    try #require(view.table.view(atColumn: 0, row: index, makeIfNecessary: true) as? FolderPopoverRowView)
  }

  private func click(_ index: Int, in view: FolderPopoverView) throws {
    let row = try rowView(index, in: view)
    let point = row.convert(NSPoint(x: 40, y: row.bounds.midY), to: nil)
    func event(_ type: NSEvent.EventType) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: row.window?.windowNumber ?? 0,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    row.mouseDown(with: try event(.leftMouseDown))
    row.mouseUp(with: try event(.leftMouseUp))
  }

  /// The view's size for one row, more than fit and none, each at its
  /// size and at the least the window allows.
  @Test func itLaysOutSoundly() {
    add("Spec")
    let one = FolderPopoverView(model: w.model, folderID: docs, actions: actions)
    let width = Metrics.FolderPopover.width
    expectSoundLayout(
      of: one, sizes: [NSSize(width: width, height: Metrics.FolderPopover.height(tabCount: 1)), NSSize(width: width, height: 60)])
    // A split's row, its titles cut to share the row.
    let long = String(repeating: "A long title ", count: 5)
    w.host.addSplit(("https://news.test/", long), ("https://plan.test/", long), folder: docs)
    for index in 0..<12 { add("Tab\(index)") }
    let many = FolderPopoverView(model: w.model, folderID: docs, actions: actions)
    expectSoundLayout(of: many, sizes: [NSSize(width: width, height: Metrics.FolderPopover.height(tabCount: 14))])
    let none = popover()
    type("zzz", in: none)
    #expect(none.rows.isEmpty)
    #expect(!none.emptyLabel.isHidden && none.scrollView.isHidden)
    #expect(none.emptyLabel.stringValue == "No tabs matching that search")
    none.removeFromSuperview()
    expectSoundLayout(of: none, sizes: [NSSize(width: width, height: Metrics.FolderPopover.height(tabCount: 14))])
  }

  /// A regression: the text for no match was one line, cut short in a longer
  /// language. It wraps, inside the popover of a folder of one tab, which keeps
  /// its size while the user searches.
  @Test func aLongTextForNoMatchWraps() {
    add("Spec")
    let view = popover()
    type("zzz", in: view)
    let label = view.emptyLabel
    let line = label.frame
    #expect(view.convert(line, from: label.superview).midY == 71.5)
    label.stringValue = "Keine Tabs entsprechen dieser langen Suche"
    view.layoutSubtreeIfNeeded()
    let wrapped = view.convert(label.frame, from: label.superview)
    #expect(wrapped.height == 2 * line.height && wrapped.minX >= 10 && wrapped.maxX <= view.bounds.maxX - 10)
    #expect(wrapped.minY > 48 && wrapped.maxY < view.bounds.maxY, "\(wrapped)")
  }

  /// The view follows the folder's tabs, after a layout pass with nothing
  /// telling it, keeping the text and the highlighted tab.
  @Test func itFollowsTheFoldersTabs() throws {
    let pins = add("Plan", "Spec", "Planner")
    let view = popover()
    #expect(view.field.placeholderString == "Search Docs…")
    type("pl", in: view)
    view.moveHighlight(by: 1)
    #expect(titles(view) == ["Plan", "Planner"])
    w.host.removePin(pins[0])
    runLoopTurn()
    view.layoutSubtreeIfNeeded()
    #expect(titles(view) == ["Planner"])
    #expect(view.highlighted == 0)
    #expect(view.field.stringValue == "pl")
    #expect(view.tabCount == 2)
  }

  /// "A click": the tab shows, and the popover closes.
  @Test func aClickShowsTheTab() throws {
    let pins = add("Spec", "Plan")
    let view = popover()
    var chosen = 0
    view.onChoose = { chosen += 1 }
    try click(0, in: view)
    #expect(actions.calls == ["openPin \(pins[0])"])
    #expect(chosen == 1)
  }

  /// "Return", "Down and Up" and "Return with no match".
  @Test func theKeysMoveTheHighlightAndChoose() {
    let pins = add("Walnut", "Kiwi", "Fig")
    let view = popover()
    #expect(view.highlighted == 0)
    view.perform(.moveSelection(1))
    view.perform(.moveSelection(-1))
    view.perform(.moveSelection(-1))
    #expect(view.highlighted == 2)
    type("ki", in: view)
    #expect(view.highlighted == 0)
    view.perform(.submit(.usual))
    #expect(actions.calls == ["openPin \(pins[1])"])
    type("ir", in: view)
    view.perform(.submit(.usual))
    #expect(actions.calls == ["openPin \(pins[1])"])
    var escaped = false
    view.onEscape = { escaped = true }
    view.perform(.cancel)
    #expect(escaped)
  }

  /// "A split": a click shows it, and its titles share the row, a short one
  /// whole.
  @Test func aClickShowsTheSplit() throws {
    let long = String(repeating: "A long title ", count: 5)
    let pins = w.host.addSplit(("https://news.example/", "News"), ("https://plan.example/", long), folder: docs)
    w.controller.openPin(pins[0])
    let tab = try #require(w.host.boundTab(of: pins[0]))
    let view = popover()
    let row = try rowView(0, in: view)
    row.layoutSubtreeIfNeeded()
    let icons = row.iconViews.map { $0.convert($0.bounds, to: row).minX }
    #expect(icons.count == 2 && icons[1] - icons[0] == 20)
    let widths = row.titleLabels.map(\.frame.width)
    // As wide as the rest of the row, less the line between them.
    #expect(widths[0] + widths[1] > 115, "\(widths)")
    #expect(widths[0] >= row.titleLabels[0].intrinsicContentSize.width - 0.5 && widths[1] > widths[0], "\(widths)")
    try click(0, in: view)
    #expect(actions.calls == ["showSplit \(tab.tabID)"])
  }

  /// "A split" that isn't open: it opens, with the keyboard in its leading
  /// page, as from its row.
  @Test func aClickOpensAClosedSplit() throws {
    let pins = w.host.addSplit(("https://news.test/", "News"), ("https://plan.test/", "Plan"), folder: docs)
    let view = popover(actions: w.controller)
    try click(0, in: view)
    let news = try #require(w.host.boundTab(of: pins[0]))
    #expect(w.model.activeTabID == news.tabID)
    #expect(w.model.shownSplit != nil)
  }

  /// "A row's menu": Copy Link, or a split's Copy Links, which holds the
  /// popover, as an arrow key does.
  @Test func aRowsMenuCopiesItsLink() throws {
    let pins = add("Spec")
    let split = w.host.addSplit(("https://news.test/", "News"), ("https://plan.test/", "Plan"), folder: docs)
    let view = popover()
    var uses = 0
    view.onUse = { uses += 1 }
    let row = try rowView(0, in: view)
    let menu = try #require(row.menu(for: NSEvent()))
    #expect(menu.items.map(\.title) == ["Copy Link"])
    let item = try #require(menu.items.first)
    NSApp.sendAction(try #require(item.action), to: item.target, from: item)
    #expect(uses == 1)
    view.perform(.moveSelection(1))
    #expect(uses == 2)
    let links = try #require(try rowView(1, in: view).menu(for: NSEvent())?.items.first)
    #expect(links.title == "Copy Links")
    NSApp.sendAction(try #require(links.action), to: links.target, from: links)
    #expect(actions.calls == ["copyLink \(pins[0])", "copyLinks \(split[0]) \(split[1])"])
  }

  /// "Buttons on the popover's rows": the button under the pointer, and
  /// what it does, which shows no tab.
  @Test func theRowsButtons() throws {
    let pins = add("Spec", "Plan")
    w.controller.openPin(pins[0])
    let view = popover()
    view.layoutSubtreeIfNeeded()
    let spec = try rowView(0, in: view)
    let plan = try rowView(1, in: view)
    #expect(spec.button.isHidden && plan.button.isHidden)
    plan.onHover?(true)
    #expect(!plan.button.isHidden && spec.button.isHidden)
    #expect(plan.button.help == "Remove Pin")
    #expect(view.highlighted == 1)
    plan.button.performClick(nil)
    spec.button.performClick(nil)
    #expect(spec.button.help == "Close and Keep Pinned")
    #expect(actions.calls == ["removePin \(pins[1])", "closeKeepingPin \(pins[0])"])
  }

  /// "A page of a split": − on the shown split closes both its pages.
  @Test func aSplitsPagesHaveItsButton() throws {
    let pins = w.host.addSplit(("https://news.example/", "News"), ("https://plan.example/", "Plan"), folder: docs)
    w.controller.openPin(pins[0])
    let tab = try #require(w.host.boundTab(of: pins[0]))
    let view = popover()
    try rowView(0, in: view).button.performClick(nil)
    #expect(actions.calls == ["closeSplit \(tab.tabID)"])
  }

  /// "Removing a tab", "While searching" and "The selected tab", acted on
  /// by the window: the rows follow, with the text kept.
  @Test func theRowsFollowWhatTheButtonsDo() throws {
    let pins = add("Plan", "Planner", "Spec")
    w.controller.openPin(pins[2])
    let view = popover(actions: w.controller)
    type("pl", in: view)
    try rowView(0, in: view).button.performClick(nil)
    runLoopTurn()
    view.layoutSubtreeIfNeeded()
    #expect(titles(view) == ["Planner"])
    #expect(view.field.stringValue == "pl")
    type("", in: view)
    let spec = try rowView(1, in: view)
    #expect(spec.button.help == "Close and Keep Pinned")
    spec.button.performClick(nil)
    runLoopTurn()
    view.layoutSubtreeIfNeeded()
    #expect(w.host.boundTab(of: pins[2]) == nil)
    #expect(titles(view) == ["Planner", "Spec"])
    #expect(view.rows.map(\.button) == [.removePin, .removePin])
  }
}

// MARK: Showing the panel

/// A browser window that notes being given the keyboard and the presses it
/// gets, in order.
private final class PressOrderWindow: NSWindow {
  private(set) var events: [String] = []

  func noteTheKeyboard() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(gotTheKeyboard), name: NSWindow.didBecomeKeyNotification, object: self)
  }

  @objc private func gotTheKeyboard() { events.append("key") }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { events.append("press") }
  }
}

@MainActor
@Suite(.serialized)
struct FolderPopoverPresenterTests {
  let w = PinWindow()
  let docs: FolderID

  init() {
    docs = w.host.addFolder("Docs", open: false)
    w.host.addPin(url: "https://spec.example/", title: "Spec", folder: docs)
  }

  /// An animation whose view gets no frames, as when its window closes as
  /// it shrinks away, still ends, by its deadline (a leak CodeRabbit found:
  /// the display link held it, and it the panel and the window).
  @Test func itEndsWithoutFrames() {
    let panel = NSPanel(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
    panel.isReleasedWhenClosed = false
    let view = NSView()
    view.wantsLayer = true
    let animation = FolderPopoverAnimation(panel: panel, view: view, anchor: .zero, showing: false, from: 1)
    var ended = false
    animation.onEnd = { ended = true }
    animation.start()
    let limit = Date.now + 5
    while !ended, Date.now < limit { RunLoop.main.run(until: .now + 0.05) }
    #expect(ended)
    #expect(panel.alphaValue == 0)
  }

  @Test func whileItShowsTheWindowCountsItAsAPopoverAndKey() throws {
    let presenter = w.controller.folderPopoverPresenter
    presenter.reducesMotion = { true }
    let window = w.controller.browserWindow
    window.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 700), display: false)
    let row = NSView(frame: NSRect(x: 20, y: 300, width: 200, height: 40))
    try #require(window.contentView).addSubview(row)
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    presenter.showPopover(of: docs, beside: row)
    let panel = try #require(presenter.panel)
    #expect(w.model.isSidebarPopoverOpen)
    #expect(panel.parent === window)
    #expect(panel.appearance == window.effectiveAppearance)
    #expect(panel.frame.width == Metrics.FolderPopover.width)
    #expect(presenter.isKey)
    #expect(w.model.isWindowKey)
    #expect(window.isKeyForHover)
    presenter.hidePopover()
    #expect(!w.model.isSidebarPopoverOpen)
    #expect(panel.parent == nil && !panel.isVisible)
  }

  /// It grows in, transparent and small, and takes the keyboard once it has
  /// grown; it shrinks away before it closes.
  @Test func itGrowsInThenTakesTheKeyboardAndShrinksAwayBeforeClosing() throws {
    let presenter = w.controller.folderPopoverPresenter
    presenter.reducesMotion = { false }
    let window = w.controller.browserWindow
    window.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 700), display: false)
    let row = NSView(frame: NSRect(x: 20, y: 300, width: 200, height: 40))
    try #require(window.contentView).addSubview(row)
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    presenter.showPopover(of: docs, beside: row)
    let panel = try #require(presenter.panel)
    let layer = try #require(presenter.view?.layer)
    let appearing = try #require(presenter.appearing)
    #expect(panel.alphaValue == 0)
    #expect(!CATransform3DIsIdentity(layer.sublayerTransform))
    #expect(!presenter.isKey)
    appearing.finishNow()
    #expect(panel.alphaValue == 1)
    #expect(CATransform3DIsIdentity(layer.sublayerTransform))
    #expect(presenter.appearing == nil)
    #expect(presenter.isKey)
    presenter.hidePopover()
    #expect(panel.isVisible)
    try #require(presenter.leaving.first).finishNow()
    #expect(panel.parent == nil && !panel.isVisible)
    #expect(presenter.leaving.isEmpty)
  }

  /// A press in the browser window gives it the keyboard back before it goes
  /// on, also while the popover shrinks away. AppKit took it for the click
  /// that brings the window forward, so a click on the folder's row only
  /// closed the popover, and it took a second one to open the folder.
  @Test(arguments: [false, true])
  func aPressOutsideGivesTheKeyboardBackFirst(whileLeaving: Bool) throws {
    let clock = FolderPopoverTestClock()
    w.model.isWindowKey = true
    let controller = FolderPopoverController(model: w.model, clock: clock)
    let presenter = FolderPopoverPresenter(model: w.model, controller: controller, actions: nil)
    controller.presenter = presenter
    presenter.reducesMotion = { false }
    let window = PressOrderWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: .titled, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let row = NSView(frame: NSRect(x: 20, y: 300, width: 200, height: 40))
    try #require(window.contentView).addSubview(row)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    controller.rowHoverChanged(docs, isHovered: true, row: row)
    clock.advance(by: .milliseconds(500))
    try #require(presenter.appearing).finishNow()
    try #require(presenter.isKey)
    window.noteTheKeyboard()
    if whileLeaving { controller.dismiss() }
    #expect(window.events.isEmpty)
    let press = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: row.convert(NSPoint(x: 100, y: 20), to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    NSApp.sendEvent(press)
    #expect(window.events == ["key", "press"])
    #expect(controller.shown == nil)
    presenter.leaving.forEach { $0.finishNow() }
  }

  /// The panel readied while the pointer rests is on the screen, transparent
  /// and letting clicks through, and is the one that shows; a rest that ends
  /// without it closes it.
  @Test func thePanelReadiedDuringTheRestIsTheOneThatShows() throws {
    let presenter = w.controller.folderPopoverPresenter
    presenter.reducesMotion = { true }
    let window = w.controller.browserWindow
    window.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 700), display: false)
    let row = NSView(frame: NSRect(x: 20, y: 300, width: 200, height: 40))
    try #require(window.contentView).addSubview(row)
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    presenter.preparePopover(beside: row)
    let prepared = try #require(presenter.prepared)
    #expect(prepared.parent === window && prepared.isVisible)
    #expect(prepared.alphaValue == 0 && prepared.ignoresMouseEvents)
    presenter.cancelPreparation()
    #expect(presenter.prepared == nil && !prepared.isVisible)
    presenter.preparePopover(beside: row)
    presenter.showPopover(of: docs, beside: row)
    let panel = try #require(presenter.panel)
    #expect(panel === prepared)
    #expect(panel.alphaValue == 1 && !panel.ignoresMouseEvents)
    presenter.hidePopover()
  }
}
