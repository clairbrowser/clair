// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import ClairUI

/// One regular window on a fake host with its controller, its preferences in
/// their own suite.
@MainActor
struct PinWindow {
  let host = FakeHost()
  let browser: FakeBrowser
  let controller: BrowserWindowController
  let defaults: UserDefaults

  init(suite: String = #function, profileKind: ProfileKind = .regular) {
    defaults = UserDefaults(suiteName: "PinsTests." + suite)!
    defaults.removePersistentDomain(forName: "PinsTests." + suite)
    browser = FakeBrowser(host: host, profileKind: profileKind)
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), pinsPreferences: PinsPreferences(defaults: defaults))
    browser.clairWindow = controller
  }

  var model: BrowserWindowModel { controller.model }
  var pinTitles: [String] { model.pins.map(\.title) }
  var todayTitles: [String] { TabListLogic.rows(model.tabs).map(\.title) }
}

// MARK: The favorites grid (favorites spec)

struct FavoritesLayoutTests {
  /// Arc's measurements at its default 228 pt sidebar: columns, rows, tile
  /// width and the grid's height for 1 to 9 favorites.
  @Test(arguments: [
    (1, 1, 1, 212.0, 63.0), (2, 2, 1, 102.0, 63.0), (4, 4, 1, 47.0, 63.0),
    (5, 3, 2, 65.333, 118.0), (7, 4, 2, 47.0, 118.0), (8, 4, 2, 47.0, 118.0),
    (9, 3, 3, 65.333, 173.0),
  ])
  func matchesArc(count: Int, columns: Int, rows: Int, tileWidth: Double, height: Double) {
    let layout = FavoritesLayout(count: count, width: SidebarState.defaultWidth)
    #expect(layout.columns == columns)
    #expect(layout.rows == rows)
    #expect(abs(layout.tileWidth - tileWidth) < 0.01)
    #expect(abs(layout.height - height) < 0.01, "height \(layout.height)")
  }

  /// Arc's measurements at other widths (docs/reference/arc-sidebar-rows.md,
  /// "The favorites grid at each width"): at most four across, and fewer once
  /// a tile would be under 47 pt wide.
  @Test(arguments: [
    (4, 228.0, 4, 1, 47.0), (4, 220.0, 2, 2, 98.0), (4, 164.0, 2, 2, 70.0), (4, 500.0, 4, 1, 115.0),
    (3, 173.0, 3, 1, 47.0), (3, 172.0, 2, 2, 74.0),
    (5, 180.0, 3, 2, 49.333), (5, 172.0, 2, 3, 74.0),
    (5, 164.0, 2, 3, 70.0), (9, 164.0, 2, 5, 70.0),
  ])
  func wrapsToTheWidthAsArcDoes(count: Int, width: Double, columns: Int, rows: Int, tileWidth: Double) {
    let layout = FavoritesLayout(count: count, width: width)
    #expect(layout.columns == columns)
    #expect(layout.rows == rows)
    #expect(abs(layout.tileWidth - tileWidth) < 0.01, "tile \(layout.tileWidth)")
  }

  @Test func fiveFillTheSecondRowFromTheLeadingEdge() {
    let layout = FavoritesLayout(count: 5, width: SidebarState.defaultWidth)
    #expect(layout.frame(of: 3).minX == FavoritesLayout.inset)
    #expect(layout.frame(of: 3).minY == FavoritesLayout.inset + FavoritesLayout.tileHeight + FavoritesLayout.gap)
  }

  @Test func aTileDroppedOnTheGridTakesTheSlotUnderIt() {
    let layout = FavoritesLayout(count: 2, width: SidebarState.defaultWidth)
    // Between the two tiles, and past the last.
    #expect(layout.dropIndex(at: CGPoint(x: layout.frame(of: 1).minX - 2, y: 20)) == 1)
    #expect(layout.dropIndex(at: CGPoint(x: 220, y: 20)) == 2)
    #expect(layout.dropIndex(at: CGPoint(x: 10, y: 20)) == 0)
  }

  /// With a drag's slot open, the pointer finds its slot among the cells as
  /// they show, the slot one of them: over the open slot it stays there,
  /// even where the slot adds a row, and over a tile it goes before or after
  /// it as without a slot.
  @Test func anOpenSlotStaysUnderThePointer() {
    // Three favorites at 180 pt and a slot at the end: two rows of two, the
    // slot the second row's second cell.
    let shown = FavoritesLayout(count: 4, width: 180)
    let slot = shown.frame(of: 3)
    #expect(slot.minY > shown.frame(of: 0).maxY)
    #expect(FavoritesLayout.dropIndex(at: CGPoint(x: slot.midX, y: slot.midY), count: 3, openSlot: 3, width: 180) == 3)
    #expect(FavoritesLayout.dropIndex(at: CGPoint(x: slot.minX + 2, y: slot.midY), count: 3, openSlot: 3, width: 180) == 3)
    // Four favorites at 228 pt and a slot after the first: two rows of
    // three, the tiles after it moved along.
    let five = FavoritesLayout(count: 5, width: 228)
    func at(_ cell: Int, _ x: (CGRect) -> CGFloat) -> Int {
      let frame = five.frame(of: cell)
      return FavoritesLayout.dropIndex(at: CGPoint(x: x(frame), y: frame.midY), count: 4, openSlot: 1, width: 228)
    }
    #expect(at(1, { $0.midX }) == 1)
    #expect(at(0, { $0.minX + 2 }) == 0)
    // The leading half of the tile after the slot keeps the slot; its
    // trailing half moves it after the tile.
    #expect(at(2, { $0.minX + 2 }) == 1)
    #expect(at(2, { $0.maxX - 2 }) == 2)
    // The second row's last tile, the fourth favorite: after it is the end.
    #expect(at(4, { $0.maxX - 2 }) == 4)
  }

