// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// How pinned extensions wrap.
@MainActor
struct PinnedExtensionsGridTests {
  /// A row with room for four tiles across, as Arc's narrower sidebars have.
  static let fourAcross: CGFloat = 171
  /// The default sidebar's row, with room for five.
  static let fiveAcross: CGFloat = 212

  @Test(arguments: [
    (4, 4, 1), (5, 3, 2), (7, 4, 2), (9, 3, 3), (10, 4, 3),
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

/// The Site Control Center's rules.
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

  @Test func theNotSecureIconFollowsChromium() {
    #expect(URLDisplay.showsNotSecure(for: FakeTab(id: 1, url: "http://a.com/", isNotSecure: true)))
    #expect(!URLDisplay.showsNotSecure(for: FakeTab(id: 1, url: "http://localhost/")))
    #expect(!URLDisplay.showsNotSecure(for: nil))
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
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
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
      FakeExtensionAction(id: "z", name: "Zebra", badge: "3", pinned: false),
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
    runLoopTurn()
    content.layoutSubtreeIfNeeded()
  }

  private func elements() -> [NSView] { accessibilityElements(in: content) }

  private func hover(_ tile: SiteControlCenterTileView, _ isOver: Bool) {
    if isOver { tile.takePointer() } else { tile.losePointer() }
    tile.hover.update()
    // After the badge's fade, which hides it once it's out.
    runLoop(within: 2) { tile.badge.isHidden == !isOver }
    settle()
  }

  @Test func itListsThePinnedFirstThenAToZ() {
    let elements = elements()
    #expect(elements.first === content.capture && content.capture.accessibilityLabel() == "Capture Full Page")
    #expect((elements.dropFirst().first as? NSTextField)?.stringValue == "Extensions")
    let buttons = elements.dropFirst(2).map {
      let label = $0.accessibilityLabel() ?? ""
      return "\($0.accessibilityIdentifier()) \(label.isEmpty ? $0.accessibilityTitle() ?? "" : label)"
    }.filter { $0 != " " }  // The settings' own texts, which have a value alone.
    #expect(
      buttons == [
        "clair.siteControlsExtension Pinned", "pin.fill Unpin", "clair.siteControlsExtension Off",
        "clair.siteControlsExtension Zebra", "clair.addExtension Add Extension",
        "clair.developerMode Developer Mode", "clair.blockAds Block Ads & Trackers", "clair.siteInfo Secure", "clair.siteControlsMore More options",
      ])
    #expect(elements.last?.accessibilityRole() == .menuButton)
    #expect(content.siteInfo.accessibilityHelp() == "Site Info")
    // A tile's value is its badge's text.
    #expect(tiles.map { $0.button.accessibilityValue() as? String } == ["", "", "3"])
  }

  /// 244 pt wide, and a row taller for each four tiles, the + tile among
  /// them, however many there are.
  @Test func itsSizeFollowsTheExtensions() {
    let one = controller.preferredContentSize
    #expect(one.width == 244)
    w.browser.setExtensionActions((0..<4).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize == CGSize(width: 244, height: one.height + 40))
    let add = content.grid.addTile
    #expect(content.grid.convert(add.bounds, from: add).origin == CGPoint(x: 0, y: 40))
    w.browser.setExtensionActions((0..<40).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    #expect(controller.preferredContentSize.height == one.height + 10 * 40)
  }

  /// A regression: a setting's label longer than the column, as in a longer
  /// language, was cut short. The popover is as wide as the label needs while
  /// its row shows, with the tiles where they were, and as it was once the row
  /// goes.
  @Test func itsWidthFollowsTheLongestLabel() {
    let row = content.suggestSafari
    row.label.stringValue = String(repeating: "Lange Beschriftung ", count: 2)
    let plain = controller.preferredContentSize
    settle()
    #expect(plain.width == 244 && controller.preferredContentSize == plain)
    w.browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    let wide = controller.preferredContentSize
    #expect(wide.width > 244)
    window.setContentSize(wide)
    settle()
    #expect(row.label.alignmentRect(forFrame: row.label.frame).width >= row.label.intrinsicContentSize.width)
    for view in [content.capture, row] as [NSView] {
      let frame = content.convert(view.bounds, from: view)
      #expect(frame.minX == 14 && frame.maxX == wide.width - 14, "\(view)")
    }
    #expect(content.convert(tiles[0].bounds, from: tiles[0]).minX == 14)
    w.browser.addTab(title: "Page", url: "https://a.com/")
    settle()
    #expect(controller.preferredContentSize == plain)
  }

  /// Where each piece is: the heading, the grid and the footer
  /// 14 pt in, as the protected media balloon's content is, the line 13 pt
  /// below the grid or the settings and 12 pt above the footer, the settings
  /// 15 pt below the grid, the pill around its lock and text, "…" at the
  /// trailing end, the tiles on a 56 × 40 pt pitch, four to a row.
  @Test func thePiecesAreInTheirPlaces() throws {
    w.browser.setExtensionActions((0..<5).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: false) })
    settle()
    func frame(_ view: NSView) -> CGRect { content.convert(view.bounds, from: view) }
    /// A label's text, or a symbol's ink.
    func ink(_ view: NSView) -> CGRect { content.convert(view.alignmentRect(forFrame: view.bounds), from: view) }
    let heading = ink(content.headingLabel)
    let capture = frame(content.capture)
    #expect(capture == CGRect(x: 14, y: 14, width: 216, height: 32))
    #expect(heading.minX == 14 && nearly(heading.minY - capture.maxY, 15, in: content))
    let first = frame(tiles[0].button), fifth = frame(tiles[4].button), second = frame(tiles[1].button)
    #expect(first.minX == 14 && first.size == CGSize(width: 48, height: 32))
    #expect(nearly(first.minY - heading.maxY, 10, in: content))
    #expect(second.minX - first.minX == 56 && fifth.minY - first.minY == 40 && fifth.minX == first.minX)
    let add = frame(content.grid.addTile)
    #expect(add.minX == first.minX + 56 && add.minY == fifth.minY)
    let pill = frame(content.siteInfo), more = frame(content.more)
    #expect(pill.minX == 14 && pill.height == 32)
    #expect(nearly(pill.minY - frame(content.blockAds).maxY, 13 + 1 + 12, in: content))
    let text = ink(content.siteInfo.label), lock = ink(content.siteInfo.lock)
    #expect(nearly(lock.minX - pill.minX, 12, in: content) && nearly(pill.maxX - text.maxX, 12, in: content))
    #expect(nearly(text.minX - lock.maxX, 6, in: content), "\(lock) and \(text)")
    #expect(more.maxX == 230 && more.size == CGSize(width: 32, height: 32) && more.midY == pill.midY)
    #expect(content.bounds.maxY - pill.maxY == 14)
    // The badge at the tile's bottom-trailing corner, 3 pt past it.
    let badge = frame(tiles[0].badge)
    #expect(badge == CGRect(x: first.minX + 37, y: first.minY + 21, width: 14, height: 14))
    w.browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(nearly(ink(content.settingsHeading).minY - frame(content.grid.addTile).maxY, 15, in: content))
    #expect(nearly(frame(content.blockAds).minY - frame(content.developerMode).maxY, 10, in: content))
    #expect(nearly(frame(content.suggestSafari).minY - frame(content.blockAds).maxY, 10, in: content))
    #expect(nearly(frame(content.siteInfo).minY - frame(content.suggestSafari).maxY, 13 + 1 + 12, in: content))
    // A page of Clair's own, with no setting.
    w.browser.addTab(title: "New Tab", url: "chrome://newtab/")
    settle()
    #expect(frame(content.more).minY == frame(content.grid.addTile).maxY + 13 + 1 + 12)
    #expect(content.capture.isHidden && ink(content.headingLabel).minY < 14 + 4)
  }

