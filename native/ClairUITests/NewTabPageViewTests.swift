// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The detailed one-colour logos, bundled from resources/icon/
/// (add-new-tab-page-shortcuts D8): the cabbit alone for Dark Mode, cut out
/// of its tile for Light Mode.
@MainActor
struct NewTabPageLogoTests {
  @Test func bothLoadAsSquareTemplates() throws {
    for image in [NewTabPageView.logoImage, NewTabPageView.tiledLogoImage] {
      let image = try #require(image)
      #expect(image.isTemplate)
      #expect(image.size.width > 0)
      #expect(image.size.width == image.size.height)
    }
    #expect(NewTabPageView.logoImage !== NewTabPageView.tiledLogoImage)
  }

  @Test func eachAppearanceHasItsLogo() throws {
    let light = try #require(NSAppearance(named: .aqua))
    let dark = try #require(NSAppearance(named: .darkAqua))
    #expect(NewTabPageView.logoImage(for: light) === NewTabPageView.tiledLogoImage)
    #expect(NewTabPageView.logoImage(for: dark) === NewTabPageView.logoImage)
  }

  @Test func theViewFollowsItsAppearance() {
    let view = NewTabPageView()
    view.appearance = NSAppearance(named: .darkAqua)
    #expect(view.logoView.image === NewTabPageView.logoImage)
    view.appearance = NSAppearance(named: .aqua)
    #expect(view.logoView.image === NewTabPageView.tiledLogoImage)
    view.appearance = NSAppearance(named: .darkAqua)
    #expect(view.logoView.image === NewTabPageView.logoImage)
    #expect(view.logoView.contentTintColor == NewTabPageColors.logo)
    #expect(NewTabPageColors.logo == NewTabPageColors.keyCapFill)
  }

  /// The details are cut out of the cabbit alone: the middle of an eye is
  /// clear, and the fur below it is not.
  @Test func theCabbitsEyesAreCutOut() throws {
    let rep = try Self.render(#require(NewTabPageView.logoImage))
    let box = (x: 113.56, y: 142.44, side: 796.88)
    #expect(Self.alpha(rep, box, 402, 644) < 0.1)
    #expect(Self.alpha(rep, box, 402, 720) > 0.9)
  }

  /// In the tile it's the other way round: the eye is the tile's colour, and
  /// the fur below it is clear.
  @Test func theTilesCabbitIsCutOut() throws {
    let rep = try Self.render(#require(NewTabPageView.tiledLogoImage))
    let box = (x: 100.0, y: 100.0, side: 824.0)
    #expect(Self.alpha(rep, box, 402, 644) > 0.9)
    #expect(Self.alpha(rep, box, 402, 720) < 0.1)
    // A corner of the tile, clear of the cabbit's ears.
    #expect(Self.alpha(rep, box, 140, 300) > 0.9)
  }

  static let side = 256

  static func render(_ image: NSImage) throws -> NSBitmapImageRep {
    let rep = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    NSGraphicsContext.restoreGraphicsState()
    return rep
  }

  /// The alpha at a point on make_icon.py's 1024 px canvas, in a rendering of
  /// an SVG whose view box is `box`.
  static func alpha(
    _ rep: NSBitmapImageRep, _ box: (x: Double, y: Double, side: Double), _ x: Double, _ y: Double
  ) -> CGFloat {
    let scale = Double(side) / box.side
    let pixel = (x: Int(((x - box.x) * scale).rounded()), y: Int(((y - box.y) * scale).rounded()))
    return rep.colorAt(x: pixel.x, y: pixel.y)?.alphaComponent ?? -1
  }
}

/// The key caps (D5): one size for every key, a symbol for each modifier, Tab
/// and the click, and the letter itself for L and C.
@MainActor
struct NewTabKeyCapTests {
  @Test func everyCapIsTheSameSquare() {
    #expect(NewTabKeyCap.side == 22)
    #expect(NewTabKeyCap.width(ofKeys: 1) == 22)
    #expect(NewTabKeyCap.width(ofKeys: 2) == 48)
    #expect(NewTabKeyCap.width(ofKeys: 3) == 74)
    #expect(NewTabKeyCap.width(ofKeys: 0) == 0)
  }

  @Test func theKeysOfEachRow() {
    #expect(NewTabPageShortcut.all.map { $0.keys.map(\.symbols) } == [
      [["command"], []],
      [["shift"], ["command"], []],
      [["option"], ["pointer.arrow.rays", "cursorarrow.rays"]],
      [["shift"], ["pointer.arrow.rays", "cursorarrow.rays"]],
    ])
  }

