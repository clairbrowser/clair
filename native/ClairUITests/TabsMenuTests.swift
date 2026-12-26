// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The menu bar's Tabs menu (`tabs-menu`).
@MainActor
struct TabsMenuTests {
  let window = PinWindow()
  let menu = TabsMenu()

  init() {
    menu.currentController = { [controller = window.controller] in controller }
  }

  private func item(_ command: TabsMenu.Command) -> NSMenuItem { menu.items[command]! }

  private func isEnabled(_ command: TabsMenu.Command) -> Bool { menu.validateMenuItem(item(command)) }

  /// tabs-menu, "The items".
  @Test func itListsItsItemsInGroups() {
    #expect(
      menu.menu.items.map { $0.isSeparatorItem ? "|" : $0.title } == [
        "Pin Tab", "New Folder…", "|", "Next Tab", "Previous Tab", "|", "Split with Tab", "Move to", "|",
        "Clear Unpinned Tabs",
      ])
    #expect(item(.pinTab).keyEquivalent == "d" && item(.pinTab).keyEquivalentModifierMask == [.command])
    let clear = item(.clearUnpinnedTabs)
    #expect(clear.keyEquivalent == "k" && clear.keyEquivalentModifierMask == [.command, .shift])
    #expect(item(.splitWithTab).submenu != nil && item(.moveTo).submenu != nil)
  }

  /// Next and Previous Tab are Chromium's commands, sent to the key window
  /// as its own items are.
  @Test func nextAndPreviousTabAreChromiumsCommands() throws {
    let next = try #require(menu.nextTab)
    let previous = try #require(menu.previousTab)
    #expect(next.action == NSSelectorFromString("commandDispatch:") && next.target == nil)
    #expect(next.tag == 34016 && previous.tag == 34017)
    #expect(next.keyEquivalent == String(Character(UnicodeScalar(UInt16(NSDownArrowFunctionKey))!)))
    #expect(previous.keyEquivalent == String(Character(UnicodeScalar(UInt16(NSUpArrowFunctionKey))!)))
    #expect(next.keyEquivalentModifierMask == [.command, .option])
  }

  /// Chromium's menu bar, with View and Window tagged as Chromium tags them.
  private func mainMenu(_ titles: [String]) -> NSMenu {
    let main = NSMenu()
    let tags = ["View": PinsMenu.viewMenuTag, "Window": TabsMenu.windowMenuTag]
    for title in titles {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.tag = tags[title] ?? 0
      item.submenu = NSMenu(title: title)
      main.addItem(item)
    }
    return main
  }

  /// tabs-menu, "Its place in the menu bar": just after Spaces.
  @Test func itGoesAfterTheSpacesMenu() throws {
    let main = mainMenu(["File", "View", "Spaces", "History", "Window", "Help"])
    let spaces = try #require(main.items.first { $0.title == "Spaces" }?.submenu)
    #expect(menu.install(in: main, after: spaces))
    #expect(main.items.map(\.title) == ["File", "View", "Spaces", "Tabs", "History", "Window", "Help"])
    #expect(!menu.install(in: main, after: spaces))
  }

  /// Without the Spaces menu, after View, found by its tag.
  @Test func withoutSpacesItGoesAfterView() {
    let main = mainMenu(["File", "View", "History", "Window", "Help"])
    #expect(menu.install(in: main, after: NSMenu(title: "Spaces")))
    #expect(main.items.map(\.title) == ["File", "View", "Tabs", "History", "Window", "Help"])
  }

  /// tabs-menu, "No window".
  @Test func everyItemIsOffWithoutAWindow() {
    menu.currentController = { nil }
    for command in TabsMenu.Command.allCases {
      #expect(!isEnabled(command), "\(command)")
    }
  }

  /// tabs-menu, "Pin Tab".
  @Test func pinTabPinsTheShownTodayTab() {
    let mail = window.browser.addTab(title: "Mail", url: "https://mail.example/")
    #expect(item(.pinTab).title == "Pin Tab" && isEnabled(.pinTab))
    menu.choose(item(.pinTab))
    #expect(window.pinTitles == ["Mail"])
    #expect(window.host.boundTab(of: window.model.pins[0].pinID)?.tabID == mail.tabID)
  }

  /// tabs-menu, "On a pinned tab".
  @Test func onAPinnedTabTheFirstItemReadsUnpinTab() {
    let pinID = window.host.addPin(url: "https://docs.example/", title: "Docs")
    window.browser.addTab(title: "News")
    window.browser.openPin(pinID)
    _ = menu.validateMenuItem(item(.pinTab))
    #expect(item(.pinTab).title == "Unpin Tab")
    #expect(isEnabled(.pinTab))
  }

  /// What Tabs › Move to › lists, filled as it opens.
  private func moveToItems() throws -> [NSMenuItem] {
    let submenu = try #require(item(.moveTo).submenu)
    menu.menuNeedsUpdate(submenu)
    return submenu.items
  }

  /// tabs-menu, "One Space" and "Favorites": Favorites alone, beside a star.
  @Test func moveToFavoritesMakesTheShownTabAFavorite() throws {
    let pinID = window.host.addPin(url: "https://docs.example/", title: "Docs")
    window.browser.addTab(title: "News")
    window.browser.openPin(pinID)
    #expect(isEnabled(.moveTo))
    let items = try moveToItems()
    #expect(items.map(\.title) == ["Favorites"])
    let favorites = try #require(items.first)
    #expect(favorites.image != nil)
    #expect(menu.validateMenuItem(favorites))
    menu.chooseFavorites(favorites)
    #expect(window.model.favorites.map(\.title) == ["Docs"])
    #expect(window.pinTitles.isEmpty)
    #expect(!isEnabled(.moveTo) && !menu.validateMenuItem(favorites))
  }

  /// tabs-menu, "On a favorite".
  @Test func aFavoriteCantBePinnedOrMoved() {
    window.host.addSpaces("Work")
    let pinID = window.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    window.browser.addTab(title: "News")
    window.browser.openPin(pinID)
    #expect(!isEnabled(.pinTab))
    #expect(!isEnabled(.moveTo))
    #expect(isEnabled(.newFolder))
  }

  /// tabs-menu, "Pin items", "Move to submenu" and "Incognito":
  /// nothing to pin or move in an incognito window, which still clears.
  @Test func incognitoHasNoPinItems() {
    let host = FakeHost()
    host.addSpaces("Work")
    let browser = FakeBrowser(host: host, profileKind: .incognito)
    let controller = BrowserWindowController(browser: browser, spaces: browser.spaces)
    browser.clairWindow = controller
    browser.addTab(title: "Secret")
    menu.currentController = { controller }
    for command in [TabsMenu.Command.pinTab, .newFolder, .moveTo] {
      #expect(!isEnabled(command), "\(command)")
    }
    #expect(isEnabled(.splitWithTab) && isEnabled(.clearUnpinnedTabs))
  }

  /// tabs-menu, "Moving the shown tab".
  @Test func moveToListsFavoritesThenTheOtherSpaces() throws {
    let docs = window.browser.addTab(title: "Docs")
    let ids = window.host.addSpaces("Research", "Travel")
    let items = try moveToItems()
    #expect(items.map { $0.isSeparatorItem ? "|" : $0.title } == ["Favorites", "|", "Research", "Travel"])
    #expect(menu.validateMenuItem(items[2]))
    menu.chooseSpace(items[2])
    #expect(window.host.tab(docs.tabID)?.spaceID == ids[0])
  }

  /// tabs-menu, "Clearing".
  @Test func clearUnpinnedTabsClosesTheTodayTabs() {
    #expect(!isEnabled(.clearUnpinnedTabs))
    let pinID = window.host.addPin(url: "https://docs.example/", title: "Docs")
    window.browser.addTab(title: "One")
    window.browser.addTab(title: "Two")
    window.browser.openPin(pinID)
    #expect(isEnabled(.clearUnpinnedTabs))
    menu.choose(item(.clearUnpinnedTabs))
    #expect(window.todayTitles.isEmpty)
    #expect(window.pinTitles == ["Docs"])
  }

  /// Split with Tab › lists the Today tabs, and is off while split.
  @Test func splitWithTabFollowsTheSplit() throws {
    let docs = window.browser.addTab(title: "Docs")
    let mail = window.browser.addTab(title: "Mail")
    let submenu = try #require(item(.splitWithTab).submenu)
    menu.menuNeedsUpdate(submenu)
    let docsItem = try #require(submenu.items.first { $0.title == "Docs" })
    menu.chooseTab(docsItem)
    #expect(window.host.tab(mail.tabID)?.splitPartnerID == docs.tabID)
    #expect(!isEnabled(.splitWithTab))
  }
}
