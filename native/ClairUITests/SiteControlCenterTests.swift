// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// How pinned extensions wrap (arc-site-control-center design D1).
@MainActor
struct PinnedExtensionsGridTests {
  /// A row with room for four tiles across, as Arc's narrower sidebars have.
  static let fourAcross: CGFloat = 171
  /// The default sidebar's row, with room for five.
  static let fiveAcross: CGFloat = 212

  @Test(arguments: [
    (1, 1, 1), (2, 2, 1), (3, 3, 1), (4, 4, 1), (5, 3, 2), (6, 3, 2), (7, 4, 2), (8, 4, 2), (9, 3, 3), (10, 4, 3),
  ])
  func countsAtFourAcross(count: Int, columns: Int, rows: Int) {
    let grid = PinnedExtensionsGrid(count: count, width: Self.fourAcross)
    #expect(grid.columns == columns)
    #expect(grid.rows == rows)
  }

  @Test func tenAtFiveAcross() {
    let grid = PinnedExtensionsGrid(count: 10, width: Self.fiveAcross)
    #expect(grid.columns == 5)
    #expect(grid.rows == 2)
    #expect(grid.tileWidth == 36)
  }

  @Test func aSingleTileFillsTheRow() {
    #expect(PinnedExtensionsGrid(count: 1, width: Self.fiveAcross).tileWidth == Self.fiveAcross)
  }

  @Test func aRowTooNarrowForOneTileStillHasAColumn() {
    let grid = PinnedExtensionsGrid(count: 3, width: 20)
    #expect(grid.columns == 1)
    #expect(grid.rows == 3)
    #expect(grid.tileWidth == 20)
  }

  @Test func aVeryWideRowStaysAtFive() {
    let grid = PinnedExtensionsGrid(count: 10, width: 484)
    #expect(grid.columns == 5)
    #expect(grid.rows == 2)
    #expect(grid.tileWidth == CGFloat(484 - 4 * 8) / 5)
  }

  @Test func theSwitchFromFourToFiveNeedsTwentyNinePointTiles() {
    #expect(PinnedExtensionsGrid(count: 10, width: 176).columns == 4)
    #expect(PinnedExtensionsGrid(count: 10, width: 177).columns == 5)
  }

  @Test func nothingPinnedTakesNoRoom() {
    let grid = PinnedExtensionsGrid(count: 0, width: Self.fiveAcross)
    #expect(grid.rows == 0)
    #expect(grid.height == 0)
  }

  @Test(arguments: [(CGFloat(212), CGFloat(64)), (CGFloat(171), CGFloat(100))])
  func theRowReportsItsRowsHeight(width: CGFloat, height: CGFloat) {
    #expect(PinnedExtensionsView.height(count: 10, width: width) == height)
    let row = PinnedExtensionsView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    row.show((0..<10).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)") })
    row.layoutSubtreeIfNeeded()
    #expect(row.tiles.count == 10)
    #expect(row.tiles.map(\.frame.maxY).max() == height)
    #expect(row.tiles.map(\.frame.maxX).max() == width)
  }
}

/// The Site Control Center's rules (design D4, D5, D9).
@MainActor
struct SiteControlCenterLogicTests {
  @Test func pinnedComeFirstInTheirOrderThenAToZ() {
    let actions = [
      FakeExtensionAction(id: "z", name: "Zebra", title: "Aardvark", pinned: false),
      FakeExtensionAction(id: "p2", name: "Second", pinned: true),
      FakeExtensionAction(id: "a10", name: "App 10", pinned: false),
      FakeExtensionAction(id: "p1", name: "Alpha", pinned: true),
      FakeExtensionAction(id: "a2", name: "App 2", pinned: false),
    ]
    #expect(SiteControlCenterLogic.ordered(actions).map(\.extensionID) == ["p2", "p1", "a2", "a10", "z"])
  }

  @Test(arguments: ["chrome://settings/", "devtools://devtools/x", "view-source:https://a.com/", "file:///a.txt"])
  func siteInfoIsHiddenOnInternalPages(url: String) {
    #expect(!SiteControlCenterLogic.showsSiteInfo(url: URL(string: url)))
  }

  @Test(arguments: ["http://a.com/", "https://a.com/"])
  func siteInfoShowsOnWebPages(url: String) {
    #expect(SiteControlCenterLogic.showsSiteInfo(url: URL(string: url)))
  }