  /// Every key but a letter finds a symbol on this macOS, and every symbol
  /// fits its cap.
  @Test func everySymbolLoadsAndFits() throws {
    for key in NewTabPageShortcut.all.flatMap(\.keys) {
      if key.symbols.isEmpty {
        #expect(NewTabKeyCap.symbol(for: key) == nil)
        continue
      }
      let image = try #require(NewTabKeyCap.symbol(for: key), "\(key.text)")
      #expect(image.size.width <= NewTabKeyCap.side - 4, "\(key.text)")
      #expect(image.size.height <= NewTabKeyCap.side - 4, "\(key.text)")
    }
  }

  /// The caps of the rows line up from the list's trailing edge.
  @Test func theRowsCapsLineUp() {
    let widths = NewTabPageShortcut.all.map { NewTabKeyCap.width(ofKeys: $0.keys.count) }
    #expect(widths == [48, 74, 48, 48])
  }
}

/// What fits in a page of a given size, and where (D4).
struct NewTabPageLayoutTests {
  let rows = 4

  @Test func theBlockIs280By218() {
    #expect(NewTabPageLayout.blockSize(rowCount: rows) == CGSize(width: 280, height: 218))
  }

  @Test func theWholeBlockFromItsSizeWithMargins() {
    for size in [CGSize(width: 328, height: 266), CGSize(width: 1400, height: 900), CGSize(width: 329, height: 1000)] {
      #expect(NewTabPageLayout(size: size, rowCount: rows).content == .shortcuts)
    }
  }

  @Test func theLogoAloneBelowThat() {
    for size in [
      CGSize(width: 327, height: 266), CGSize(width: 328, height: 265), CGSize(width: 250, height: 800),
      CGSize(width: 120, height: 120),
    ] {
      #expect(NewTabPageLayout(size: size, rowCount: rows).content == .logo)
    }
  }

  @Test func nothingBelowTheLogosRoom() {
    for size in [CGSize(width: 119, height: 120), CGSize(width: 120, height: 119), CGSize(width: 60, height: 800), .zero] {
      #expect(NewTabPageLayout(size: size, rowCount: rows).content == .nothing)
    }
  }

  @Test func aWiderListNeedsMoreRoom() {
    #expect(NewTabPageLayout(size: CGSize(width: 1000, height: 600), listWidth: 320.4, rowCount: rows).content == .shortcuts)
    #expect(NewTabPageLayout(size: CGSize(width: 368, height: 600), listWidth: 320.4, rowCount: rows).content == .logo)
    #expect(NewTabPageLayout(size: CGSize(width: 360, height: 600), listWidth: 321, rowCount: rows).content == .logo)
  }
}

/// When the view shows (D3).
@MainActor
struct NewTabPageVisibilityTests {
  let newTab = FakeTab(id: 1, title: "New Tab", url: "chrome://newtab/")

  @Test func aRegularWindowOnANewTabPage() {
    #expect(NewTabPageVisibility.shows(tab: newTab, profileKind: .regular, showsStill: false))
  }

  @Test func notInIncognitoOrGuestWindows() {
    #expect(!NewTabPageVisibility.shows(tab: newTab, profileKind: .incognito, showsStill: false))
    #expect(!NewTabPageVisibility.shows(tab: newTab, profileKind: .guest, showsStill: false))
  }

  @Test func notOnAVisitedPage() {
    let page = FakeTab(id: 2, title: "Example", url: "https://example.com/")
    #expect(!NewTabPageVisibility.shows(tab: page, profileKind: .regular, showsStill: false))
    #expect(!NewTabPageVisibility.shows(tab: nil, profileKind: .regular, showsStill: false))
  }

  @Test func notOverAStill() {
    #expect(!NewTabPageVisibility.shows(tab: newTab, profileKind: .regular, showsStill: true))
  }

  @Test func notOnACrashedNewTabPage() {
    #expect(!NewTabPageVisibility.shows(tab: newTab.with(isCrashed: true), profileKind: .regular, showsStill: false))
  }
}

/// The view itself (D2, D4, D5, D7).
@MainActor
struct NewTabPageViewTests {
  func makeView(width: CGFloat, height: CGFloat) -> NewTabPageView {
    let view = NewTabPageView()
    view.frame = CGRect(x: 0, y: 0, width: width, height: height)
    view.layoutSubtreeIfNeeded()
    return view
  }

