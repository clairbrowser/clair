// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The split the window shows: its two tabs, leading pane first, its ratio,
/// and which pane is focused.
struct ShownSplit: Equatable {
  let leadingID: TabID
  let trailingID: TabID
  let ratio: Double
  /// The pane holding the active tab, or the parent of the active Peek.
  let focusedIndex: Int

  var paneIDs: [TabID] { [leadingID, trailingID] }

  /// The pane showing `tabID`, or nil.
  func index(of tabID: TabID) -> Int? {
    paneIDs.firstIndex(of: tabID)
  }
}

/// The rules of split view in the window, kept apart from the views so they
/// can be tested.
enum SplitLogic {
  // MARK: The shown split

  /// Whether `tab`, which became active, is the new pane asked for beside
  /// `target`: a tab on its new tab page that the window didn't list in `known`,
  /// split with `target` or, for a pinned tab or favorite, with a new copy of
  /// its page.
  static func isNewPane(_ tab: (any ClairTab)?, of target: TabID, known: Set<TabID>) -> Bool {
    guard let tab, tab.isNewTabPage, !known.contains(tab.tabID), tab.splitPartnerID != ClairTabIDNone else {
      return false
    }
    return tab.splitPartnerID == target || !known.contains(tab.splitPartnerID)
  }

  /// Whether a split's new pane `tab` goes as its command bar closes: when no
  /// page was chosen and it's still on its new tab page, as another app's link
  /// may have loaded one.
  static func closesNewPane(_ tab: (any ClairTab)?, opened: Bool) -> Bool {
    !opened && tab?.isNewTabPage == true
  }

  /// The split the window shows while `activeTabID` is active: the active
  /// tab's, or the active Peek's parent's, while its partner is among `tabs`.
  static func shownSplit(activeTabID: TabID, in tabs: [any ClairTab]) -> ShownSplit? {
    guard let active = tabs.first(where: { $0.tabID == activeTabID }) else { return nil }
    var shown = active
    if active.peekParentID != ClairTabIDNone, let parent = tabs.first(where: { $0.tabID == active.peekParentID }) {
      shown = parent
    }
    guard let (leading, trailing) = TabListLogic.panes(of: shown, in: tabs) else { return nil }
    return ShownSplit(
      leadingID: leading.tabID, trailingID: trailing.tabID, ratio: leading.splitRatio,
      focusedIndex: shown.tabID == leading.tabID ? 0 : 1)
  }

  // MARK: Panes

  /// Arc's gap between the panes, where the divider sits.
  static let gap: CGFloat = 10
  /// The narrowest a pane's page gets, as Dia's (docs/reference/dia.md),
  /// while there's room for two such pages.
  static let minimumPageWidth: CGFloat = 210
  /// The divider this near the centre makes the panes equal.
  static let snapDistance: CGFloat = 12

  /// The ratio the panes show in a page area `width` wide, for a split whose
  /// ratio is `ratio`: each page keeps at least `minimumPageWidth`, taken from
  /// the wider pane, and the panes are equal where two such pages don't fit.
  /// The split keeps its own ratio, which shows again once there's room.
  static func shownRatio(_ ratio: Double, width: CGFloat) -> Double {
    let room = width - gap
    guard room >= 2 * minimumPageWidth else { return 0.5 }
    let least = Double(minimumPageWidth / room)
    return min(max(ratio, least), 1 - least)
  }

  /// The panes' frames in the page area `area`, leading first, the leading
  /// pane taking `ratio` of the width left beside the gap, as far as both
  /// pages keep their least width (`shownRatio`).
  static func paneFrames(in area: CGRect, ratio: Double) -> [CGRect] {
    let room = max(0, area.width - gap)
    let leading = (room * CGFloat(shownRatio(ratio, width: area.width))).rounded()
    return [
      CGRect(x: area.minX, y: area.minY, width: leading, height: area.height),
      CGRect(x: area.minX + leading + gap, y: area.minY, width: room - leading, height: area.height),
    ]
  }

  /// The gap's frame between the panes.
  static func dividerFrame(in area: CGRect, ratio: Double) -> CGRect {
    let panes = paneFrames(in: area, ratio: ratio)
    return CGRect(x: panes[0].maxX, y: area.minY, width: gap, height: area.height)
  }

  /// The ratio the divider gives with its centre at `x` in a page area
  /// `width` wide: each pane's page stays at least `minimumPageWidth` wide,
  /// unless the area is too narrow for two such pages, when `current` holds.
  static func ratio(forDividerAt x: CGFloat, width: CGFloat, current: Double) -> Double {
    let room = width - gap
    guard room > 0 else { return current }
    guard room >= 2 * minimumPageWidth else { return current }
    let leading = min(max(x - gap / 2, minimumPageWidth), room - minimumPageWidth)
    return Double(leading / room)
  }