  @Test func theGridScrollsBeyondEightRows() {
    #expect(!SiteControlCenterLogic.scrolls(tileCount: 1))
    #expect(!SiteControlCenterLogic.scrolls(tileCount: 32))
    #expect(SiteControlCenterLogic.scrolls(tileCount: 33))
    #expect(SiteControlCenterLogic.scrollingGridHeight == 312)
  }

  @Test func theNotSecureIconFollowsChromium() {
    #expect(URLDisplay.showsNotSecure(for: FakeTab(id: 1, url: "http://a.com/", isNotSecure: true)))
    #expect(!URLDisplay.showsNotSecure(for: FakeTab(id: 1, url: "http://localhost/")))
    #expect(!URLDisplay.showsNotSecure(for: nil))
  }

  /// A dynamic colour's sRGB components under an appearance.
  func resolved(_ color: NSColor, _ name: NSAppearance.Name) -> [CGFloat] {
    var components: [CGFloat] = []
    NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
      let rgb = color.usingColorSpace(.sRGB)!
      components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
    }
    return components
  }

  @Test func theDefaultBadgeIsBlackOnWhiteAndWhiteOnDark() {
    let background = ExtensionBadgeColors.background(nil)
    let text = ExtensionBadgeColors.text(nil, background: nil)
    #expect(resolved(background, .aqua) == [1, 1, 1])
    #expect(resolved(text, .aqua) == [0, 0, 0])
    #expect(resolved(text, .darkAqua) == [1, 1, 1])
    #expect(ExtensionBadgeColors.relativeLuminance(NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1)) < 0.02)
    #expect(resolved(background, .darkAqua).allSatisfy { $0 < 0.15 })
  }

  @Test func aBadgeColourGetsTheTextThatContrastsMore() {
    #expect(ExtensionBadgeColors.text(nil, background: .yellow) == .black)
    #expect(ExtensionBadgeColors.text(nil, background: NSColor(srgbRed: 0, green: 0, blue: 0.5, alpha: 1)) == .white)
  }

  @Test func theExtensionsTextColourWins() {
    let blue = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    #expect(ExtensionBadgeColors.text(blue, background: .yellow) == blue)
    #expect(ExtensionBadgeColors.background(blue) == blue)
  }

  @Test func anUnpinnedActionOpensFromTheSiteControls() {
    let browser = FakeBrowser()
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: UserDefaults(suiteName: #function)!))
    browser.clairWindow = controller
    controller.runExtension("a", pinned: false)
    controller.runExtension("b", pinned: true)
    #expect(
      browser.commands == [
        "runExtension a \(AnchorKind.siteControls.rawValue)",
        "runExtension b \(AnchorKind.extensionAction.rawValue)",
      ])
  }
}

/// Where everything in the Site Control Center goes (migrate-window-to-appkit
/// D5), as SwiftUI laid it out on `main`.
struct SiteControlCenterLayoutTests {
  /// The popover's height for that many extensions, the + tile besides.
  @Test(arguments: [(0, 132.0, false), (3, 132.0, false), (4, 172.0, false), (31, 412.0, false), (32, 412.0, true)])
  func theHeightFollowsTheRows(extensions: Int, height: CGFloat, scrolls: Bool) {
    let layout = SiteControlCenterLayout(tileCount: extensions + 1)
    #expect(layout.size == CGSize(width: 236, height: height))
    #expect(layout.scrolls == scrolls)
  }

  @Test func thePiecesAreWhereArcHasThem() {
    let layout = SiteControlCenterLayout(tileCount: 4)
    #expect(layout.headingFrame(textSize: CGSize(width: 73.5, height: 16)) == CGRect(x: 10, y: 10.5, width: 73.5, height: 16))
    #expect(layout.gridFrame == CGRect(x: 10, y: 37, width: 216, height: 32))
    #expect(layout.dividerFrame == CGRect(x: 10, y: 79, width: 216, height: 1))
    #expect(layout.pillFrame(textWidth: 51.5) == CGRect(x: 10, y: 90, width: 75.5, height: 32))
    #expect(layout.moreFrame == CGRect(x: 194, y: 90, width: 32, height: 32))
  }

