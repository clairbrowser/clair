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
      browser: browser, spaces: browser.spaces, protectedMedia: ProtectedMediaModel(siteOf: FakeHost.site),
      developerMode: .fake(defaults),
      contentBlocking: ContentBlockingModel(host: host, spaces: browser.spaces),
      preferences: SidebarPreferences(defaults: defaults), peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults),
      downloadsTipPreference: DownloadsTipPreference(defaults: defaults))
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

/// favorites spec, "The shown favorite in Dark Mode": the tile leans toward an
/// icon's colour, and a black, white or grey icon has none to lean toward.
struct IconTintTests {
  private func icon(_ color: NSColor) -> NSImage {
    NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
      color.setFill()
      rect.fill()
      return true
    }
  }

  @Test func onlyAnIconWithAColourTints() throws {
    let red = try #require(IconColor.tint(of: icon(NSColor(srgbRed: 1, green: 0, blue: 0.2, alpha: 1))))
    #expect(red.redComponent > 0.9 && red.greenComponent < 0.2)
    for grey in [NSColor.black, .white, NSColor(srgbRed: 0.5, green: 0.5, blue: 0.52, alpha: 1)] {
      #expect(IconColor.tint(of: icon(grey)) == nil)
    }
    #expect(IconColor.tint(of: nil) == nil)
  }
}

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

  /// Away, the row's icon is the current page's, or none while it has none,
  /// never the pinned page's beside another page's title.
  @Test func aNavigatedPinnedTabShowsItsCurrentIcon() {
    let pinned = NSImage(size: NSSize(width: 16, height: 16)), current = NSImage(size: NSSize(width: 16, height: 16))
    func icon(_ favicon: NSImage?, atPinnedURL: Bool, custom: String? = nil) -> TabIcon? {
      let tab = FakeTab(id: 1, title: "Guide", favicon: favicon)
      let pin = FakePin(
        id: "Docs", url: "https://docs.example/", title: "Docs", tab: tab, isAtPinnedURL: atPinnedURL,
        customIcon: custom)
      pin.icon = pinned
      return PinsLogic.rowIcon(of: pin, tab: tab)
    }
    #expect(icon(current, atPinnedURL: false) == .favicon(current))
    #expect(icon(nil, atPinnedURL: false) == nil)
    #expect(icon(nil, atPinnedURL: true) == .favicon(pinned))
    // tab-icons: a custom icon wins everywhere.
    #expect(icon(current, atPinnedURL: false, custom: "📚") == .emoji("📚"))
    #expect(icon(current, atPinnedURL: true, custom: "📚") == .emoji("📚"))
    // Without a favicon as the page loads too, where a spinner would show.
    #expect(PageIconView.Icon.row(icon(nil, atPinnedURL: false, custom: "📚"), isLoading: true) == .emoji("📚"))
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

  @Test func aTitlesTooltipSaysWhatAClickDoesToo() {
    #expect(TitleTooltip(title: "Example Domain").text == "Example Domain")
    #expect(TitleTooltip(title: "Fruit Co", hint: .rename).text == "Fruit Co\nDouble-click to rename")
    #expect(TitleTooltip(title: "", hint: .rename).text == nil)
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
      titles(PinsLogic.todayMenu(sound: .playing, canPin: true)) == [
        "Copy Link", "Pin Tab", "|", "Change Icon…", "Rename…", "Mute", "|", "Split with Tab", "Duplicate", "Move to",
        "|", "Close Tab", "Close Tabs Below",
      ])
    #expect(
      titles(PinsLogic.pinnedMenu(sound: .playing)) == [
        "Copy Link", "|", "Change Icon…", "Rename…", "Mute", "Edit Pinned Page", "|", "Split with Tab", "Duplicate",
        "Move to", "|", "Remove Pin",
      ])
    #expect(
      titles(PinsLogic.favoriteMenu(sound: .playing)) == [
        "Copy Link", "|", "Change Icon…", "Rename…", "Mute", "Edit Pinned Page", "|", "Split with Tab", "Duplicate",
        "|", "Remove Favorite",
      ])
    // tab-icons, "Removing a custom icon": only where there's one.
    for menu in [
      PinsLogic.todayMenu(sound: .none, canPin: true, hasIcon: true), PinsLogic.pinnedMenu(sound: .none, hasIcon: true),
      PinsLogic.favoriteMenu(sound: .none, hasIcon: true),
    ] {
      let titles = titles(menu), change = titles.firstIndex(of: "Change Icon…") ?? 0
      #expect(titles.dropFirst(change).prefix(3) == ["Change Icon…", "Remove Icon", "Rename…"])
    }
  }

  /// sidebar, "Mute in menus": the same items in each menu, with Mute disabled
  /// where nothing plays; a muted page can always be unmuted.
  @Test func aMenuWithNothingToMuteOnlyDisablesMute() {
    let menus: [(PinsLogic.Sound) -> [PinsLogic.MenuItem?]] = [
      { PinsLogic.todayMenu(sound: $0, canPin: true) }, { PinsLogic.pinnedMenu(sound: $0) },
      { PinsLogic.favoriteMenu(sound: $0) },
      { PinsLogic.splitPageMenu(PinsLogic.SplitMenuPage(title: "Docs", sound: $0)) },
      { PinsLogic.selectionMenu(PinsLogic.SelectionMenuState(count: 2, sound: $0)) },
    ]
    for menu in menus {
      #expect(titles(menu(.none)) == titles(menu(.playing)))
      #expect(menu(.playing).allSatisfy { $0?.isEnabled != false })
      #expect(menu(.none).compactMap { $0 }.filter { !$0.isEnabled }.map(\.command) == [.mute])
      #expect(menu(.muted).contains { $0?.command == .unmute && $0?.isEnabled == true })
    }
  }

  /// What several rows' Mute says: the quiet ones don't count.
  @Test func theSoundOfSeveralTabs() {
    let quiet = FakeTab(id: 1, title: "Quiet"), muted = FakeTab(id: 2, title: "Muted", isMuted: true)
    let playing = FakeTab(id: 3, title: "Playing", isAudible: true)
    #expect(PinsLogic.Sound(of: [quiet]) == .none)
    #expect(PinsLogic.Sound(of: [quiet, muted]) == .muted)
    #expect(PinsLogic.Sound(of: [quiet, muted, playing]) == .playing)
  }

  /// split-view, "The split row's menu" and "The menu of a pinned or
  /// favorited split": one menu for the whole split, with a submenu per page
  /// under a heading that can't be chosen.
  @Test(arguments: [
    (
      PinsLogic.SplitKind.today, true,
      [
        "Separate Tabs", "Pin Tab", "Rename…", "|", "Tabs", "News", "Docs", "|", "Duplicate", "Move to", "|",
        "Close Split View", "Close Tabs Below",
      ]
    ),
    // In an incognito window.
    (
      .today, false,
      ["Separate Tabs", "|", "Tabs", "News", "Docs", "|", "Duplicate", "|", "Close Split View", "Close Tabs Below"]
    ),
    (
      .pinned, true,
      ["Separate Tabs", "Rename…", "|", "Tabs", "News", "Docs", "|", "Duplicate", "Move to", "|", "Remove Pin"]
    ),
    (
      .favorite, true,
      ["Separate Tabs", "Rename…", "|", "Tabs", "News", "Docs", "|", "Duplicate", "|", "Remove Favorite"]
    ),
  ])
  func aSplitsMenu(kind: PinsLogic.SplitKind, canPin: Bool, expected: [String]) {
    let pages = [PinsLogic.SplitMenuPage(title: "News"), PinsLogic.SplitMenuPage(title: "Docs")]
    let menu = PinsLogic.splitMenu(kind: kind, canPin: canPin, pages: pages)
    #expect(titles(menu) == expected)
    #expect(menu.compactMap { $0 }.filter { !$0.isEnabled }.map(\.command) == [.pagesHeading])
  }

  /// split-view, "How a split's menu shows its pages": a title is cut after
  /// 25 characters, as a reader counts them, with no space before the "…".
  @Test(arguments: [
    ("Test Page With Really Long Title", "Test Page With Really Lon…"),
    ("Exactly twenty-five chars", "Exactly twenty-five chars"),
    ("Exactly twenty-five chars.", "Exactly twenty-five chars…"),
    ("Twenty-four characters!! and more", "Twenty-four characters!!…"),
    (String(repeating: "👩‍👩‍👧", count: 26), String(repeating: "👩‍👩‍👧", count: 25) + "…"),
  ])
  func aPagesTitleInASplitsMenu(title: String, shown: String) {
    let menu = PinsLogic.splitMenu(kind: .today, canPin: true, pages: [PinsLogic.SplitMenuPage(title: title)])
    #expect(menu.compactMap { $0 }.first { $0.command == .page(0) }?.title == shown)
  }

  /// split-view, "A page's submenu in the split's menu".
  @Test func aSplitPagesSubmenu() {
    #expect(titles(PinsLogic.splitPageMenu(PinsLogic.SplitMenuPage(title: "Docs"))) == ["Copy Link", "Duplicate", "Mute"])
  }

  /// sidebar, "Incognito": no pin item, Change Icon…, Rename… or Move to, for a
  /// tab with an icon either.
  @Test func privateWindowsMenusHaveNoPinItems() {
    let today = titles(PinsLogic.todayMenu(sound: .muted, canPin: false, hasIcon: true))
    #expect(
      today == ["Copy Link", "|", "Unmute", "|", "Split with Tab", "Duplicate", "|", "Close Tab", "Close Tabs Below"])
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

  /// Chooses `titles`, an item or a submenu's, in the menu of `entries`.
  private func choose(_ titles: String..., in entries: [MenuBuilder.Entry]) throws {
    var menu = MenuBuilder.menu(entries)
    for title in titles.dropLast() {
      menu = try #require(menu.items.first { $0.title == title }?.submenu)
    }
    let item = try #require(menu.items.first { $0.title == titles.last })
    _ = (item.target as? NSObject)?.perform(item.action, with: item)
  }

  private func pinMenu(_ w: PinWindow) -> [MenuBuilder.Entry] {
    let pin = w.model.pins[0]
    return PinMenus.pinnedItems(pin: pin, tab: w.model.tab(ofPin: pin), moveTargets: [], actions: w.controller)
  }

  /// pinned-tabs spec, "Remove Pin in the menu of the selected one": it
  /// doesn't join Today, where Unpin Tab put it.
  @Test func removePinInTheMenuRemovesTheShownPinnedTab() throws {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    w.controller.pin(tab: mail.tabID)
    #expect(w.model.activeTabID == mail.tabID)
    try choose("Remove Pin", in: pinMenu(w))
    #expect(w.pinTitles.isEmpty)
    #expect(w.todayTitles == ["News"])
    #expect(w.model.activeTabID == news.tabID)
  }

  /// favorites spec, "Move to › Favorites", from a pinned and a Today tab.
  @Test func moveToFavoritesInTheMenuMakesAFavorite() throws {
    let w = PinWindow()
    w.host.addPin(url: "https://docs.example/", title: "Docs")
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    try choose("Move to", "Favorites", in: pinMenu(w))
    #expect(w.pinTitles.isEmpty)
    try choose(
      "Move to", "Favorites", in: TabMenus.items(tab: news, canPin: true, moveTargets: [], actions: w.controller))
    #expect(w.model.favorites.map(\.title) == ["Docs", "News"])
    #expect(w.todayTitles.isEmpty)
  }

  /// split-view spec, "Remove Pin" and "Pinning a split": the pinned split's
  /// menu acts on the whole split.
  @Test func aPinnedSplitsMenuActsOnBothItsPins() throws {
    let w = PinWindow()
    w.host.addSplit(("https://a.example/", "Alpha"), ("https://b.example/", "Beta"))
    w.host.addSplit(("https://c.example/", "Gamma"), ("https://d.example/", "Delta"))
    w.browser.addTab(title: "News")
    let menu = { (split: any ClairPinnedSplit) in
      SplitMenus.items(
        kind: .pinned,
        pages: split.pins.map { SplitChipPage(title: $0.title, icon: nil, tab: w.model.tab(ofPin: $0), pin: $0) },
        pinnedSplitID: split.pinnedSplitID, canPin: true, moveTargets: [], actions: w.controller, rename: {})
    }
    let splits = w.model.pinnedItems.compactMap(\.split)
    try choose("Remove Pin", in: menu(splits[0]))
    #expect(w.model.pinnedItems.compactMap(\.split).map { $0.pins.map(\.title) } == [["Gamma", "Delta"]])
    #expect(w.todayTitles == ["News"])
    try choose("Move to", "Favorites", in: menu(splits[1]))
    #expect(w.model.pinnedItems.isEmpty)
    #expect(w.model.favoriteItems.compactMap(\.split).map { $0.pins.map(\.title) } == [["Gamma", "Delta"]])
  }

  /// split-view spec, "Muting one page": the page's own Mute, on its tab
  /// alone.
  @Test func aSplitPagesMuteActsOnItAlone() throws {
    let w = PinWindow()
    let tabs = [(1, false), (2, true)].map { FakeTab(id: $0.0, title: "\($0.0)", isAudible: $0.1) }
    let menu = SplitMenus.items(
      kind: .today, pages: tabs.map { SplitChipPage(title: $0.title, icon: nil, tab: $0, pin: nil) }, pinnedSplitID: nil,
      canPin: true, moveTargets: [], actions: w.controller, rename: {})
    let mutes = menu.compactMap { entry -> MenuBuilder.Entry? in
      guard case .pageSubmenu(_, _, let items) = entry else { return nil }
      return items.last
    }
    guard mutes.count == 2, case .disabled = mutes[0], case .action(_, let run) = mutes[1] else {
      Issue.record("Mute isn't enabled for the page that plays alone")
      return
    }
    run()
    #expect(w.browser.commands.filter { $0.contains("mute") } == ["mute 2"])
  }

  /// split-view spec, "How a split's menu shows its pages": the heading is
  /// macOS's, which can't be chosen, and a page without a favicon shows the
  /// blank square.
  @Test func aMenusHeadingAndPageSubmenus() {
    let menu = MenuBuilder.menu([
      .heading("Tabs"), .pageSubmenu("News", nil, [.action("Copy Link") {}]), .symbol("Favorites", "star") {},
    ])
    #expect(menu.items[0].isSectionHeader)
    #expect(menu.items[1].image === HistoryMenuBuilder.placeholderIcon)
    #expect(menu.items[1].submenu?.items.map(\.title) == ["Copy Link"])
    #expect(menu.items[2].image != nil)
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

  /// peek, "Going back to the pinned URL": the Peek stayed open over the
  /// page that went back. A favorite clicked shows before its Peek closes, or
  /// the click would select a Peek that is gone.
  @Test(arguments: [nil, FavoriteClick.goBack, .moveToToday])
  func goingBackToThePinnedURLClosesThePeek(click: FavoriteClick?) throws {
    let w = PinWindow()
    let pinID = w.host.addPin(url: "https://docs.example/", title: "Docs", inSpace: click == nil ? FakeHost.homeID : nil)
    w.controller.openPin(pinID)
    let page = try #require(w.host.boundTab(of: pinID))
    let peekID: TabID = 9_999
    w.host.rebind(pinID, to: page.with(url: "https://docs.example/guide", peekID: peekID))
    let before = w.browser.commands.count
    if let click {
      w.controller.clickFavorite(pinID, click)
    } else {
      w.controller.returnToPinnedURL(pinID)
    }
    #expect(w.host.boundTab(of: pinID)?.urlText == "https://docs.example/")
    let shown = click == nil ? [] : ["activate \(peekID)"]
    #expect(
      w.browser.commands.dropFirst(before).filter { $0.hasPrefix("activate") || $0.hasPrefix("closePeek") }
        == shown + ["closePeek \(page.tabID)"])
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
    w.controller.beginRenaming(RowRename(row: .tab(tab.tabID)))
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