  @Test func takesNoEvents() {
    let host = NSView(frame: CGRect(x: 0, y: 0, width: 1000, height: 700))
    let view = makeView(width: 1000, height: 700)
    host.addSubview(view)
    for x in stride(from: 0, through: 1000, by: 25) {
      for y in stride(from: 0, through: 700, by: 25) {
        #expect(view.hitTest(CGPoint(x: x, y: y)) == nil)
      }
    }
    // The logo and every row too: the host finds nothing.
    for piece in [view.logoView] + view.labels + view.keyCaps {
      let centre = view.convert(CGPoint(x: piece.frame.midX, y: piece.frame.midY), to: host)
      #expect(host.hitTest(centre) === host)
    }
  }

  @Test func theFourRowsInOrder() throws {
    let view = makeView(width: 1000, height: 700)
    #expect(view.accessibilityIdentifier() == "new-tab-page")
    #expect(view.accessibilityRole() == .group)
    let rows = try #require(view.accessibilityChildren() as? [NSAccessibilityElement])
    #expect(rows.map { $0.accessibilityLabel() ?? "" } == [
      "Open Location Bar", "Copy Page URL", "Open Link in Split View", "Open Link in Peek",
    ])
    #expect(rows.map { $0.accessibilityValue() as? String ?? "" } == ["⌘ L", "⇧ ⌘ C", "⌥ Click", "⇧ Click"])
    #expect(rows.allSatisfy { $0.accessibilityRole() == .staticText })
    // Neither the labels nor the caps are elements of their own.
    #expect((view.labels + view.keyCaps).allSatisfy { !$0.isAccessibilityElement() })
    // Each row's element covers its label and its caps, in the list's width.
    for (index, row) in rows.enumerated() {
      let frame = row.accessibilityFrameInParentSpace()
      let label = view.convert(view.labels[index].bounds, from: view.labels[index])
      let caps = view.convert(view.keyCaps[index].bounds, from: view.keyCaps[index])
      #expect(frame.contains(label) && frame.contains(caps), "row \(index)")
      #expect(frame.width >= view.listWidth)
    }
  }

  /// The rows' elements follow the rows as the page resizes, also from a
  /// page that had room for the logo alone, whose grid wasn't placed yet:
  /// VoiceOver gets each where it is, not where the last layout began.
  @Test func eachRowsElementFollowsAResize() throws {
    let view = makeView(width: 250, height: 700)
    for size in [CGSize(width: 1000, height: 700), CGSize(width: 1400, height: 900), CGSize(width: 700, height: 500)] {
      view.frame = CGRect(origin: .zero, size: size)
      view.layoutSubtreeIfNeeded()
      let rows = try #require(view.accessibilityChildren() as? [NSAccessibilityElement])
      for (index, row) in rows.enumerated() {
        let frame = row.accessibilityFrameInParentSpace()
        let label = view.convert(view.labels[index].bounds, from: view.labels[index])
        let caps = view.convert(view.keyCaps[index].bounds, from: view.keyCaps[index])
        #expect(frame.contains(label) && frame.contains(caps), "row \(index) at \(size): \(frame)")
      }
    }
  }

  @Test func theLogoIsNoElement() {
    let view = makeView(width: 1000, height: 700)
    #expect(!view.logoView.isAccessibilityElement())
    #expect(view.accessibilityChildren()?.contains { ($0 as? NSView) === view.logoView } == false)
  }

  /// The frame of `piece` in the view.
  func frame(of piece: NSView, in view: NewTabPageView) -> CGRect {
    view.convert(piece.bounds, from: piece)
  }

  @Test func theWholeBlock() {
    let view = makeView(width: 1000, height: 700)
    #expect(view.content == .shortcuts)
    #expect(!view.logoView.isHidden && !view.grid.isHidden)
    #expect(view.listWidth == 280)
    #expect(frame(of: view.grid, in: view).width == 280)
  }

  /// The logo above the list, 28 points apart, centred together in the page:
  /// in 1400 by 900 points, a 280 by 218 block from (560, 341). Each row is
  /// 22 points high, 10 apart, its label at the list's leading edge and its
  /// caps at its trailing edge.
  @Test func theBlockIsCentred() {
    let view = makeView(width: 1400, height: 900)
    #expect(frame(of: view.logoView, in: view) == CGRect(x: 664, y: 341, width: 72, height: 72))
    let grid = frame(of: view.grid, in: view)
    #expect(grid == CGRect(x: 560, y: 441, width: 280, height: 118))
    for (index, label) in view.labels.enumerated() {
      // A label's alignment rectangle is its text's, inside its frame.
      let labelFrame = view.convert(label.alignmentRect(forFrame: label.frame), from: view.grid)
      let caps = frame(of: view.keyCaps[index], in: view)
      let rowTop = 441 + CGFloat(index) * 32
      #expect(labelFrame.minX == 560, "row \(index)")
      #expect(caps.maxX == 840, "row \(index)")
      #expect(caps.height == 22 && caps.minY == rowTop, "row \(index)")
      #expect(abs(labelFrame.midY - (rowTop + 11)) <= 0.5, "row \(index)")
      #expect(labelFrame.maxX + NewTabPageView.gap <= caps.minX, "row \(index)")
    }
  }

  @Test func theLogoAlone() {
    for size in [CGSize(width: 250, height: 700), CGSize(width: 120, height: 120), CGSize(width: 1400, height: 265)] {
      let view = makeView(width: size.width, height: size.height)
      #expect(view.content == .logo)
      #expect(!view.logoView.isHidden)
      #expect(view.grid.isHidden)
      #expect(view.accessibilityChildren()?.isEmpty == true)
      // Centred.
      let logo = frame(of: view.logoView, in: view)
      #expect(logo.size == CGSize(width: 72, height: 72))
      #expect(abs(logo.midX - size.width / 2) <= 0.5 && abs(logo.midY - size.height / 2) <= 0.5, "in \(size)")
    }
  }

  @Test func nothing() {
    let view = makeView(width: 60, height: 700)
    #expect(view.content == .nothing)
    #expect(view.logoView.isHidden)
    #expect(view.grid.isHidden)
  }

  /// A longer language widens the list, so no row is clipped or squeezed:
  /// each label is whole, its caps beside it.
  @Test func eachRowFitsItsListWidth() {
    let long = NewTabPageShortcut(
      label: "Ouvrir le lien dans une vue scindée avec la touche Option", keys: [.option, .click])
    let view = NewTabPageView(shortcuts: NewTabPageShortcut.all + [long])
    view.frame = CGRect(x: 0, y: 0, width: 1400, height: 900)
    view.layoutSubtreeIfNeeded()
    #expect(view.listWidth > 280)
    for (index, label) in view.labels.enumerated() {
      #expect(label.frame.width >= label.intrinsicContentSize.width - 0.5, "row \(index)")
      #expect(
        label.intrinsicContentSize.width + NewTabPageView.gap + view.keyCaps[index].intrinsicContentSize.width
          <= view.listWidth + 0.5, "row \(index)")
    }
  }

  /// Laid out soundly from a page too small for anything to a full window
  /// (adopt-idiomatic-appkit-window D12).
  @Test func laysOutSoundly() {
    expectSoundLayout(
      of: NewTabPageView(),
      sizes: [NSSize(width: 60, height: 60), NSSize(width: 120, height: 120), NSSize(width: 1920, height: 1200)])
  }

  /// The page beneath shows through: an opaque view over a page's view stops
  /// docked DevTools from painting.
  @Test func letsThePageShowThrough() {
    #expect(!NewTabPageView().isOpaque)
  }
}

