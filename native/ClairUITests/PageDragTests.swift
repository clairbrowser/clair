// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// A row of the sidebar dragged onto the page (split-view, "Dragging a tab
/// onto the page"). A press on a row opens nothing (sidebar, "Opening on the
/// release"), so the page stays as it is under the drag; where the drag
/// carries the tab it shows, it shows the tab before that one in its place,
/// and a drop splits the two, as Arc does.
@MainActor
@Suite(.serialized)
struct PageDragTests {
  let w = PinWindow(suite: "PageDragTests")
  let docs: FakeTab
  let mail: FakeTab

  /// Docs, then Mail, which shows.
  init() {
    docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.resize(to: NSSize(width: 1200, height: 800))
    settle()
  }

  var model: BrowserWindowModel { w.model }
  var drop: PageDropView { w.controller.pageArea.pageDrop }
  var root: NSView { w.controller.rootViewController.view }

  func settle() {
    for _ in 0..<3 {
      runLoopTurn()
      root.layoutSubtreeIfNeeded()
    }
  }

  /// A point over the page's trailing half.
  var trailingHalf: CGPoint { CGPoint(x: drop.bounds.width * 0.75, y: drop.bounds.midY) }

  /// The sidebar's table, as the window has it.
  func table() throws -> TabListTableView {
    func find(_ view: NSView) -> TabListTableView? {
      if let table = view as? TabListTableView { return table }
      return view.subviews.lazy.compactMap(find).first
    }
    return try #require(find(root))
  }

  /// Presses the primary button on the middle of `title`'s row, as the
  /// table takes a press, and with `releases`, lets go there.
  func press(_ title: String, releases: Bool = false) throws {
    let table = try table()
    let row = try #require(
      (0..<table.numberOfRows).first { index in
        (table.view(atColumn: 0, row: index, makeIfNecessary: true) as? TabListCell)?.box.accessibilityLabel()
          == title
      })
    let rect = table.rect(ofRow: row)
    let event = { (type: NSEvent.EventType) in
      try #require(
        NSEvent.mouseEvent(
          with: type, location: table.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil), modifierFlags: [],
          timestamp: 0, windowNumber: self.w.controller.browserWindow.windowNumber, context: nil, eventNumber: 0,
          clickCount: 1, pressure: 1))
    }
    table.mouseDown(with: try event(.leftMouseDown))
    if releases { table.mouseUp(with: try event(.leftMouseUp)) }
    settle()
  }

  /// An unselected row: the page stays as it is, beside a drop zone; the drop
  /// splits the two, the dragged tab in the half it was dropped on.
  @Test func anUnselectedRowMakesASplitWithThePageShown() throws {
    let before = w.browser.commands
    try press("Docs")
    #expect(drop.zone?(.tab(docs.tabID), trailingHalf) == .half(.trailing))
    settle()
    #expect(model.activeTabID == mail.tabID)
    #expect(w.browser.commands == before, "The drag changed the page: \(w.browser.commands.suffix(4))")
    drop.onDrop?(.tab(docs.tabID), .half(.trailing))
    settle()
    #expect(w.browser.commands.contains("split \(mail.tabID) \(docs.tabID) \(SplitSide.trailing.rawValue)"), "\(w.browser.commands.suffix(4))")
    #expect(model.shownSplit?.paneIDs == [mail.tabID, docs.tabID])
  }

  /// The selected row: the page shows the tab shown before it, and the drop
  /// splits with that.
  @Test func theSelectedRowMakesASplitWithThePageShownBefore() throws {
    try press("Mail")
    #expect(model.activeTabID == mail.tabID)
    #expect(drop.zone?(.tab(mail.tabID), trailingHalf) == .half(.trailing))
    settle()
    #expect(model.activeTabID == docs.tabID)
    drop.onDrop?(.tab(mail.tabID), .half(.leading))
    settle()
    #expect(w.browser.commands.contains("split \(docs.tabID) \(mail.tabID) \(SplitSide.leading.rawValue)"), "\(w.browser.commands.suffix(4))")
    #expect(model.shownSplit?.paneIDs == [mail.tabID, docs.tabID])
  }

  /// Regression: the press showed the dragged tab, so the split had left the
  /// page before the drag came over it (split-view, "Dropping on a split
  /// page"). It stays, and the drop replaces the pane under it.
  @Test func anUnselectedRowReplacesAPaneOfTheSplitShown() throws {
    let news = w.browser.addTab(title: "News", url: "https://news.example/", activate: false)
    w.browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    settle()
    try #require(model.shownSplit?.paneIDs == [mail.tabID, docs.tabID])
    try press("News")
    #expect(model.shownSplit?.paneIDs == [mail.tabID, docs.tabID], "The press took the split off the page")
    #expect(drop.zone?(.tab(news.tabID), trailingHalf) == .pane(1))
    drop.onDrop?(.tab(news.tabID), .pane(1))
    settle()
    #expect(model.shownSplit?.paneIDs == [mail.tabID, news.tabID])
  }

  /// A drag that leaves the page, for the sidebar's band at its edge too,
  /// shows the dragged tab again, and one that moves on over the page keeps
  /// the stand-in without asking again.
  @Test func leavingThePageShowsTheDraggedTabAgain() throws {
    try press("Mail")
    #expect(drop.zone?(.tab(mail.tabID), trailingHalf) != nil)
    settle()
    let activations = w.browser.commands.filter { $0.hasPrefix("activate") }.count
    #expect(drop.zone?(.tab(mail.tabID), CGPoint(x: 60, y: 20)) == .half(.leading))
    #expect(w.browser.commands.filter { $0.hasPrefix("activate") }.count == activations)
    #expect(drop.zone?(.tab(mail.tabID), CGPoint(x: 20, y: 20)) == nil)
    settle()
    #expect(model.activeTabID == mail.tabID)
    #expect(model.shownSplit == nil)
    // Twice is once.
    drop.onLeave?()
    #expect(w.browser.commands.filter { $0.hasPrefix("activate") }.count == activations + 1)
  }

  /// With no other tab to show, the page offers no drop zone, and nothing
  /// changes.
  @Test func theOnlyTabHasNothingToSplitWith() throws {
    w.browser.close(tab: docs.tabID)
    settle()
    let before = w.browser.commands
    #expect(drop.zone?(.tab(mail.tabID), trailingHalf) == nil)
    #expect(w.browser.commands == before)
  }

  /// A pinned tab whose page shows: a copy of it splits with the page shown
  /// before, and the pin keeps its own.
  @Test func theSelectedPinMakesASplitWithThePageShownBefore() throws {
    let pinID = w.host.addPin(url: "https://plan.example/", title: "Plan")
    settle()
    try press("Plan", releases: true)
    let pin = try #require(model.spaces.pin(pinID))
    #expect(pin.tabID != ClairTabIDNone && model.activeTabID == pin.tabID, "The click didn't open the pin")
    #expect(drop.zone?(.pin(pinID), trailingHalf) == .half(.trailing))
    settle()
    #expect(model.activeTabID == mail.tabID)
    drop.onDrop?(.pin(pinID), .half(.trailing))
    settle()
    let copy = try #require(w.host.tab(w.host.tab(mail.tabID)?.splitPartnerID ?? ClairTabIDNone))
    #expect(copy.tabID != pin.tabID && copy.pinID == nil && copy.urlText == "https://plan.example/")
    #expect(w.browser.commands.contains("openCopy \(pinID)"), "\(w.browser.commands.suffix(4))")
    #expect(w.host.tab(pin.tabID)?.splitPartnerID == ClairTabIDNone)
  }
}
