// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// split-view spec, "Naming a split": Rename… on a split's row names the
/// split, which then shows as one row with its name, and an empty name makes
/// it a row of chips again.
@MainActor
struct NamedSplitTests {
  let w = PinWindow()
  let news: FakeTab
  let docs: FakeTab

  init() {
    docs = w.browser.addTab(title: "Docs")
    news = w.browser.addTab(title: "News")
    w.browser.split(tab: news.tabID, with: docs.tabID, side: .trailing)
  }

  /// The split's row in the Today list.
  private func splitRow() -> TabListContent? {
    let table = TabList(
      model: w.model, spaceID: w.model.shownSpace?.spaceID, tabs: w.model.tabs, items: w.model.pinnedItems,
      actions: w.controller
    ).table
    return table.rows.lazy.map(\.content).first { content in
      switch content {
      case .split, .namedSplit: true
      default: false
      }
    }
  }

  private func renameItem(_ entries: [MenuBuilder.Entry]) -> (() -> Void)? {
    for entry in entries {
      if case .action("Rename…", let action) = entry { return action }
    }
    return nil
  }

  @Test func keepingTheDefaultNameNamesNothing() {
    let two = NamedSplitCell.Content.defaultName(pageCount: 2)
    #expect(two == "2 Tabs")
    #expect(NamedSplitCell.Content.nameChange(draft: two, current: nil, pageCount: 2) == .unchanged)
    #expect(NamedSplitCell.Content.nameChange(draft: " Reading ", current: nil, pageCount: 2) == .rename("Reading"))
    #expect(NamedSplitCell.Content.nameChange(draft: "", current: "Reading", pageCount: 2) == .clear)
    #expect(NamedSplitCell.Content.nameChange(draft: "", current: nil, pageCount: 2) == .unchanged)
    #expect(NamedSplitCell.Content.nameChange(draft: two, current: "Reading", pageCount: 2) == .rename(two))
  }

  @Test func renameInAChipsMenuNamesTheSplitAndAnEmptyNameUndoesIt() throws {
    guard case .split(let chips) = splitRow() else {
      Issue.record("An unnamed split isn't a row of chips")
      return
    }
    // Either chip's Rename… names the split, not its tab.
    let renameChip = try #require(renameItem(chips.menuItems(1)))
    renameChip()
    #expect(w.model.renaming?.row == .split(news.tabID))
    guard case .namedSplit(let field) = splitRow() else {
      Issue.record("The split being named isn't one row")
      return
    }
    #expect(field.name == nil && field.pageCount == 2 && field.rename != nil)

    w.controller.endRenaming(.split(news.tabID), change: .rename("Reading"))
    #expect(w.model.renaming == nil)
    #expect(w.host.tab(news.tabID)?.splitName == "Reading" && w.host.tab(docs.tabID)?.splitName == "Reading")
    #expect(w.host.tab(news.tabID)?.name == nil && w.host.tab(docs.tabID)?.name == nil)
    guard case .namedSplit(let named) = splitRow() else {
      Issue.record("A named split isn't one row")
      return
    }
    #expect(named.name == "Reading" && named.rename == nil && named.button == .closeSplit)

    // Rename… in the named row's menu, then an empty name: chips again.
    let renameRow = try #require(renameItem(named.menuItems()))
    renameRow()
    #expect(w.model.renaming?.row == .split(news.tabID))
    w.controller.endRenaming(.split(news.tabID), change: .clear)
    #expect(w.host.tab(news.tabID)?.splitName == nil)
    guard case .split = splitRow() else {
      Issue.record("A split whose name was cleared isn't a row of chips")
      return
    }
  }

  /// split-view spec, "Recording dot on a split": a named split's row shows
  /// no dot while one of its pages records, as in Arc.
  @Test func aNamedSplitShowsNoRecordingDot() throws {
    w.controller.endRenaming(.split(news.tabID), change: .rename("Reading"))
    let call = try #require(w.browser.tabs.first { $0.tabID == news.tabID } as? FakeTab)
    w.browser.change(call.with(indicators: [.camera, .microphone]))
    let content = try #require(splitRow())
    guard case .namedSplit = content else {
      Issue.record("A named split whose page records isn't one row")
      return
    }
    let cell = NamedSplitCell(frame: NSRect(x: 0, y: 0, width: 240, height: Metrics.Row.pitch))
    cell.show(content, id: "split", indent: 0)
    cell.layoutSubtreeIfNeeded()
    #expect(cell.recordingDot == nil)
  }

  /// split-view spec, "The pinned split row": − while it's selected, and ×
  /// otherwise, its pages open or not.
  @Test func aPinnedSplitsButtonFollowsTheSelection() throws {
    let ids = w.host.addSplit(("https://mail.example/", "Mail"), ("https://cal.example/", "Calendar"))
    func row() throws -> SplitCell.Content {
      let split = try #require(w.model.pinnedItems.compactMap(\.split).first)
      let content = SplitRows.pinned(
        split, model: w.model, highlighted: w.model.highlightedTab, moveTargets: [], actions: w.controller)
      guard case .split(let chips) = content else { throw NotChips() }
      return chips
    }
    #expect(try row().button == .removePin)
    w.controller.openPin(ids[0])
    #expect(try row().isActive && row().button == .closeKeepingPins)
    let pages = w.model.pinnedItems.compactMap(\.split).flatMap(\.pins).map(\.tabID)
    #expect(pages.count == 2 && !pages.contains(ClairTabIDNone))
    w.browser.setActive(docs.tabID)
    let open = try row()
    #expect(!open.isActive && open.button == .removePin)
    open.onButton()
    #expect(w.model.pinnedItems.compactMap(\.split).isEmpty)
    #expect(pages.allSatisfy { w.host.tab($0) == nil })
    #expect(w.model.activeTabID == docs.tabID)
  }

  private struct NotChips: Error {}

  @Test func aPinnedSplitTakesItsOwnName() throws {
    w.host.addSplit(("https://mail.example/", "Mail"), ("https://cal.example/", "Calendar"))
    let split = try #require(w.host.pinnedItems(inSpace: FakeHost.homeID).compactMap(\.split).first)
    w.controller.endRenaming(.pinnedSplit(split.pinnedSplitID), change: .rename("Work"))
    #expect(w.host.pinnedItems(inSpace: FakeHost.homeID).compactMap(\.split).first?.name == "Work")
    w.controller.endRenaming(.pinnedSplit(split.pinnedSplitID), change: .clear)
    #expect(w.host.pinnedItems(inSpace: FakeHost.homeID).compactMap(\.split).first?.name == nil)
  }
}