  /// The ratio the divider gives while dragged and when let go: equal panes
  /// within `snapDistance` of the page area's centre.
  static func snappedRatio(forDividerAt x: CGFloat, width: CGFloat, current: Double) -> Double {
    if abs(x - width / 2) <= snapDistance, width - gap >= 2 * minimumPageWidth {
      return 0.5
    }
    return ratio(forDividerAt: x, width: width, current: current)
  }

  // MARK: The split button's menus

  enum MenuEntry: Equatable {
    /// A heading, which can't be chosen.
    case heading(String)
    /// A Today tab to split with.
    case tab(TabID, title: String)
    case newTab
    case moveLeft(isEnabled: Bool)
    case moveRight(isEnabled: Bool)
    case separateTabs
    case closeThisTab
    case separator

    var title: String {
      switch self {
      case .heading(let title), .tab(_, let title): title
      case .newTab:
        String(
          localized: "New Tab", bundle: #bundle,
          comment: "Item of the menu that splits a tab: opens a new tab beside it.")
      case .moveLeft:
        String(
          localized: "Move Left", bundle: #bundle,
          comment: "Item of a split pane's menu. Moves the pane one place to the left.")
      case .moveRight:
        String(
          localized: "Move Right", bundle: #bundle,
          comment: "Item of a split pane's menu. Moves the pane one place to the right.")
      case .separateTabs:
        String(
          localized: "Separate Tabs", bundle: #bundle,
          comment: "Menu item of a split view, in the sidebar and the menu bar. Ends the split, keeping its tabs.")
      case .closeThisTab:
        String(
          localized: "Close This Tab", bundle: #bundle, comment: "Item of a split pane's menu. Closes that pane's tab.")
      case .separator: ""
      }
    }
  }

  static let splitWithTabTitle = String(
    localized: "Split with Tab", bundle: #bundle,
    comment: "Menu item of a tab, in the sidebar and the Tabs menu. Shows it side by side with another tab.")

  /// The Today tabs a split can be made with, in the sidebar's order: every
  /// Today row but `tabID` and the tabs already in a split.
  static func candidates(for tabID: TabID, today: [any ClairTab]) -> [any ClairTab] {
    TabListLogic.rows(today).filter { $0.tabID != tabID && $0.splitPartnerID == ClairTabIDNone }
  }

  /// The split button's menu on a single page: "Split with Tab", the Space's
  /// other Today tabs, a divider and New Tab, as in Dia.
  static func singlePageMenu(shown tabID: TabID, today: [any ClairTab]) -> [MenuEntry] {
    [.heading(splitWithTabTitle)] + candidates(for: tabID, today: today).map { .tab($0.tabID, title: title(of: $0)) }
      + [.separator, .newTab]
  }

  /// The split button's menu in a pane: Move Left or Move Right, a divider,
  /// Separate Tabs and Close This Tab.
  static func paneMenu(isLeading: Bool) -> [MenuEntry] {
    [.moveLeft(isEnabled: !isLeading), .moveRight(isEnabled: isLeading), .separator, .separateTabs, .closeThisTab]
  }

  /// A tab menu's Split with Tab › submenu: the other Today tabs, then New
  /// Tab.
  static func splitWithTabSubmenu(for tabID: TabID, today: [any ClairTab]) -> [MenuEntry] {
    candidates(for: tabID, today: today).map { .tab($0.tabID, title: title(of: $0)) } + [.separator, .newTab]
  }

  /// What a row reads: its custom name, or its title.
  static func title(of tab: any ClairTab) -> String {
    if let name = tab.name, !name.isEmpty { return name }
    return tab.title.isEmpty ? (tab.displayHost ?? tab.urlText) : tab.title
  }

  // MARK: Dragging a tab onto the page

  /// Where a dragged tab lands on the page.
  enum DropZone: Hashable {
    /// A split with the shown page, the dragged tab on this side.
    case half(SplitSide)
    /// In place of this pane's tab, while the page is split.
    case pane(Int)
  }

  /// What the drop zone on `side` reads.
  static func dropLabel(for side: SplitSide) -> String {
    side == .leading
      ? String(
        localized: "Add Left Split", bundle: #bundle,
        comment: "On the left half of the page while a tab is dragged over it: dropping opens the tab there, beside the page.")
      : String(
        localized: "Add Right Split", bundle: #bundle,
        comment: "On the right half of the page while a tab is dragged over it: dropping opens the tab there, beside the page.")
  }

