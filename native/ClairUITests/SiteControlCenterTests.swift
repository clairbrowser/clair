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
    #expect((elements.first as? NSTextField)?.stringValue == "Extensions")
    let buttons = elements.dropFirst().map {
      let label = $0.accessibilityLabel() ?? ""
      return "\($0.accessibilityIdentifier()) \(label.isEmpty ? $0.accessibilityTitle() ?? "" : label)"
    }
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

  /// 236 pt wide, and a row taller for each four tiles, the + tile among
  /// them, up to eight rows, past which the grid scrolls.
  @Test func itsSizeFollowsTheExtensions() {
    let one = controller.preferredContentSize
    #expect(one.width == 236)
    w.browser.setExtensionActions((0..<4).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize == CGSize(width: 236, height: one.height + 40))
    let add = content.grid.addTile
    #expect(content.grid.convert(add.bounds, from: add).origin == CGPoint(x: 3, y: 43))
    w.browser.setExtensionActions((0..<31).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize.height == one.height + 7 * 40)
    #expect(!content.scrollView.hasVerticalScroller)
    w.browser.setExtensionActions((0..<40).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize.height == one.height + 7 * 40)
    #expect(content.scrollView.hasVerticalScroller)
    // Every row scrolls, with the badges' room above and below.
    #expect(content.grid.frame.height == CGFloat(11 * 40 - 2))
  }

  /// Arc's places: the heading, the grid and the footer 10 pt in, 10 pt
  /// apart with the line between, the pill around its text, "…" at the
  /// trailing end, the tiles on a 56 × 40 pt pitch, four to a row.
  @Test func thePiecesAreWhereArcHasThem() throws {
    w.browser.setExtensionActions((0..<5).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    func frame(_ view: NSView) -> CGRect { content.convert(view.bounds, from: view) }
    let heading = content.convert(
      content.headingLabel.alignmentRect(forFrame: content.headingLabel.bounds), from: content.headingLabel)
    #expect(heading.minX == 10 && heading.minY >= 10)
    let first = frame(tiles[0].button), fifth = frame(tiles[4].button), second = frame(tiles[1].button)
    #expect(first.minX == 10 && first.size == CGSize(width: 48, height: 32))
    #expect(nearly(first.minY - heading.maxY, 10, in: content))
    #expect(second.minX - first.minX == 56 && fifth.minY - first.minY == 40 && fifth.minX == first.minX)
    let add = frame(content.grid.addTile)
    #expect(add.minX == first.minX + 56 && add.minY == fifth.minY)
    let pill = frame(content.siteInfo), more = frame(content.more)
    #expect(pill.minX == 10 && pill.height == 32 && pill.minY == add.maxY + 21)
    let text = content.siteInfo.label.intrinsicContentSize.width
    #expect(abs(pill.width - (text + 24)) <= 0.5, "\(pill) for \(text)")
    #expect(more.maxX == 226 && more.size == CGSize(width: 32, height: 32) && more.midY == pill.midY)
    #expect(content.bounds.maxY - pill.maxY == 10)
    // The badge at the tile's bottom-trailing corner, 3 pt past it.
    let badge = frame(tiles[0].badge)
    #expect(badge == CGRect(x: first.minX + 37, y: first.minY + 21, width: 14, height: 14))
  }

  /// With no extension, and with more rows than show, which scroll
  /// (adopt-idiomatic-appkit-window D12).
  @Test(arguments: [0, 3, 40])
  func itsLayoutIsSound(extensions: Int) {
    w.browser.setExtensionActions(
      (0..<extensions).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: $0 == 1) })
    let view = SiteControlCenterView(model: w.model, actions: nil) {}
    let size = view.contentSize()
    expectSoundLayout(of: view, sizes: [size])
  }

  /// The tiles and Site Info follow the model with nothing telling them, in
  /// the next layout pass (adopt-idiomatic-appkit-window D9).
  @Test func itFollowsTheModel() throws {
    let view = SiteControlCenterView(model: w.model, actions: nil) {}
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.contentSize()), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    defer { window.close() }
    view.layoutSubtreeIfNeeded()
    #expect(view.grid.tiles.map(\.extensionID) == ["p", "off", "z"])
    w.browser.setExtensionActions([FakeExtensionAction(id: "n", name: "New", pinned: false)])
    view.layoutSubtreeIfNeeded()
    #expect(view.grid.tiles.map(\.extensionID) == ["n"])
    #expect(!view.siteInfo.isHidden)
    w.browser.addTab(title: "Settings", url: "chrome://settings/")
    view.layoutSubtreeIfNeeded()
    #expect(view.siteInfo.isHidden)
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
    let builds = content.grid.builds
    w.browser.setExtensionActions([
      FakeExtensionAction(id: "z", name: "Zebra", pinned: true),
      FakeExtensionAction(id: "p", name: "Pinned", pinned: true),
      FakeExtensionAction(id: "off", name: "Off", pinned: false, enabled: false),
    ])
    settle()
    #expect(tiles.map(\.extensionID) == ["z", "p", "off"])
    #expect(content.grid.builds == builds + 1)
    #expect(
      content.grid.gridView.subviews.map(ObjectIdentifier.init)
        == (tiles + [content.grid.addTile]).map(ObjectIdentifier.init))
    #expect(zebra.isHovered)
    #expect(!zebra.badge.isHidden)
    #expect(content.convert(zebra.bounds, from: zebra).minX == 10)
    // A change that keeps the order builds nothing.
    w.browser.setExtensionActions([
      FakeExtensionAction(id: "z", name: "Zebra", title: "Zebra!", pinned: true),
      FakeExtensionAction(id: "p", name: "Pinned", pinned: true),
      FakeExtensionAction(id: "off", name: "Off", pinned: false, enabled: false),
    ])
    settle()
    #expect(content.grid.builds == builds + 1)
    #expect(zebra.button.help == "Zebra!")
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
    let menu = try #require(content.more.makeMenu?())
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
  }

  @Test func siteInfoHidesOnAnInternalPage() {
    #expect(!content.siteInfo.isHidden)
    w.browser.addTab(title: "Settings", url: "chrome://settings/")
    settle()
    #expect(content.siteInfo.isHidden)
  }
}