  @Test func withoutASlotTheDropIndexIsTheLayouts() {
    let layout = FavoritesLayout(count: 4, width: 228)
    for x in stride(from: 10.0, to: 220.0, by: 15) {
      let point = CGPoint(x: x, y: 20)
      #expect(FavoritesLayout.dropIndex(at: point, count: 4, openSlot: nil, width: 228) == layout.dropIndex(at: point))
    }
  }

  @Test func noFavoritesTakeNoRoom() {
    #expect(FavoritesLayout(count: 0, width: 228).height == 0)
  }
}

// MARK: The rules (PinsLogic)

@MainActor
struct PinsLogicTests {
  private func pin(_ title: String, tab: FakeTab? = nil, name: String? = nil, atPinnedURL: Bool = true) -> FakePin {
    FakePin(id: title, url: "https://\(title.lowercased()).example/", title: title, name: name, tab: tab, isAtPinnedURL: atPinnedURL)
  }

  @Test func theSelectedPinnedTabShowsMinusAndTheOthersCross() {
    #expect(PinsLogic.rowButton(isSelected: true) == .closeKeepingPin)
    #expect(PinsLogic.rowButton(isSelected: false) == .removePin)
    #expect(PinsLogic.RowButton.closeKeepingPin.help == "Close and Keep Pinned")
    #expect(PinsLogic.RowButton.closeKeepingPin.shortcut == ["⌘", "W"])
    #expect(PinsLogic.RowButton.removePin.help == "Remove Pin")
  }

  @Test func aNavigatedPinnedTabReadsItsCurrentTitle() {
    let guide = FakeTab(id: 1, title: "Guide", url: "https://docs.example/guide", pinID: "Docs")
    let navigated = pin("Docs", tab: guide, atPinnedURL: false)
    #expect(PinsLogic.isNavigatedAway(navigated))
    #expect(PinsLogic.title(of: navigated, tab: guide) == "Guide")
    // At its pinned URL, or closed, it reads the pinned page's title.
    #expect(PinsLogic.title(of: pin("Docs", tab: guide), tab: guide) == "Docs")
    #expect(!PinsLogic.isNavigatedAway(pin("Docs")))
    // A name wins everywhere.
    #expect(PinsLogic.title(of: pin("Docs", tab: guide, name: "Manual", atPinnedURL: false), tab: guide) == "Manual")
  }

  @Test func aCollapsedSectionKeepsOnlyTheSelectedRow() {
    let open = FakeTab(id: 7, title: "Mail", pinID: "Mail")
    let items = [pin("Docs"), pin("Mail", tab: open), pin("News")].map { FakePinnedItem(pin: $0) }
    #expect(PinsLogic.pinnedRows(items, collapsed: false, highlighted: 7).count == 3)
    #expect(PinsLogic.pinnedRows(items, collapsed: true, highlighted: 7).compactMap(\.pin?.title) == ["Mail"])
    #expect(PinsLogic.pinnedRows(items, collapsed: true, highlighted: 99).isEmpty)
  }

  @Test func theDividerAndClearShowWithTodayTabs() {
    #expect(!PinsLogic.showsDivider(todayRowCount: 0, showsPins: true))
    #expect(PinsLogic.showsDivider(todayRowCount: 2, showsPins: true))
    #expect(!PinsLogic.showsClear(todayRowCount: 2, showsPins: true, isSidebarHovered: false))
    #expect(PinsLogic.showsClear(todayRowCount: 2, showsPins: true, isSidebarHovered: true))
    #expect(!PinsLogic.showsClear(todayRowCount: 0, showsPins: true, isSidebarHovered: true))
  }

  @Test func theHeaderOffersCollapsingWithPinsOrWhileCollapsed() {
    #expect(PinsLogic.offersCollapse(pinCount: 2, collapsed: false))
    #expect(!PinsLogic.offersCollapse(pinCount: 0, collapsed: false))
    // The last pin unpinned while collapsed: the chevron stays, pointing
    // sideways, so the section can be expanded again.
    #expect(PinsLogic.offersCollapse(pinCount: 0, collapsed: true))
  }

  @Test func incognitoAndGuestWindowsShowNoDividerOrClear() {
    // No pinned section there, so nothing to divide and nothing Clear does.
    #expect(!PinsLogic.showsDivider(todayRowCount: 2, showsPins: false))
    #expect(!PinsLogic.showsClear(todayRowCount: 2, showsPins: false, isSidebarHovered: true))
  }