  /// How far into the page area a drag still belongs to the docked sidebar
  /// beside it, so one that strays over the edge moves no page.
  static let sidebarBand: CGFloat = 40

  /// Whether a drag at `point` in the page area `area` is still the docked
  /// sidebar's, and the page offers nothing.
  static func belongsToSidebar(_ point: CGPoint, in area: CGRect, sidebarIsDocked: Bool) -> Bool {
    sidebarIsDocked && point.x < area.minX + sidebarBand
  }

  /// The drop zone under `point` in a page area: the half under it, or,
  /// while split, the pane under it, the gap counting as the nearer pane.
  /// `dividerMidX`, the divider's centre where it is now, says where the
  /// panes meet; the split's ratio does without it.
  static func dropZone(
    at point: CGPoint, in area: CGRect, split: ShownSplit?, dividerMidX: CGFloat? = nil
  ) -> DropZone? {
    guard area.contains(point) else { return nil }
    guard let split else {
      return .half(point.x < area.midX ? .leading : .trailing)
    }
    let divider = dividerMidX ?? dividerFrame(in: area, ratio: split.ratio).midX
    return .pane(point.x < divider ? 0 : 1)
  }

  /// Whether a dragged item makes a drop zone over the page: a tab or pin
  /// that isn't shown there already and isn't a split row, open or not
  /// (`isPinnedSplit`, a pinned split's pin).
  static func acceptsDrop(
    of tab: (any ClairTab)?, isPinnedSplit: Bool = false, shown split: ShownSplit?, activeTabID: TabID
  ) -> Bool {
    if isPinnedSplit { return false }
    guard let tab else { return true }
    if tab.splitPartnerID != ClairTabIDNone { return false }
    if let split { return !split.paneIDs.contains(tab.tabID) }
    return tab.tabID != activeTabID && tab.peekParentID == ClairTabIDNone
  }

  /// Arc's portrait card for a tab dragged over the page.
  static let dragCardSize = CGSize(width: 216, height: 250)
  /// How long the page takes to slide aside, and two swapped panes to change
  /// places, ease-out, as in Arc. Tests lengthen it.
  static var slideDuration: TimeInterval = 0.2

  /// Whether the panes went from `old` to `new` by changing places.
  static func isSwap(from old: [TabID], to new: [TabID]) -> Bool {
    old.count == 2 && old != new && Array(old.reversed()) == new
  }

  // MARK: The link status

  /// What the link status reads for a link `url`, with `modifiers` held:
  /// Option names the split, and Shift the Peek while the Peek preference is
  /// on, but in a Peek, where it opens a tab.
  static func linkStatus(
    url: String, modifiers: NSEvent.ModifierFlags, opensPeekOnShiftClick: Bool, inPeek: Bool
  ) -> String {
    let flags = modifiers.intersection([.option, .shift, .command, .control])
    if flags == .option {
      return String(
        localized: "Open \(url) in Split View", bundle: #bundle,
        comment: "Status at the page's bottom while Option is held over a link. The placeholder is the link's address.")
    }
    if flags == .shift && opensPeekOnShiftClick && !inPeek {
      return String(
        localized: "Open \(url) in Peek", bundle: #bundle,
        comment: """
          Status at the page's bottom while Shift is held over a link. Peek is a window over the page that \
          previews the link. The placeholder is the link's address.
          """)
    }
    return url
  }
}

/// The actions split view takes in the window.
@MainActor
protocol SplitActions: AnyObject {
  /// Shows a split with the pane focused last, as its row's click does.
  func showSplit(of tabID: TabID)
  func split(tab tabID: TabID, with otherID: TabID, side: SplitSide)
  /// A new tab page beside `tabID`, with the command bar on it.
  func splitWithNewTab(_ tabID: TabID)
  func swapSplit(of tabID: TabID)
  func separateSplit(of tabID: TabID)
  /// Closes both panes, or a pinned split's pages (Close and Keep Pinned).
  func closeSplit(of tabID: TabID)
  func replacePane(of tabID: TabID, with newTabID: TabID)
  func setSplitRatio(_ ratio: Double, of tabID: TabID)
  func separatePinnedSplit(_ splitID: PinnedSplitID)
  /// Duplicate in a split's menu: copies of its pages as a new Today split.
  func duplicateSplit(of tabID: TabID)
  func duplicatePinnedSplit(_ splitID: PinnedSplitID)
  /// Focuses a pane, as a click in it does.
  func focusPane(_ tabID: TabID)
  /// A tab menu's Split with Tab › items for a Today tab, or a pin.
  func splitWithTabItems(tab: TabID?, pin: PinID?) -> [MenuBuilder.Entry]
}
