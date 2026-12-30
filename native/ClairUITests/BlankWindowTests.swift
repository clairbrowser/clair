// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// A window whose tabs are in no Space (blank-window spec).
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct BlankWindowTests {
  private let host = FakeHost()
  /// Kept while a test uses them.
  private static var windows: [NSWindow] = []

  private func controller(of browser: FakeBrowser) -> BrowserWindowController {
    let defaults = UserDefaults(suiteName: "BlankWindowTests")!
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), pinsPreferences: PinsPreferences(defaults: defaults))
    browser.clairWindow = controller
    return controller
  }

  // MARK: What it lists

  /// Its rows are its own tabs, whatever a Space lists, with no pins, and no
  /// other window lists them, a second blank one included.
  @Test func itListsOnlyItsOwnTabs() {
    let regular = FakeBrowser(host: host)
    let window = controller(of: regular)
    let docs = regular.addTab(title: "Docs", url: "https://docs.example/")
    let mail = regular.addTab(title: "Mail", url: "https://mail.example/")
    host.pin(tab: mail.tabID, inFolder: nil, at: 0)
    let browser = FakeBrowser(host: host, isBlank: true)
    let blank = controller(of: browser)
    let other = controller(of: FakeBrowser(host: host, isBlank: true))
    let maps = browser.addTab(title: "Maps", url: "https://maps.example/")
    #expect(blank.model.allTabs.map(\.tabID) == [maps.tabID])
    #expect(blank.model.pinnedItems.isEmpty && blank.model.favoriteItems.isEmpty && blank.model.shownSpace == nil)
    #expect(!window.model.allTabs.contains { $0.tabID == maps.tabID } && window.model.tabs.map(\.tabID) == [docs.tabID])
    #expect(other.model.allTabs.isEmpty)
    #expect(Set(blank.switcherTabs.keys) == [maps.tabID] && window.switcherTabs[maps.tabID] == nil)
    // It's a regular profile's window otherwise: the system's appearance, and
    // the logo of one.
    #expect(browser.window.appearance == nil && blank.model.profileKind == .regular)
  }

  /// Its tabs' player cards show in it alone, and other windows' don't.
  @Test func itShowsOnlyItsOwnPlayerCards() {
    let regular = FakeBrowser(host: host)
    let window = controller(of: regular)
    let browser = FakeBrowser(host: host, isBlank: true)
    let blank = controller(of: browser)
    let song = regular.addTab(title: "Song", url: "https://song.example/")
    regular.addTab(title: "Docs", url: "https://docs.example/")
    let radio = browser.addTab(title: "Radio", url: "https://radio.example/")
    browser.addTab(title: "Maps", url: "https://maps.example/")
    regular.change(song.with(mediaPlayback: .playing))
    browser.change(radio.with(mediaPlayback: .playing))
    #expect(window.model.mediaPlayers.cards == [song.tabID])
    #expect(blank.model.mediaPlayers.cards == [radio.tabID])
  }

  // MARK: File › Blank Window

  /// Right after New Window, wherever that is, with Ctrl+Cmd+N and the tag the
  /// engine finds it by, added once.
  @Test func theMenuItemFollowsNewWindow() throws {
    let file = NSMenu(title: "File")
    for (title, tag) in [("Neuer Tab", 34014), ("Neues Fenster", 34000), ("Neues Inkognitofenster", 34001)] {
      file.addItem(withTitle: title, action: nil, keyEquivalent: "").tag = tag
    }
    let main = NSMenu()
    main.addItem(withTitle: "Datei", action: nil, keyEquivalent: "").submenu = file
    let target = BlankWindowMenuTarget(host: host)
    let item = try #require(MainMenuTitles.addBlankWindow(to: main, target: target))
    #expect(MainMenuTitles.addBlankWindow(to: main, target: target) === item)
    #expect(file.items.map(\.tag) == [34014, 34000, kClairBlankWindowItemTag, 34001])
    #expect(item.keyEquivalent == "n" && item.keyEquivalentModifierMask == [.control, .command])
    file.performActionForItem(at: 2)
    #expect(host.openedBlankWindows == 1)
    // Onboarding takes the item over, and hands it back.
    let guardian = OnboardingMenuGuard()
    guardian.begin(in: main, items: [item])
    #expect(!guardian.validateMenuItem(item) && item.target === guardian)
    guardian.end()
    #expect(item.target === target)
  }

  // MARK: The header

  @Test func theMenuListsEverySpaceWithItsIcon() {
    #expect(BlankWindowHeaderView.menuItems(host.spaces) { _ in }.map(\.title) == ["Home"])
    let work = host.createSpace(named: "Work", icon: "💼")!
    var moved: [SpaceID] = []
    let items = BlankWindowHeaderView.menuItems(host.spaces) { moved.append($0) }
    #expect(items.map(\.title) == ["Home", "💼 Work"])
    if case .action(_, let move) = items[1] { move() }
    #expect(moved == [work])
  }

  /// "Move to…" shows while the pointer is over the sidebar and the window lists
  /// a tab, with nothing telling the header of the tab. VoiceOver has it from
  /// the title wherever the pointer is.
  @Test func moveToFollowsTheHoverAndTheTabs() throws {
    let browser = FakeBrowser(host: host, isBlank: true)
    let controller = controller(of: browser)
    let header = BlankWindowHeaderView(model: controller.model, actions: controller)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 60), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    window.contentView = NSView()
    window.contentView?.addSubview(constrained: header)
    func settle() {
      for _ in 0..<2 {
        runLoopTurn()
        window.layoutIfNeeded()
      }
    }
    let title = try #require(header.subviews.first { $0.accessibilityIdentifier() == "clair.blankWindowHeader" })
    header.isSidebarHovered = true
    settle()
    #expect(!header.showsButton && title.accessibilityCustomActions() == nil && header.button.makeMenu?() == nil)
    let maps = browser.addTab(title: "Maps")
    settle()
    #expect(header.showsButton && header.button.isAccessibilityElement())
    // It stays while its menu is open, though the pointer is on the menu.
    let menu = try #require(header.button.makeMenu?())
    header.menuWillOpen(menu)
    header.isSidebarHovered = false
    #expect(header.showsButton)
    header.menuDidClose(menu)
    #expect(!header.showsButton && title.accessibilityCustomActions()?.map(\.name) == ["Move to…"])
    menu.performActionForItem(at: 0)
    #expect(browser.commands.last == "moveAllTabs \(FakeHost.homeID)")
    browser.closeTabNow(maps.tabID)
    settle()
    #expect(title.accessibilityCustomActions() == nil)
  }

  /// In the sidebar's place for the Space's header, sound at its limits, the
  /// title cut short before the button.
  @Test func theHeaderLaysOutAtTheSidebarsLimits() throws {
    let browser = FakeBrowser(host: host, isBlank: true)
    let controller = controller(of: browser)
    browser.addTab(title: "Maps")
    let page = SpacePageView(model: controller.model, actions: controller)
    #expect(page.header == nil)
    let header = try #require(page.blankHeader)
    page.isSidebarHovered = true
    expectSoundLayout(of: page, sizes: [NSSize(width: 164, height: 200), NSSize(width: 500, height: 600)])
    #expect(header.intrinsicContentSize.height == Metrics.SpaceHeader.height + Metrics.SpaceHeader.bottomGap)
  }
}