/// Where the card puts the view (D2).
@MainActor
struct NewTabPageCardTests {
  let card = PageCardView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
  let page = NSView()
  let newTabPage = NewTabPageView()

  func index(of view: NSView?) -> Int {
    card.activeContainer.subviews.firstIndex { $0 === view } ?? -1
  }

  /// A tab with one infobar, 40 pt high, crashed or not.
  func tab(isCrashed: Bool = false) -> FakeTab {
    FakeTab(id: 1, title: "Tab", isCrashed: isCrashed, infobars: [FakeInfobar(id: 1, message: "Bar")])
  }

  @Test func aboveThePageBelowTheInfobarsAndTheCrashedView() {
    card.show(page: page)
    card.newTabPageView = newTabPage
    card.showOverlays(of: tab(isCrashed: true), actions: nil)
    card.layoutSubtreeIfNeeded()
    #expect(index(of: page) >= 0)
    #expect(index(of: page) < index(of: newTabPage))
    #expect(index(of: newTabPage) < index(of: card.infobarView))
    #expect(index(of: card.infobarView) < index(of: card.crashedView))
  }

  @Test func aboveAPageThatArrivesLater() {
    card.newTabPageView = newTabPage
    card.show(page: page)
    #expect(index(of: page) < index(of: newTabPage))
  }