  /// Tiles on a 56 × 40 pitch, four to a row, in a scroll view 3 pt larger
  /// each side than the grid, so that the badges aren't cut off.
  @Test func theTilesAreOnAGrid() {
    let layout = SiteControlCenterLayout(tileCount: 6)
    #expect(layout.scrollFrame == CGRect(x: 7, y: 34, width: 222, height: 78))
    #expect(layout.documentSize == CGSize(width: 222, height: 78))
    #expect(layout.tileFrame(0) == CGRect(x: 3, y: 3, width: 51, height: 35))
    #expect(layout.tileFrame(3) == CGRect(x: 171, y: 3, width: 51, height: 35))
    #expect(layout.tileFrame(5) == CGRect(x: 59, y: 43, width: 51, height: 35))
  }

  /// As SwiftUI laid it out on `main` with scrollers that always show: the
  /// column, 17 pt wider, centred in the content.
  @Test func aScrollerThatTakesRoomWidensTheColumn() {
    let layout = SiteControlCenterLayout(tileCount: 40, scrollerWidth: 17)
    #expect(layout.headingFrame(textSize: CGSize(width: 73.5, height: 16)).minX == 1.5)
    #expect(layout.gridFrame == CGRect(x: 1.5, y: 37, width: 216, height: 312))
    #expect(layout.scrollFrame == CGRect(x: -1.5, y: 34, width: 239, height: 318))
    #expect(layout.documentSize.width == 222)
    #expect(layout.dividerFrame == CGRect(x: 1.5, y: 359, width: 216, height: 1))
    #expect(layout.pillFrame(textWidth: 51.5).minX == 1.5)
    #expect(layout.moreFrame.minX == 185.5)
    // Without scrolling, the scroller takes nothing.
    #expect(SiteControlCenterLayout(tileCount: 4, scrollerWidth: 17).gridFrame.minX == 10)
  }

  @Test func pastEightRowsTheGridScrolls() {
    let layout = SiteControlCenterLayout(tileCount: 40)
    #expect(layout.gridFrame.height == 312)
    #expect(layout.scrollFrame.height == 318)
    #expect(layout.documentSize.height == CGFloat(10 * 32 + 9 * 8 + 6))
  }
}

/// The Site Control Center's content on the window's model.
@MainActor
@Suite(.serialized)
struct SiteControlCenterViewTests {
  private static var windows: [NSWindow] = []

  final class Log {
    var dismissed = 0
  }

  private let w = PinWindow(suite: "SiteControlCenterViewTests")
  private let log = Log()
  private let controller: SiteControlCenterViewController
  private let window: NSWindow

  init() {
    w.browser.addTab(title: "Page", url: "https://a.com/")
    w.browser.setExtensionActions([
      FakeExtensionAction(id: "z", name: "Zebra", pinned: false),
      FakeExtensionAction(id: "p", name: "Pinned", pinned: true),
      FakeExtensionAction(id: "off", name: "Off", pinned: false, enabled: false),
    ])
    let log = log
    controller = SiteControlCenterViewController(model: w.model, actions: w.controller) { log.dismissed += 1 }
    let view = controller.view
    window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    Self.windows.append(window)
    settle()
  }