  @Test func tooltipsShowTheNameAloneOrTheTitleWithTheHint() {
    #expect(PinsLogic.tooltip(title: "Example Domain", name: "Fruit Co") == "Fruit Co")
    #expect(PinsLogic.tooltip(title: "Example Domain", name: nil) == "Example Domain\nDouble-click to rename")
    #expect(PinsLogic.tooltip(title: "", name: nil) == nil)
  }

  @Test func keepingANameRenamesClearsOrChangesNothing() {
    #expect(PinsLogic.nameChange(draft: " Fruit Co ", current: nil) == .rename("Fruit Co"))
    #expect(PinsLogic.nameChange(draft: "Fruit Co", current: "Fruit Co") == .unchanged)
    #expect(PinsLogic.nameChange(draft: "  ", current: "Fruit Co") == .clear)
    #expect(PinsLogic.nameChange(draft: "", current: nil) == .unchanged)
  }

  @Test(arguments: [
    ("https://docs.example.com/api", "https://docs.example.com/api"),
    ("docs.example.com", "https://docs.example.com"),
    ("localhost:8000/x", "https://localhost:8000/x"),
    ("chrome://settings", "chrome://settings"),
    ("file:///Users/test/a.html", "file:///Users/test/a.html"),
  ])
  func pinnedURLsAreFixedUp(text: String, url: String) {
    #expect(PinsLogic.fixedUpURL(text)?.absoluteString == url)
  }

  @Test(arguments: ["not a url", "", "example", "javascript:alert(1)", "ftp://example.com", "https://"])
  func saveIsOffWithoutAURL(text: String) {
    #expect(PinsLogic.fixedUpURL(text) == nil)
    #expect(!PinDialogs.canSave(text))
  }

  @Test func copyLinkOfAClosedPinCopiesItsPinnedURL() {
    #expect(PinsLogic.link(of: pin("Mail")) == "https://mail.example/")
    let open = FakeTab(id: 3, title: "Inbox", url: "https://mail.example/inbox", pinID: "Mail")
    #expect(PinsLogic.link(of: pin("Mail", tab: open)) == "https://mail.example/inbox")
  }

  @Test func commandNumbersCountEveryPinThenTodayRows() {
    let today = [FakeTab(id: 10, title: "X"), FakeTab(id: 11, title: "X peek", peekParentID: 10), FakeTab(id: 12)]
    let rows = PinsLogic.commandRows(pins: [pin("P"), pin("Q")], today: today)
    #expect(rows == [.pin("P"), .pin("Q"), .tab(10), .tab(12)])
  }

  @Test func dropsInTheListFindTheirSection() {
    let today = [FakeTab(id: 1), FakeTab(id: 2, peekID: 3), FakeTab(id: 3, peekParentID: 2), FakeTab(id: 4)]
    // Two pinned rows, the row of the divider and "New Tab", then three
    // Today rows.
    let items = [pin("P"), pin("Q")].map { FakePinnedItem(pin: $0) }
    let rows = PinsLogic.pinnedRows(items, collapsed: false, highlighted: ClairTabIDNone)
    func drop(_ destination: Int, pin: Int? = nil, row: Int? = nil) -> PinsLogic.ListDrop? {
      PinsLogic.listDrop(
        destination: destination, rows: rows, items: items, boundaryCount: 1, today: today, movingPinnedRow: pin,
        movingTodayRow: row)
    }
    // A Today tab between the two pinned tabs is pinned second.
    #expect(drop(1, row: 0) == .pinned(1))
    // A pinned tab moved past the other, to the end of the section.
    #expect(drop(2, pin: 0) == .pinned(1))
    // A pinned tab below the second Today row: Peeks counted.
    #expect(drop(5, pin: 1) == .today(3))
    // A pinned tab dragged out to the top of Today, below "New Tab".
    #expect(drop(3, pin: 0) == .today(0))
    // A Today row moved to the top of Today, or to its end.
    #expect(drop(3, row: 2) == .today(0))
    #expect(drop(6, row: 0) == .today(3))
  }