  @Test func thePagesFrame() {
    card.show(page: page)
    card.newTabPageView = newTabPage
    card.layoutSubtreeIfNeeded()
    #expect(newTabPage.frame == CGRect(x: 0, y: 0, width: 800, height: 600))
    #expect(newTabPage.frame == page.frame)
    card.showOverlays(of: tab(), actions: nil)
    card.layoutSubtreeIfNeeded()
    #expect(newTabPage.frame == CGRect(x: 0, y: 40, width: 800, height: 560))
    #expect(newTabPage.frame == page.frame)
  }

  @Test func thePagesPartWithDevToolsDocked() {
    card.show(page: page)
    card.newTabPageView = newTabPage
    let devTools = NSView()
    card.show(
      devTools: devTools,
      layout: DevToolsLayout(dockSide: .right, pageBounds: CGRect(x: 0, y: 0, width: 500, height: 600), hidesPage: false))
    card.layoutSubtreeIfNeeded()
    #expect(newTabPage.frame == CGRect(x: 0, y: 0, width: 500, height: 600))
    #expect(newTabPage.frame == page.frame)
    #expect(index(of: devTools) < index(of: page))
    #expect(index(of: page) < index(of: newTabPage))
    #expect(!newTabPage.isHidden)
  }

  @Test func goesAway() {
    card.show(page: page)
    card.newTabPageView = newTabPage
    card.newTabPageView = nil
    #expect(newTabPage.superview == nil)
    #expect(page.superview === card.activeContainer)
  }
}

/// The window sets the view for each card from its tab (D3).
@MainActor
struct NewTabPageWindowTests {
  func makeWindow(profileKind: ProfileKind = .regular) -> (FakeBrowser, BrowserWindowController) {
    let browser = FakeBrowser(profileKind: profileKind)
    let defaults = UserDefaults(suiteName: "ClairUITests.NewTabPage.\(UUID().uuidString)")!
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults))
    browser.clairWindow = controller
    return (browser, controller)
  }

  /// Waits for `condition`, for up to about 2 s: the window applies the
  /// model's changes in a task.
  func settle(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func aNewTabShowsIt() async {
    let (browser, controller) = makeWindow()
    browser.addTab(title: "New Tab", url: "chrome://newtab/")
    let card = controller.pageArea.card
    await settle { card.newTabPageView != nil }
    #expect(card.newTabPageView is NewTabPageView)
    #expect(card.newTabPageView?.superview === card.activeContainer)
  }

  @Test func goesWithTheAddressAndComesBack() async {
    let (browser, controller) = makeWindow()
    let tab = browser.addTab(title: "New Tab", url: "chrome://newtab/")
    let card = controller.pageArea.card
    await settle { card.newTabPageView != nil }
    #expect(card.newTabPageView != nil)
    browser.change(tab.with(title: "Example", url: "https://example.com/"))
    await settle { card.newTabPageView == nil }
    #expect(card.newTabPageView == nil)
    browser.change(tab.with(title: "New Tab", url: "chrome://newtab/"))
    await settle { card.newTabPageView != nil }
    #expect(card.newTabPageView != nil)
  }

  @Test func eachPaneFollowsItsOwnTab() async {
    let (browser, controller) = makeWindow()
    let news = browser.addTab(title: "News", url: "https://news.example/")
    let newTab = browser.addTab(title: "New Tab", url: "chrome://newtab/")
    browser.split(tab: news.tabID, with: newTab.tabID, side: .trailing)
    let root = controller.pageArea
    await settle { root.secondCard.newTabPageView != nil }
    #expect(root.card.pageView === browser.pageView(for: news.tabID))
    #expect(root.card.newTabPageView == nil)
    #expect(root.secondCard.newTabPageView != nil)
  }

  @Test func notInAnIncognitoWindow() async {
    let (browser, controller) = makeWindow(profileKind: .incognito)
    browser.addTab(title: "New Tab", url: "chrome://newtab/")
    let card = controller.pageArea.card
    await settle { card.pageView != nil }
    try? await Task.sleep(for: .milliseconds(100))
    #expect(card.newTabPageView == nil)
  }
}