  private var content: SiteControlCenterView { controller.view as! SiteControlCenterView }
  private var tiles: [SiteControlCenterTileView] { content.grid.tiles }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    content.layoutSubtreeIfNeeded()
  }

  private func elements() -> [NSView] { accessibilityElements(in: content) }

  private func hover(_ tile: SiteControlCenterTileView, _ isOver: Bool) throws {
    let event = try #require(
      NSEvent.mouseEvent(
        with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
    if isOver { tile.hover.mouseEntered(with: event) } else { tile.hover.mouseExited(with: event) }
    // After the badge's fade.
    RunLoop.main.run(until: .now + 0.4)
  }

  @Test func itListsThePinnedFirstThenAToZ() {
    let elements = elements()
    #expect(elements.first is TextLabel)
    #expect((elements.first as? TextLabel)?.stringValue == "Extensions")
    let buttons = elements.dropFirst().map { "\($0.accessibilityIdentifier()) \($0.accessibilityLabel() ?? $0.accessibilityTitle() ?? "")" }
    #expect(
      buttons == [
        "clair.siteControlsExtension Pinned", "pin.fill Unpin", "clair.siteControlsExtension Off",
        "clair.siteControlsExtension Zebra", "clair.addExtension Add Extension", "clair.siteInfo Site Info",
        "clair.siteControlsMore More options",
      ])
    #expect(elements.last?.accessibilityRole() == .menuButton)
    // The tiles show no badge's text.
    #expect(tiles.allSatisfy { $0.button.accessibilityValue() == nil })
  }

  @Test func itsSizeFollowsTheExtensions() {
    #expect(controller.preferredContentSize == CGSize(width: 236, height: 132))
    w.browser.setExtensionActions((0..<4).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize == CGSize(width: 236, height: 172))
    #expect(content.grid.addTile.frame == CGRect(x: 3, y: 43, width: 48, height: 32))
  }

  @Test func aTileKeepsItsViewAsTheActionsChange() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    w.browser.setExtensionActions([
      FakeExtensionAction(id: "z", name: "Zebra", pinned: true),
      FakeExtensionAction(id: "p", name: "Pinned", pinned: true),
    ])
    settle()
    #expect(tiles.map(\.extensionID) == ["z", "p"])
    #expect(tiles.first === zebra)
  }

  /// Pinning moves a tile to the front without taking it out of its window,
  /// which would end its hover, its press and its keyboard focus.
  @Test func aTileThatMovesStaysInItsWindow() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    try hover(zebra, true)
    w.browser.setExtensionActions([
      FakeExtensionAction(id: "z", name: "Zebra", pinned: true),
      FakeExtensionAction(id: "p", name: "Pinned", pinned: true),
      FakeExtensionAction(id: "off", name: "Off", pinned: false, enabled: false),
    ])
    settle()
    #expect(tiles.map(\.extensionID) == ["z", "p", "off"])
    #expect(content.grid.subviews.map(ObjectIdentifier.init) == (tiles + [content.grid.addTile]).map(ObjectIdentifier.init))
    #expect(zebra.isHovered)
    #expect(!zebra.badge.isHidden)
  }

  @Test func aTileRunsItsActionFromTheSiteControlsAndCloses() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    zebra.button.onClick()
    #expect(w.browser.commands.last == "runExtension z \(AnchorKind.siteControls.rawValue)")
    #expect(log.dismissed == 1)
  }

  @Test func aTileThatsOffDoesNothing() throws {
    let off = try #require(tiles.first { $0.extensionID == "off" })
    let commands = w.browser.commands.count
    off.button.onClick()
    #expect(w.browser.commands.count == commands)
    #expect(log.dismissed == 0)
  }

  @Test func theBadgeShowsWhenPinnedOrUnderThePointer() throws {
    let pinned = try #require(tiles.first { $0.extensionID == "p" })
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    #expect(!pinned.badge.isHidden)
    #expect(pinned.badge.accessibilityLabel() == "Unpin")
    #expect(zebra.badge.isHidden)
    try hover(zebra, true)
    #expect(!zebra.badge.isHidden)
    #expect(zebra.badge.accessibilityLabel() == "Pin")
    #expect(elements().contains { $0 === zebra.badge })
    try hover(zebra, false)
    #expect(zebra.badge.isHidden)
  }

  @Test func theBadgePinsAndLeavesItOpen() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    try hover(zebra, true)
    zebra.badge.onClick()
    let pinned = try #require(tiles.first { $0.extensionID == "p" })
    pinned.badge.onClick()
    #expect(w.browser.commands.suffix(2) == ["pin z", "unpin p"])
    #expect(log.dismissed == 0)
  }

  @Test func theAddTileAndTheMenuOpenPagesAndClose() throws {
    content.grid.addTile.onClick()
    let menu = try #require(content.more.makeMenu())
    #expect(menu.items.map(\.title) == ["Manage Extensions…", "Add Extension…", "", "All Site Settings…"])
    for item in menu.items where !item.isSeparatorItem {
      menu.performActionForItem(at: menu.index(of: item))
    }
    let open = OpenDisposition.newForegroundTab.rawValue
    #expect(
      w.browser.commands.suffix(4) == [
        "open https://chromewebstore.google.com/ \(open)", "open chrome://extensions \(open)",
        "open https://chromewebstore.google.com/ \(open)", "open chrome://settings/content \(open)",
      ])
    #expect(log.dismissed == 4)
  }

  @Test func siteInfoOpensThePageInfoAndCloses() {
    content.siteInfo.onClick()
    #expect(w.browser.commands.last == "pageInfo \(AnchorKind.siteControls.rawValue) 0")
    #expect(log.dismissed == 1)
    #expect(content.siteInfo.frame == CGRect(x: 10, y: 90, width: content.siteInfo.textWidth + 24, height: 32))
  }

  @Test func siteInfoHidesOnAnInternalPage() {
    #expect(!content.siteInfo.isHidden)
    w.browser.addTab(title: "Settings", url: "chrome://settings/")
    settle()
    #expect(content.siteInfo.isHidden)
  }
}