  @Test func aRowDroppedAboveTheDividerPinsWhileTheSectionIsEmpty() {
    let today = [FakeTab(id: 1), FakeTab(id: 2)]
    // No pinned rows: the row of the divider and "New Tab", then two Today
    // rows. Above it pins; below it is the top of Today.
    #expect(
      PinsLogic.listDrop(destination: 0, rows: [], items: [], boundaryCount: 1, today: today, movingTodayRow: 1)
        == .pinned(0))
    #expect(
      PinsLogic.listDrop(destination: 1, rows: [], items: [], boundaryCount: 1, today: today, movingTodayRow: 1)
        == .today(0))
  }

  @Test func sidebarDragsCarryTextOfTheirOwnType() {
    // The app's Info.plist declares the type as text (package.sh, checked by
    // scripts/package/package.test.sh); a test host doesn't, so only this holds here: a
    // page's plain text isn't of the type.
    #expect(SidebarDragItem.type.identifier == "com.clairbrowser.clair.sidebar-item")
    #expect(!UTType.utf8PlainText.conforms(to: SidebarDragItem.type))
    #expect(SidebarDragItem(payload: SidebarDragItem.tab(7).payload) == .tab(7))
    #expect(SidebarDragItem(payload: SidebarDragItem.pin("p").payload) == .pin("p"))
  }

  /// A menu's titles, "|" for each divider.
  private func titles(_ menu: [PinsLogic.MenuItem?]) -> [String] {
    menu.map { $0?.title ?? "|" }
  }

  /// sidebar, "Today tab menu"; pinned-tabs, "Pinned tab menu"; favorites,
  /// "Favorite menu".
  @Test func theMenusListTheirGroupsInOrder() {
    #expect(
      titles(PinsLogic.todayMenu(isMuted: false, canMoveToSpace: false, canPin: true)) == [
        "Copy Link", "Duplicate", "|", "Pin Tab", "Pin to Favorites", "|", "Split with Tab", "|", "Rename…", "Mute",
        "|", "Close Tab", "Close Tabs Below",
      ])
    // With another Space, Move to Space follows Split with Tab.
    #expect(
      titles(PinsLogic.todayMenu(isMuted: false, canMoveToSpace: true, canPin: true)) == [
        "Copy Link", "Duplicate", "|", "Pin Tab", "Pin to Favorites", "|", "Split with Tab", "Move to Space", "|",
        "Rename…", "Mute", "|", "Close Tab", "Close Tabs Below",
      ])
    #expect(
      titles(PinsLogic.pinnedMenu(isOpen: true, isMuted: false, canMoveToSpace: false)) == [
        "Copy Link", "Duplicate", "|", "Unpin Tab", "Pin to Favorites", "|", "Split with Tab", "|", "Rename…", "Mute",
        "Edit Pinned Page", "|", "Close Tab",
      ])
    #expect(
      titles(PinsLogic.pinnedMenu(isOpen: true, isMuted: false, canMoveToSpace: true)) == [
        "Copy Link", "Duplicate", "|", "Unpin Tab", "Pin to Favorites", "|", "Split with Tab", "Move to Space", "|",
        "Rename…", "Mute", "Edit Pinned Page", "|", "Close Tab",
      ])
    #expect(
      titles(PinsLogic.favoriteMenu(isShown: true, isOpen: true, isMuted: false)) == [
        "Copy Link", "Duplicate", "|", "Remove Favorite", "|", "Split with Tab", "|", "Rename…", "Mute",
        "Edit Pinned Page", "|", "Close Tab",
      ])
    // A favorite that isn't shown ends with Edit Pinned Page.
    #expect(titles(PinsLogic.favoriteMenu(isShown: false, isOpen: true, isMuted: false)).last == "Edit Pinned Page")
  }

  /// pinned-tabs, "A closed pinned tab": no Close Tab, no divider before
  /// where it would be, and Mute disabled.
  @Test func aClosedPinnedTabsMenuEndsWithEditPinnedPage() {
    let menu = PinsLogic.pinnedMenu(isOpen: false, isMuted: false, canMoveToSpace: false)
    #expect(titles(menu).suffix(4) == ["|", "Rename…", "Mute", "Edit Pinned Page"])
    #expect(menu.compactMap { $0 }.first { $0.command == .mute }?.isEnabled == false)
  }

  /// split-view, "The split row's menu" and "The menu of a pinned or
  /// favorited split": one menu for the whole split, with a submenu per page.
  @Test(arguments: [
    // A Today split, with two Spaces.
    (
      PinsLogic.SplitKind.today, true, true, true,
      [
        "Duplicate", "News", "Docs", "|", "Pin Tab", "Pin to Favorites", "|", "Separate Tabs", "Move to Space", "|",
        "Rename…", "|", "Close Split View", "Close Tabs Below",
      ]
    ),
    // In an incognito window, with one Space: no pin items, nor Rename….
    (
      .today, true, false, false,
      ["Duplicate", "News", "Docs", "|", "Separate Tabs", "|", "Close Split View", "Close Tabs Below"]
    ),
    // A pinned split whose pages are closed, with one Space.
    (
      .pinned, false, true, false,
      ["Duplicate", "News", "Docs", "|", "Unpin Tab", "Pin to Favorites", "|", "Separate Tabs", "|", "Rename…"]
    ),
    // Open, with two Spaces.
    (
      .pinned, true, true, true,
      [
        "Duplicate", "News", "Docs", "|", "Unpin Tab", "Pin to Favorites", "|", "Separate Tabs", "Move to Space", "|",
        "Rename…", "|", "Close Split View",
      ]
    ),
    // A favorited split, open: no Move to Space whatever the Spaces.
    (
      .favorite, true, true, true,
      [
        "Duplicate", "News", "Docs", "|", "Remove Favorite", "|", "Separate Tabs", "|", "Rename…", "|",
        "Close Split View",
      ]
    ),
  ])
  func aSplitsMenu(kind: PinsLogic.SplitKind, isOpen: Bool, canPin: Bool, canMoveToSpace: Bool, expected: [String]) {
    let pages = [PinsLogic.SplitMenuPage(title: "News"), PinsLogic.SplitMenuPage(title: "Docs")]
    #expect(
      titles(PinsLogic.splitMenu(kind: kind, isOpen: isOpen, canPin: canPin, canMoveToSpace: canMoveToSpace, pages: pages))
        == expected)
  }

  /// split-view, "A page's submenu in the split's menu": Mute is disabled
  /// for a page that isn't open.
  @Test(arguments: [true, false])
  func aSplitPagesSubmenu(isOpen: Bool) {
    let menu = PinsLogic.splitPageMenu(PinsLogic.SplitMenuPage(title: "Docs", isOpen: isOpen, isMuted: false))
    #expect(titles(menu) == ["Copy Link", "Duplicate", "Mute"])
    #expect(menu.first { $0.command == .mute }?.isEnabled == isOpen)
  }

  /// sidebar, "Incognito": the menu starts with Copy Link and Duplicate,
  /// with no pin items.
  @Test func privateWindowsMenusHaveNoPinItems() {
    let today = titles(PinsLogic.todayMenu(isMuted: true, canMoveToSpace: false, canPin: false))
    #expect(
      today == ["Copy Link", "Duplicate", "|", "Split with Tab", "|", "Unmute", "|", "Close Tab", "Close Tabs Below"])
  }

  /// pinned-tabs, "Editing the pinned URL": Back to Pinned URL first, then
  /// Replace, both only while the page is away from its pinned URL.
  @Test func editPinnedPageGoesBackOnlyWhenAway() {
    let closed = PinsLogic.editPinnedPageMenu(pin("Docs"))
    #expect(closed.map(\.title) == ["Back to Pinned URL", "Replace Pinned URL with Current", "Edit…"])
    #expect(closed.map(\.isEnabled) == [false, false, true])
    let atPinnedURL = PinsLogic.editPinnedPageMenu(pin("Docs", tab: FakeTab(id: 1, title: "Docs", pinID: "Docs")))
    #expect(atPinnedURL.map(\.isEnabled) == [false, false, true])
    let guide = FakeTab(id: 1, title: "Guide", pinID: "Docs")
    let away = PinsLogic.editPinnedPageMenu(pin("Docs", tab: guide, atPinnedURL: false))
    #expect(away.map(\.isEnabled) == [true, true, true])
    #expect(away.first?.command == .backToPinnedURL)
  }

  @Test func theMainMenuItemsFollowTheSelectedRow() {
    var state = PinsLogic.MenuState(activeIsToday: true, todayRowCount: 2)
    #expect(PinsLogic.title(of: .togglePin, in: state) == "Pin Tab")
    #expect(PinsLogic.isEnabled(.togglePin, in: state))
    #expect(PinsLogic.isEnabled(.pinToFavorites, in: state))
    #expect(PinsLogic.isEnabled(.clearToday, in: state))
    #expect(PinsLogic.title(of: .clearToday, in: state) == "Clear Unpinned Tabs")
    state = PinsLogic.MenuState(activePinIsFavorite: false, todayRowCount: 0)
    #expect(PinsLogic.title(of: .togglePin, in: state) == "Unpin Tab")
    #expect(PinsLogic.isEnabled(.pinToFavorites, in: state))
    #expect(!PinsLogic.isEnabled(.clearToday, in: state))
    // An incognito window has Clear and no pin item; a guest window neither.
    state = PinsLogic.MenuState(showsPins: false, todayRowCount: 1)
    #expect(PinsLogic.isEnabled(.clearToday, in: state) && !PinsLogic.isEnabled(.togglePin, in: state))
    state.hasClear = false
    #expect(!PinsLogic.isEnabled(.clearToday, in: state))
    // tabs-menu, "On a favorite".
    state = PinsLogic.MenuState(activePinIsFavorite: true, todayRowCount: 1)
    #expect(!PinsLogic.isEnabled(.togglePin, in: state))
    #expect(!PinsLogic.isEnabled(.pinToFavorites, in: state))
    state.isCollapsed = true
    #expect(PinsLogic.title(of: .toggleCollapse, in: state) == "Expand Pinned Tabs")
  }

  @Test func incognitoDisablesEveryPinItem() {
    let state = PinsLogic.MenuState(showsPins: false, activeIsToday: true, todayRowCount: 3)
    for command in PinsLogic.MainMenuCommand.allCases where command != .clearToday {
      #expect(!PinsLogic.isEnabled(command, in: state))
    }
  }
}

