// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The window's split view.
extension BrowserWindowController: SplitActions {
  /// Wires the divider, the panes' hover, drops on the page and the
  /// modifier keys the link status reads.
  func setUpSplitView() {
    // The ratio the user chose with the divider, which the engine keeps.
    panes.onRatioChosen = { [weak self] ratio, split in
      self?.browser?.setSplitRatio(ratio, of: split.leadingID)
    }
    for (index, band) in pageArea.paneHoverBands.enumerated() {
      band.onHover = { [weak model] inside in
        guard let model else { return }
        if inside {
          model.hoveredPane = index
        } else if model.hoveredPane == index {
          model.hoveredPane = nil
        }
      }
    }
    let drop = pageArea.pageDrop
    // The drop view keeps these, so they take it weakly.
    drop.zone = { [weak self, weak drop] item, point in
      guard let self, let drop else { return nil }
      let tab = self.tab(of: item)
      let isPinnedSplit = item.pinID.flatMap { self.model.spaces.pin($0)?.pinnedSplitID } != nil
      let split = self.model.shownSplit
      // Whether it could join the page at all, whichever tab the page shows.
      guard item.isTabOrPin, tab != nil || item.pinID != nil,
        SplitLogic.acceptsDrop(of: tab, isPinnedSplit: isPinnedSplit, shown: split, activeTabID: ClairTabIDNone),
        let shown = self.pageTab(forDragOf: tab?.tabID),
        SplitLogic.acceptsDrop(of: tab, isPinnedSplit: isPinnedSplit, shown: split, activeTabID: shown)
      else { return nil }
      // Where the panes meet now, the divider dragged or not.
      return SplitLogic.dropZone(
        at: point, in: drop.bounds, split: self.model.shownSplit, dividerMidX: self.pageArea.dividerMidX(in: drop))
    }
    drop.describe = { [weak self] item in
      guard let self else { return (nil, "") }
      if let tab = self.tab(of: item) {
        return (tab.favicon, SplitLogic.title(of: tab))
      }
      if case .pin(let pinID) = item, let pin = self.model.spaces.pin(pinID) {
        return (pin.icon, PinsLogic.title(of: pin, tab: nil))
      }
      return (nil, "")
    }
    drop.onTarget = { [weak model] zone in
      model?.pageDrop = zone
    }
    drop.onDrop = { [weak self] item, zone in
      self?.dropped(item, on: zone)
    }
    drop.onLeave = { [weak self] in
      self?.endPageDragStandIn()
    }
    // The link status follows Option and Shift as they're pressed.
    flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
      MainActor.assumeIsolated {
        guard let self, event.window === self.browserWindow, self.model.statusText != nil else { return }
        self.model.statusModifiers = event.modifierFlags
      }
      return event
    }
  }

  /// The tab whose row the window shows: the active tab, or the active
  /// Peek's parent.
  var shownRowTabID: TabID {
    model.shownPeek?.parentID ?? model.activeTabID
  }

  /// The focused pane's tab while split, or the shown row's tab.
  var focusedPaneTabID: TabID {
    model.shownSplit.map { $0.paneIDs[$0.focusedIndex] } ?? shownRowTabID
  }

  /// The tab a dragged row or tile stands for, while open.
  private func tab(of item: SidebarDragItem) -> (any ClairTab)? {
    switch item {
    case .tab(let tabID): return model.allTabs.first { $0.tabID == tabID }
    case .pin(let pinID):
      guard let pin = model.spaces.pin(pinID), pin.tabID != ClairTabIDNone else { return nil }
      return model.tab(ofPin: pin) ?? PinsLogic.tab(of: pin)
    case .folder, .rows: return nil
    }
  }

  // MARK: The divider

  /// The panes' split view, whose divider is the gap between them.
  var panes: PanesViewController { rootViewController.split.pageArea.panes }

  /// Lets go of the dragged ratio once the engine reports it, or once
  /// the window shows another split or none.
  func settleSplitRatio() {
    guard let live = model.liveSplitRatio else { return }
    guard let split = model.shownSplit, split.paneIDs == model.liveSplitPanes else {
      model.liveSplitRatio = nil
      model.liveSplitPanes = nil
      return
    }
    if abs(split.ratio - live) < 0.001 {
      model.liveSplitRatio = nil
      model.liveSplitPanes = nil
    }
  }

  // MARK: Drops on the page

  /// The tab the page shows for a drag of `tabID` over it: the shown row's,
  /// or, while that's the dragged tab itself, the tab shown before it, which
  /// the page shows in its place as Arc's does, and a drop splits with
  /// (split-view, "Dragging a tab onto the page"). A press on a row selects
  /// it (sidebar, "Selecting on the press"), so a dragged row is the shown
  /// one more often than not. Nil when no other tab can stand in: a drop
  /// then does nothing.
  private func pageTab(forDragOf tabID: TabID?) -> TabID? {
    if let standIn = pageDragStandIn {
      if standIn.dragged == tabID { return standIn.shown }
      endPageDragStandIn()
    }
    let shown = shownRowTabID
    // With no tab, there's none to split.
    guard shown != ClairTabIDNone else { return nil }
    guard let tabID, tabID == shown, model.shownSplit == nil else { return shown }
    guard let previous = tabShown(before: tabID) else { return nil }
    pageDragStandIn = (tabID, previous)
    browser?.activate(tab: previous)
    return previous
  }

  /// The tab the window showed most recently before `tabID`, among its
  /// rows, which isn't a split's or a Peek.
  private func tabShown(before tabID: TabID) -> TabID? {
    let listed = Dictionary(model.allTabs.map { ($0.tabID, $0) }, uniquingKeysWith: { first, _ in first })
    return recents.shownIDs.first { id in
      guard id != tabID, let tab = listed[id] else { return false }
      return tab.splitPartnerID == ClairTabIDNone && tab.peekParentID == ClairTabIDNone
    }
  }

  /// The drag left the page, or ended, without a drop: the dragged tab
  /// shows again where a stand-in took its place.
  func endPageDragStandIn() {
    guard let standIn = pageDragStandIn else { return }
    pageDragStandIn = nil
    browser?.activate(tab: standIn.dragged)
  }

  private func dropped(_ item: SidebarDragItem, on zone: SplitLogic.DropZone) {
    model.pageDrop = nil
    // What it lands on: the stand-in, while the dragged tab's own page had
    // shown.
    let standIn = pageDragStandIn
    pageDragStandIn = nil
    let shown = standIn.flatMap { $0.dragged == tab(of: item)?.tabID ? $0.shown : nil } ?? shownRowTabID
    let pane: TabID? =
      if case .pane(let index) = zone, let split = model.shownSplit { split.paneIDs[index] } else { nil }
    guard let tabID = splitTab(of: item) else { return }
    split(dropping: tabID, on: zone, shown: shown, pane: pane)
  }

  /// The tab a dragged row or tile splits as: a tab itself, or a copy of a
  /// pinned tab's or favorite's page, which stays with its pin, closed or
  /// not.
  private func splitTab(of item: SidebarDragItem) -> TabID? {
    switch item {
    case .tab(let tabID): return tabID
    case .pin(let pinID): return copy(ofPin: pinID)
    // A selection makes no split.
    case .folder, .rows: return nil
    }
  }

  /// A copy of the pin's page in a new Today tab, in the background, or nil
  /// when there's none.
  func copy(ofPin pinID: PinID) -> TabID? {
    guard let copy = browser?.openCopy(ofPin: pinID), copy != ClairTabIDNone else { return nil }
    return copy
  }

  private func split(dropping tabID: TabID, on zone: SplitLogic.DropZone, shown: TabID, pane: TabID?) {
    switch zone {
    case .half(let side):
      browser?.split(tab: shown, with: tabID, side: side)
    case .pane:
      guard let pane else { return }
      browser?.replacePane(of: pane, with: tabID)
    }
  }

  // MARK: Drops on a tab's row

  /// A tab, pinned tab or favorite dropped on the middle of a tab's row: a
  /// split of the row's page and the dropped one, which takes `side` and the
  /// focus. On a pinned tab's row the split is pinned in its place; a pinned
  /// tab's or favorite's page joins a Today tab as a copy, its pin keeping
  /// it, open or not. The list allows no pair of two pins.
  func split(dropping item: SidebarDragItem, onto target: SidebarDragItem, side: SplitSide) {
    guard item != target, item.isTabOrPin, target.isTabOrPin else { return }
    if case .tab(let tabID) = item, case .pin(let pinID) = target,
      pinSplit(dropping: tabID, onPin: pinID, side: side)
    {
      return
    }
    guard let targetID = splitTab(of: target), let droppedID = splitTab(of: item) else { return }
    browser?.split(tab: targetID, with: droppedID, side: side)
  }

  /// Makes a pinned split of a pinned tab and a Today tab, in the pinned
  /// tab's place, and shows it: the pinned tab joins Today with its page, the
  /// two become a split, and the split is pinned, in one turn, so the list
  /// changes once. False, with nothing changed, where a page can't be pinned.
  private func pinSplit(dropping tabID: TabID, onPin pinID: PinID, side: SplitSide) -> Bool {
    let spaces = model.spaces
    guard let browser, let pin = spaces.pin(pinID), let spaceID = pin.spaceID, pin.pinnedSplitID == nil,
      let dropped = model.allTabs.first(where: { $0.tabID == tabID }), PinsLogic.isPinnable(dropped.url),
      model.tab(ofPin: pin).map({ PinsLogic.isPinnable($0.url) }) ?? true
    else { return false }
    let siblings = pin.folderID.map { spaces.folder($0)?.items ?? [] } ?? spaces.pinnedItems(inSpace: spaceID)
    guard let index = siblings.firstIndex(where: { $0.pin?.pinID == pinID }) else { return false }
    let listed = Set(spaces.currentTabs(inSpace: spaceID).map(\.tabID))
    browser.unpin(pinID, to: 0)
    // A closed pinned tab's page opens as it's unpinned, in a tab of its own.
    guard
      let pinTab = pin.tabID != ClairTabIDNone
        ? pin.tabID : spaces.currentTabs(inSpace: spaceID).first(where: { !listed.contains($0.tabID) })?.tabID
    else { return true }
    browser.split(tab: pinTab, with: tabID, side: side)
    spaces.pin(tab: pinTab, inFolder: pin.folderID, at: index)
    // Pinned where it had got to, it keeps the URL it was pinned at.
    if let new = spaces.currentPin(ofTab: pinTab, inSpace: spaceID), new.url != pin.url {
      spaces.setPinnedURL(pin.url, forPin: new.pinID)
    }
    return true
  }

  func splitWithTabItems(tab tabID: TabID?, pin pinID: PinID?) -> [MenuBuilder.Entry] {
    let ownTab = tabID ?? pinID.flatMap { model.spaces.pin($0) }?.tabID ?? ClairTabIDNone
    let favicons = Dictionary(model.allTabs.map { ($0.tabID, $0.favicon) }, uniquingKeysWith: { first, _ in first })
    // Runs `action` on the menu's tab, or on a copy of a pin's page, which
    // stays with its pin, open or not.
    let onOwnTab: (@escaping (TabID) -> Void) -> Void = { [weak self] action in
      guard let self else { return }
      if let tabID {
        action(tabID)
      } else if let pinID, let copy = self.copy(ofPin: pinID) {
        action(copy)
      }
    }
    return SplitLogic.splitWithTabSubmenu(for: ownTab, today: model.tabs).compactMap { entry in
      switch entry {
      case .tab(let other, let title):
        return .icon(title, favicons[other] ?? nil) { [weak self] in
          onOwnTab { self?.split(tab: $0, with: other, side: .trailing) }
        }
      case .newTab:
        return .action(entry.title) { [weak self] in onOwnTab { self?.splitWithNewTab($0) } }
      case .separator:
        return .separator
      default:
        return nil
      }
    }
  }

  // MARK: Menus

  /// View › Add Split View, the plus menu's New Split and the menus' New Tab:
  /// a new tab page as the trailing pane, with the command bar; "Cannot Add
  /// New Pane" while split. Nothing with no tab to split.
  func addSplitView() {
    guard model.shownSplit == nil else {
      showToast(Self.cannotAddPane)
      return
    }
    guard canAddSplitView else { return }
    splitWithNewTab(shownRowTabID)
  }

  /// Whether Add Split View and New Split can be chosen: whenever the window
  /// shows a tab.
  var canAddSplitView: Bool { shownRowTabID != ClairTabIDNone }

  static let cannotAddPane = String(
    localized: "Cannot Add New Pane", bundle: #bundle,
    comment: "Brief notice when View › Add Split View is chosen while the window already shows a split view.")

  /// View › Close Split Pane: the focused pane's tab.
  func closeSplitPane() {
    guard model.shownSplit != nil else { return }
    browser?.close(tab: focusedPaneTabID)
  }

  // MARK: SplitActions

  func showSplit(of tabID: TabID) {
    browser?.showSplit(of: tabID)
  }

  func split(tab tabID: TabID, with otherID: TabID, side: SplitSide) {
    browser?.split(tab: tabID, with: otherID, side: side)
  }

  func splitWithNewTab(_ tabID: TabID) {
    // The command bar opens on the new pane once it's active.
    newPaneRequest = (tabID, Set(model.allTabs.map(\.tabID)))
    browser?.splitWithNewTab(tabID)
  }

  func swapSplit(of tabID: TabID) {
    browser?.swapSplit(of: tabID)
  }

  func separateSplit(of tabID: TabID) {
    browser?.separateSplit(of: tabID)
  }

  func closeSplit(of tabID: TabID) {
    browser?.closeSplit(of: tabID)
  }

  func replacePane(of tabID: TabID, with newTabID: TabID) {
    browser?.replacePane(of: tabID, with: newTabID)
  }

  func setSplitRatio(_ ratio: Double, of tabID: TabID) {
    browser?.setSplitRatio(ratio, of: tabID)
  }

  func separatePinnedSplit(_ splitID: PinnedSplitID) {
    model.spaces.separatePinnedSplit(splitID)
  }

  func duplicateSplit(of tabID: TabID) {
    browser?.duplicateSplit(of: tabID)
  }

  func duplicatePinnedSplit(_ splitID: PinnedSplitID) {
    browser?.duplicatePinnedSplit(splitID)
  }

  func focusPane(_ tabID: TabID) {
    guard tabID != model.activeTabID, model.shownPeek?.parentID != tabID else { return }
    browser?.activate(tab: tabID)
  }

  /// Peek's Open in Split View.
  func openPeekInSplit() {
    guard let peek = model.shownPeek else { return }
    browser?.openPeekInSplit(of: peek.parentID)
  }
}

extension SidebarDragItem {
  /// Whether it's a tab or a pin, which can join a split.
  var isTabOrPin: Bool {
    switch self {
    case .tab, .pin: true
    case .folder, .rows: false
    }
  }

  var pinID: PinID? {
    if case .pin(let pinID) = self { return pinID }
    return nil
  }
}