  /// With no extension, and with many rows, each with no switch in the
  /// "Settings" section, with two and with all three.
  @Test(arguments: [0, 40])
  func itsLayoutIsSound(extensions: Int) {
    w.browser.setExtensionActions(
      (0..<extensions).map { FakeExtensionAction(id: "e\($0)", name: "E\($0)", pinned: $0 == 1) })
    for (url, switches) in [("chrome://settings/", 0), ("https://a.com/", 2), ("https://www.netflix.com/", 3)] {
      w.browser.addTab(title: "Page", url: url)
      let view = SiteControlCenterView(model: w.model, actions: nil) {}
      let size = view.contentSize()
      #expect([view.developerMode, view.blockAds, view.suggestSafari].filter { !$0.isHidden }.count == switches)
      expectSoundLayout(of: view, sizes: [size])
    }
  }

  /// The tiles and Site Info follow the model with nothing telling them, in
  /// the next layout pass.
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
    #expect(!view.siteInfo.isHidden && view.siteInfo.label.stringValue == "Secure")
    let tab = try #require(w.model.activeTab as? FakeTab)
    w.browser.change(tab.with(isNotSecure: true))
    view.layoutSubtreeIfNeeded()
    #expect(view.siteInfo.label.stringValue == "Not Secure" && view.siteInfo.accessibilityLabel() == "Not Secure")
    w.browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    view.layoutSubtreeIfNeeded()
    #expect(!view.suggestSafari.isHidden && view.suggestSafari.isOn)
    w.model.protectedMedia.setOff(true, for: "netflix.com")
    view.layoutSubtreeIfNeeded()
    #expect(!view.suggestSafari.isOn)
    #expect(!view.blockAds.isHidden && !view.blockAds.isEnabled && !view.blockAds.isOn)
    w.host.setEnabledBlockListIDs(["polish"], asDefaults: false)
    view.layoutSubtreeIfNeeded()
    #expect(view.blockAds.isEnabled && view.blockAds.isOn)
    w.host.setContentBlockingExcluded(true, forSite: "netflix.com")
    view.layoutSubtreeIfNeeded()
    #expect(view.blockAds.isEnabled && !view.blockAds.isOn)
    w.browser.addTab(title: "Settings", url: "chrome://settings/")
    view.layoutSubtreeIfNeeded()
    #expect(view.siteInfo.isHidden)
  }

  /// The "Settings" section shows for every web page. The Safari switch shows
  /// for a known service's page alone, and for any page of a site it's off
  /// for, and the popover is as tall as it was without it.
  @Test func theSettingsShowForTheSitesThatHaveOne() {
    let plain = controller.preferredContentSize
    #expect(!content.settingsHeading.isHidden && !content.blockAds.isHidden && content.suggestSafari.isHidden)
    w.browser.addTab(title: "Spotify", url: "https://open.spotify.com/")
    settle()
    #expect(!content.settingsHeading.isHidden && !content.suggestSafari.isHidden)
    #expect(content.suggestSafari.isOn)
    #expect(controller.preferredContentSize.height > plain.height)
    w.browser.addTab(title: "Sign in", url: "https://accounts.spotify.com/")
    settle()
    #expect(content.suggestSafari.isHidden)
    w.model.protectedMedia.setOff(true, for: "spotify.com")
    settle()
    #expect(!content.suggestSafari.isHidden && !content.suggestSafari.isOn)
    w.browser.addTab(title: "Page", url: "https://a.com/")
    settle()
    #expect(content.suggestSafari.isHidden)
    #expect(controller.preferredContentSize == plain)
    w.browser.addTab(title: "New Tab", url: "chrome://newtab/")
    settle()
    #expect(content.settingsHeading.isHidden && content.developerMode.isHidden && content.blockAds.isHidden)
    #expect(controller.preferredContentSize.height < plain.height)
  }

  /// "Capture Full Page button": it closes the popover and captures the page,
  /// waits for a capture that runs, and isn't there for a page it can't do.
  @Test func theCaptureButtonCapturesThePage() throws {
    let tab = try #require(w.model.activeTab)
    content.capture.performClick(nil)
    #expect(log.dismissed == 1 && w.browser.commands.last == "capture \(tab.tabID)")
    content.layoutSubtreeIfNeeded()
    #expect(!content.capture.isHidden && !content.capture.isEnabled)
    w.browser.capture?.completion(.tabClosed)
    content.layoutSubtreeIfNeeded()
    #expect(content.capture.isEnabled)
    let height = controller.preferredContentSize.height
    // "In a Peek": its page, not its parent's.
    let peek = try #require(w.browser.openPeek(of: tab.tabID, title: "Peek", url: "https://a.com/peek"))
    content.layoutSubtreeIfNeeded()
    content.capture.performClick(nil)
    #expect(w.browser.commands.last == "capture \(peek.tabID)")
    w.browser.capture?.completion(.tabClosed)
    w.browser.addTab(title: "Paper", url: "https://a.com/paper.pdf")
    settle()
    #expect(content.capture.isHidden && controller.preferredContentSize.height == height - 32 - 15)
  }

  /// "Switching blocking off for a site": each way is one change for the
  /// page's site and one reload, and the popover stays. With every category
  /// off, a click on the switch or on its label changes nothing.
  @Test func theBlockingSwitchIsTheSites() throws {
    w.host.setEnabledBlockListIDs(["easylist"], asDefaults: false)
    w.browser.addTab(title: "News", url: "https://news.example.com/article")
    settle()
    let before = w.browser.commands.count
    var reloads: [String] { Array(w.browser.commands.dropFirst(before)) }
    #expect(content.blockAds.isOn)
    content.blockAds.toggle.performClick(nil)
    settle()
    #expect(w.host.contentBlockingExcludedSites == ["example.com"])
    #expect(reloads == ["reload"] && !content.blockAds.isOn)
    content.blockAds.toggle.performClick(nil)
    settle()
    #expect(w.host.contentBlockingExcludedSites.isEmpty)
    #expect(reloads == ["reload", "reload"] && content.blockAds.isOn)

    w.host.setContentBlockingExcluded(true, forSite: "example.com")
    w.host.setEnabledBlockListIDs([], asDefaults: false)
    settle()
    #expect(!content.blockAds.isOn && !content.blockAds.isEnabled)
    content.blockAds.toggle.performClick(nil)
    let row = content.blockAds
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseUp, location: row.convert(NSPoint(x: 5, y: row.bounds.midY), to: nil), modifierFlags: [],
        timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    row.mouseUp(with: event)
    #expect(w.host.contentBlockingExcludedSites == ["example.com"])
    #expect(reloads.count == 2 && log.dismissed == 0)
  }

  /// "Changing the Developer Mode switch": on for a local page and off for
  /// another site by default, it changes the page's site at once, and neither
  /// reloads the page nor closes the popover.
  @Test func theDeveloperModeSwitchIsTheSites() {
    w.browser.addTab(title: "Shop", url: "http://localhost:3000/")
    settle()
    #expect(content.developerMode.isOn)
    w.browser.addTab(title: "Docs", url: "https://docs.example.com/")
    settle()
    #expect(!content.developerMode.isHidden && !content.developerMode.isOn)
    let commands = w.browser.commands
    content.developerMode.toggle.performClick(nil)
    #expect(w.model.developerMode.sites == ["example.com"])
    settle()
    #expect(content.developerMode.isOn)
    #expect(w.browser.commands == commands && log.dismissed == 0)
  }

  /// On a page that is no known service's, the switch shows once the message
  /// has, on, and where the site was turned off earlier, off.
  @Test func aPageThatTriedHasTheSwitch() async {
    let clock = ProtectedMediaLogicTests.Clock()
    clock.install(in: w.model.protectedMedia)
    let tab = w.browser.addTab(title: "Video", url: "https://video.example.com/")
    w.browser.host.requestProtectedMedia(in: tab)
    settle()
    #expect(content.suggestSafari.isHidden)
    await clock.end(w.model.protectedMedia.waits[tab.tabID])
    // As the window does, which isn't on the screen here.
    #expect(w.model.protectedMedia.activeTabShows(tab.url, in: tab.tabID) != nil)
    settle()
    #expect(!content.suggestSafari.isHidden && content.suggestSafari.isOn)
    content.suggestSafari.toggle.performClick(nil)
    #expect(w.model.protectedMedia.offSites == ["example.com"])
    w.browser.addTab(title: "Page", url: "https://a.com/")
    settle()
    #expect(content.suggestSafari.isHidden)
    w.browser.addTab(title: "Another page", url: "https://www.example.com/")
    settle()
    #expect(!content.suggestSafari.isHidden && !content.suggestSafari.isOn)
  }

  /// The switch turns the message off for the page's site and on again, and
  /// leaves the popover open and the page alone.
  @Test func theSwitchIsTheSites() {
    w.browser.addTab(title: "Netflix", url: "https://www.netflix.com/browse")
    settle()
    let commands = w.browser.commands
    content.suggestSafari.toggle.performClick(nil)
    #expect(w.model.protectedMedia.offSites == ["netflix.com"])
    w.browser.addTab(title: "Help", url: "https://help.netflix.com/")
    settle()
    #expect(!content.suggestSafari.isHidden && !content.suggestSafari.isOn)
    content.suggestSafari.toggle.performClick(nil)
    settle()
    #expect(w.model.protectedMedia.offSites.isEmpty)
    #expect(content.suggestSafari.isOn)
    #expect(log.dismissed == 0)
    #expect(w.browser.commands == commands)
  }

  /// "Suggest Opening in Safari switch": a click on the label turns the
  /// switch as one on the switch does, and one let go of outside doesn't.
  @Test func theLabelsClickIsTheSwitchs() throws {
    w.browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    let row = content.suggestSafari
    let superview = try #require(content.superview)
    func click(releasedAt release: NSPoint) throws {
      let start = NSPoint(x: row.label.bounds.midX, y: row.label.bounds.midY)
      let point = row.label.convert(start, to: nil)
      // Where the window would send it.
      let hit = try #require(content.hitTest(superview.convert(point, from: nil)))
      #expect(hit === row)
      for (type, location) in [(NSEvent.EventType.leftMouseDown, point), (.leftMouseUp, release)] {
        let event = try #require(
          NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        if type == .leftMouseDown { hit.mouseDown(with: event) } else { hit.mouseUp(with: event) }
      }
    }
    let inside = row.convert(NSPoint(x: 5, y: row.bounds.midY), to: nil)
    try click(releasedAt: inside)
    #expect(!row.isOn && w.model.protectedMedia.offSites == ["netflix.com"])
    try click(releasedAt: NSPoint(x: -50, y: -50))
    #expect(!row.isOn)
    try click(releasedAt: inside)
    #expect(row.isOn && w.model.protectedMedia.offSites.isEmpty)
    // The switch takes its own clicks.
    let middle = NSPoint(x: row.toggle.bounds.midX, y: row.toggle.bounds.midY)
    #expect(content.hitTest(superview.convert(middle, from: row.toggle))?.isDescendant(of: row.toggle) == true)
  }

  /// Turned on again on a page that isn't the service's own, the switch stays
  /// for as long as the popover shows that site.
  @Test func aSwitchTurnedOnAgainStays() {
    w.model.protectedMedia.setOff(true, for: "spotify.com")
    w.browser.addTab(title: "Sign in", url: "https://accounts.spotify.com/")
    settle()
    content.suggestSafari.toggle.performClick(nil)
    settle()
    #expect(!content.suggestSafari.isHidden && content.suggestSafari.isOn)
    w.browser.addTab(title: "Page", url: "https://a.com/")
    settle()
    #expect(content.suggestSafari.isHidden)
  }

  /// Pinning moves a tile to the front without taking it out of its window,
  /// which would end its hover, its press and its keyboard focus.
  @Test func aTileThatMovesStaysInItsWindow() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    hover(zebra, true)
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
    #expect(content.convert(zebra.bounds, from: zebra).minX == 14)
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
    hover(zebra, true)
    #expect(!zebra.badge.isHidden)
    #expect(zebra.badge.accessibilityLabel() == "Pin")
    #expect(elements().contains { $0 === zebra.badge })
    hover(zebra, false)
    #expect(zebra.badge.isHidden)
  }

  @Test func theBadgePinsAndLeavesItOpen() throws {
    let zebra = try #require(tiles.first { $0.extensionID == "z" })
    hover(zebra, true)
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

  /// "The connection in the pill": a lock and its words for a level that says
  /// something, else "Site Info" alone, with no room left for the lock.
  @Test(arguments: [
    (SecurityLevel.secure, "Secure", true), (.warning, "Not Secure", true), (.dangerous, "Not Secure", true),
    (.none, "Site Info", false),
  ])
  func thePillFollowsChromiumsLevel(level: SecurityLevel, text: String, hasLock: Bool) {
    let tab = w.browser.addTab(title: "Other", url: "https://other.example/")
    w.browser.change(tab.with(securityLevel: level))
    settle()
    let pill = content.siteInfo
    #expect(pill.label.stringValue == text && pill.accessibilityLabel() == text)
    #expect(pill.accessibilityHelp() == (hasLock ? "Site Info" : nil))
    #expect(pill.lock.isHidden != hasLock)
    let label = pill.convert(pill.label.alignmentRect(forFrame: pill.label.bounds), from: pill.label)
    #expect(hasLock ? label.minX > 24 : nearly(label.minX, 12, in: content), "\(label)")
    #expect(nearly(pill.bounds.maxX - label.maxX, 12, in: content))
  }

  @Test func siteInfoOpensThePageInfoAndCloses() {
    content.siteInfo.onClick()
    #expect(w.browser.commands.last == "pageInfo \(AnchorKind.siteControls.rawValue) 0")
    #expect(log.dismissed == 1)
  }
}