// MARK: Preferences

struct PinsPreferencesTests {
  private func fresh(_ name: String) -> UserDefaults {
    let defaults = UserDefaults(suiteName: "PinsPreferencesTests." + name)!
    defaults.removePersistentDomain(forName: "PinsPreferencesTests." + name)
    return defaults
  }

  @Test func eachSpaceRemembersItsCollapse() {
    let preferences = PinsPreferences(defaults: fresh(#function))
    preferences.setCollapsed(true, for: "work")
    #expect(preferences.isCollapsed("work"))
    #expect(!preferences.isCollapsed("home"))
    preferences.setCollapsed(false, for: "work")
    #expect(!preferences.isCollapsed("work"))
  }

  @Test func theFavoritesBoxNeverReturnsOnceDismissed() {
    let preferences = PinsPreferences(defaults: fresh(#function))
    #expect(preferences.showsFavoritesHint(for: "Default", favoriteCount: 0))
    preferences.finishFavoritesHint(for: "Default")
    #expect(!preferences.showsFavoritesHint(for: "Default", favoriteCount: 0))
    // Another profile still shows its own.
    #expect(preferences.showsFavoritesHint(for: "Profile 1", favoriteCount: 0))
    #expect(!preferences.showsFavoritesHint(for: "Profile 1", favoriteCount: 2))
  }

  @Test func peekForOtherSitesIsOnUntilTurnedOff() {
    let defaults = fresh(#function)
    let preference = PeekPreference(defaults: defaults)
    #expect(preference.opensForOtherSites)
    defaults.set(false, forKey: PeekPreference.otherSitesKey)
    #expect(!preference.opensForOtherSites)
  }
}

// MARK: The fakes keep the engine's rules

@MainActor
struct FakePinsTests {
  @Test func pinningMovesATabToTheBottomOfThePinnedSectionWithItsPage() {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.pin(tab: mail.tabID)
    w.controller.pin(tab: docs.tabID)
    #expect(w.pinTitles == ["Mail", "Docs"])
    #expect(w.todayTitles.isEmpty)
    // Docs stays active, its page open, bound to its pin.
    #expect(w.model.activePin?.title == "Docs")
    #expect(w.model.activeTab?.title == "Docs")
  }

  @Test func unpinningPutsTheTabAtTheTopOfTodayWithItsName() {
    let w = PinWindow()
    w.browser.addTab(title: "News")
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.pin(tab: docs.tabID)
    let pinID = w.model.pins[0].pinID
    w.controller.endRenaming(.pin(pinID), change: .rename("Manual"))
    w.controller.perform(.togglePin)
    #expect(w.pinTitles.isEmpty)
    #expect(w.model.tabs.first?.name == "Manual")
    #expect(w.model.tabs.first?.tabID == docs.tabID)
  }

  @Test func closingAPinnedTabKeepsItsRowAndShowsTheTabItCameFrom() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    w.browser.setActive(news.tabID)
    w.controller.openPin(w.model.pins[0].pinID)
    #expect(w.model.activePin?.title == "Mail")
    w.controller.closeKeepingPin(w.model.pins[0].pinID)
    #expect(w.pinTitles == ["Mail"])
    #expect(w.model.pins[0].tabID == ClairTabIDNone)
    #expect(w.model.activeTabID == news.tabID)
    // Selecting it again opens its pinned URL.
    w.controller.openPin(w.model.pins[0].pinID)
    #expect(w.model.activeTab?.url?.absoluteString == "https://mail.example/")
  }

  /// pinned-tabs spec, "From its menu".
  @Test func closingAnUnselectedPinnedTabKeepsItsRowAndTheShownTab() {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    let news = w.browser.addTab(title: "News")
    #expect(w.model.activeTabID == news.tabID)
    w.controller.closeKeepingPin(w.model.pins[0].pinID)
    #expect(w.pinTitles == ["Mail"])
    #expect(w.model.pins[0].tabID == ClairTabIDNone)
    #expect(w.model.activeTabID == news.tabID)
  }

  /// pinned-tabs spec, "× on one whose page is open".
  @Test func removingAnUnselectedOpenPinnedTabClosesItsPageAndKeepsTheShownTab() {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    let news = w.browser.addTab(title: "News")
    w.controller.removePin(w.model.pins[0].pinID)
    #expect(w.pinTitles.isEmpty)
    #expect(w.model.tabs.map(\.tabID) == [news.tabID])
    #expect(w.model.activeTabID == news.tabID)
  }

  @Test func theNextTabPassesOverPinsWithoutAPage() {
    let w = PinWindow()
    w.host.addPin(url: "https://m.example/", title: "M")
    let u = w.browser.addTab(title: "U")
    let t = w.browser.addTab(title: "T")
    w.browser.close(tab: t.tabID)
    #expect(w.model.activeTabID == u.tabID)
    #expect(w.model.pins[0].tabID == ClairTabIDNone)
  }

  @Test func closingATabSelectedFromAFavoriteShowsTheFavorite() {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pinToFavorites(tab: mail.tabID)
    #expect(w.model.favorites.map(\.title) == ["Mail"])
    let t = w.browser.addTab(title: "T")
    w.browser.close(tab: t.tabID)
    #expect(w.model.activePin?.title == "Mail")
  }

  @Test func backToPinnedURLLoadsItAndBackReturns() {
    let w = PinWindow()
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.pin(tab: docs.tabID)
    let pinID = w.model.pins[0].pinID
    w.browser.change(w.host.boundTab(of: pinID)!.with(title: "Guide", url: "https://docs.example/guide"))
    // The engine posts the pins again once the navigation commits.
    w.host.rebind(pinID, to: w.host.boundTab(of: pinID)!)
    #expect(PinsLogic.isNavigatedAway(w.model.pins[0]))
    // From the menu's Edit Pinned Page ›.
    let pin = w.model.pins[0]
    let items = PinMenus.pinnedItems(pin: pin, tab: w.model.tab(ofPin: pin), moveTargets: [], actions: w.controller)
    guard case .submenu(_, let edit)? = items.first(where: { $0.title == "Edit Pinned Page" }),
      case .action(let title, let back)? = edit.first
    else {
      Issue.record("Edit Pinned Page has no Back to Pinned URL")
      return
    }
    #expect(title == "Back to Pinned URL")
    back()
    #expect(!PinsLogic.isNavigatedAway(w.model.pins[0]))
    #expect(w.model.activeTab?.canGoBack == true)
  }

  @Test func replaceAndEditSetThePinnedURL() {
    let w = PinWindow()
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.pin(tab: docs.tabID)
    let pinID = w.model.pins[0].pinID
    w.browser.change(w.host.boundTab(of: pinID)!.with(title: "Guide", url: "https://docs.example/guide"))
    w.controller.replacePinnedURL(pinID)
    #expect(w.model.pins[0].url.absoluteString == "https://docs.example/guide")
    #expect(!PinsLogic.isNavigatedAway(w.model.pins[0]))
    w.model.spaces.setPinnedURL(URL(string: "https://docs.example/api")!, forPin: pinID)
    #expect(w.model.pins[0].url.absoluteString == "https://docs.example/api")
  }

  /// pinned-tabs, "Clearing" and "The only Today tab": the focused Today tab
  /// stays while Clear has others to close, and closes once it is alone.
  @Test func clearKeepsTheFocusedTodayTabUntilItIsAlone() {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    w.browser.addTab(title: "A")
    let b = w.browser.addTab(title: "B")
    w.browser.addTab(title: "C")
    w.browser.activate(tab: b.tabID)
    #expect(w.controller.pinMenuState.todayRowCount == 3)
    w.controller.perform(.clearToday)
    #expect(w.todayTitles == ["B"])
    #expect(w.model.activeTabID == b.tabID)
    w.controller.perform(.clearToday)
    #expect(w.todayTitles.isEmpty)
    #expect(w.model.activePin?.title == "Mail")
    #expect(w.pinTitles == ["Mail"])
  }

  /// pinned-tabs, "A split": the focused split's two tabs stay as one, and
  /// both close once the split is all there is to clear.
  @Test func clearTreatsTheFocusedSplitAsOneTab() {
    let w = PinWindow()
    let a = w.browser.addTab(title: "A")
    let b = w.browser.addTab(title: "B")
    w.browser.addTab(title: "C")
    w.browser.makeSplit(a.tabID, with: b.tabID)
    w.browser.activate(tab: a.tabID)
    w.controller.perform(.clearToday)
    #expect(Set(w.model.tabs.map(\.title)) == ["A", "B"])
    #expect(w.model.tabs.allSatisfy { $0.splitPartnerID != ClairTabIDNone })
    w.controller.perform(.clearToday)
    #expect(w.model.tabs.filter { !$0.isNewTabPage }.isEmpty)
  }

  /// pinned-tabs, "From a pinned tab".
  @Test func clearFromAPinnedTabClosesEveryTodayTab() throws {
    let w = PinWindow()
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    w.browser.addTab(title: "A")
    w.browser.addTab(title: "B")
    w.browser.activate(tab: try #require(w.host.boundTab(of: w.model.pins[0].pinID)).tabID)
    w.controller.perform(.clearToday)
    #expect(w.todayTitles.isEmpty)
    #expect(w.model.activePin?.title == "Mail")
  }

  /// pinned-tabs, "Incognito" and "Guest": an incognito window clears its
  /// tabs as a regular one does, and a guest window has no Clear.
  @Test func clearWorksInAnIncognitoWindowAndNotInAGuestOne() {
    let incognito = PinWindow(profileKind: .incognito)
    let a = incognito.browser.addTab(title: "A")
    incognito.browser.addTab(title: "B")
    incognito.browser.activate(tab: a.tabID)
    #expect(PinsLogic.isEnabled(.clearToday, in: incognito.controller.pinMenuState))
    incognito.controller.perform(.clearToday)
    #expect(incognito.todayTitles == ["A"])
    // "The incognito window's only tab": the window stays, with no tab.
    incognito.controller.perform(.clearToday)
    #expect(!incognito.browser.isClosed && incognito.model.showsNoTab)
    let guest = PinWindow(suite: #function + ".guest", profileKind: .guest)
    guest.browser.addTab(title: "A")
    guest.browser.addTab(title: "B")
    #expect(!PinsLogic.isEnabled(.clearToday, in: guest.controller.pinMenuState))
    guest.controller.perform(.clearToday)
    #expect(guest.todayTitles.count == 2)
  }

  @Test func movingAPinnedTabPutsItAtTheEndOfTheOtherSpace() {
    let w = PinWindow()
    let research = w.host.addSpaces("Research")[0]
    w.host.addPin(url: "https://one.example/", title: "One", inSpace: research)
    w.host.addPin(url: "https://two.example/", title: "Two", inSpace: research)
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.controller.movePin(w.model.pins[0].pinID, toSpace: research)
    #expect(w.pinTitles.isEmpty)
    #expect(w.host.pins(inSpace: research).map(\.title) == ["One", "Two", "Mail"])
  }

  @Test func favoritesAreTheSameInEverySpaceOfTheProfile() {
    let w = PinWindow()
    let travel = w.host.addSpaces("Travel")[0]
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    #expect(w.model.favorites.map(\.title) == ["Mail"])
    w.browser.showSpace(travel)
    #expect(w.model.favorites.map(\.title) == ["Mail"])
    // A Space of another profile shows that profile's.
    let work = w.host.addProfile("Work")
    let workSpace = w.host.createSpace(named: "Work", icon: nil, profile: work)!
    w.host.addPin(url: "https://tracker.example/", title: "Tracker", inSpace: nil, profile: work)
    w.browser.showSpace(workSpace)
    #expect(w.model.favorites.map(\.title) == ["Tracker"])
  }

  @Test func theFavoritesBoxGoesOnceTheProfileHasAFavorite() {
    let w = PinWindow()
    #expect(w.model.showsFavoritesHint)
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pinToFavorites(tab: mail.tabID)
    #expect(!w.model.showsFavoritesHint)
    w.controller.removePin(w.model.favorites[0].pinID)
    #expect(w.model.favorites.isEmpty)
    #expect(!w.model.showsFavoritesHint)
  }

  @Test func collapsingKeepsTheActiveRowAndFollowsEveryWindow() {
    let w = PinWindow()
    let other = BrowserWindowController(
      browser: FakeBrowser(host: w.host), spaces: w.browser.spaces,
      preferences: SidebarPreferences(defaults: w.defaults), pinsPreferences: PinsPreferences(defaults: w.defaults))
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.host.addPin(url: "https://docs.example/", title: "Docs")
    w.controller.pin(tab: mail.tabID)
    w.controller.perform(.toggleCollapse)
    #expect(w.model.isPinnedSectionCollapsed)
    #expect(other.model.isPinnedSectionCollapsed)
    let visible = PinsLogic.pinnedRows(w.model.pinnedItems, collapsed: true, highlighted: w.model.highlightedTab)
    #expect(visible.compactMap(\.pin?.title) == ["Mail"])
    w.controller.togglePinnedSection()
    #expect(!w.model.isPinnedSectionCollapsed)
  }

  @Test func renamingCommitsCancelsAndClears() {
    let w = PinWindow()
    let tab = w.browser.addTab(title: "Example Domain")
    w.controller.beginRenaming(RowRename(row: .tab(tab.tabID), selectsAll: true, caret: nil))
    #expect(w.model.renaming?.row == .tab(tab.tabID))
    w.controller.endRenaming(.tab(tab.tabID), change: .rename("Fruit Co"))
    #expect(w.model.renaming == nil)
    #expect(w.model.tabs.first?.name == "Fruit Co")
    w.controller.endRenaming(.tab(tab.tabID), change: .unchanged)
    #expect(w.model.tabs.first?.name == "Fruit Co")
    w.controller.endRenaming(.tab(tab.tabID), change: .clear)
    #expect(w.model.tabs.first?.name == nil)
  }

  @Test func incognitoWindowsShowNoPins() {
    let host = FakeHost()
    host.addPin(url: "https://mail.example/", title: "Mail")
    host.addPin(url: "https://cal.example/", title: "Cal", inSpace: nil)
    let browser = FakeBrowser(host: host, profileKind: .incognito)
    let controller = BrowserWindowController(browser: browser, spaces: browser.spaces)
    browser.clairWindow = controller
    let tab = browser.addTab(title: "Private")
    #expect(controller.model.pins.isEmpty)
    #expect(controller.model.favorites.isEmpty)
    controller.perform(.togglePin)
    controller.pin(tab: tab.tabID)
    #expect(host.pins(inSpace: FakeHost.homeID).count == 1)
    #expect(TabListLogic.rows(controller.model.tabs).count == 1)
  }

  @Test func draggingBetweenSectionsCallsTheEngine() {
    let w = PinWindow()
    let a = w.browser.addTab(title: "A", url: "https://a.example/")
    let b = w.browser.addTab(title: "B", url: "https://b.example/")
    w.controller.drop(.tab(a.tabID), on: .pinned(0))
    w.controller.drop(.tab(b.tabID), on: .favorites(0))
    #expect(w.pinTitles == ["A"])
    #expect(w.model.favorites.map(\.title) == ["B"])
    w.controller.drop(.pin(w.model.favorites[0].pinID), on: .pinned(0))
    #expect(w.pinTitles == ["B", "A"])
    w.controller.drop(.pin(w.model.pins[1].pinID), on: .today(0))
    #expect(w.pinTitles == ["B"])
    #expect(w.todayTitles.first == "A")
  }
}
