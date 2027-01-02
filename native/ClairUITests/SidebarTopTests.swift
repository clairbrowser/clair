// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The top of the sidebar in a window, with the window's model, laid out by
/// constraints as the sidebar's column lays it out: the top row around the
/// window controls' guide, the URL field and the pinned extensions
/// (`browser-window`, "Top row follows the window controls"; `sidebar`,
/// "Navigation controls").
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct SidebarTopTests {
  private static var windows: [NSWindow] = []
  /// Two places the system might draw the window controls, as their centre
  /// line and the zoom button's trailing edge: macOS 27's, and lower and
  /// wider ones.
  nonisolated static let places: [(CGFloat, CGFloat)] = [(24, 74), (30, 100)]
  static var controls: [WindowControlsMetrics] { places.map { WindowControlsMetrics(centreY: $0.0, trailingX: $0.1) } }

  private let host = FakeHost()
  private let browser: FakeBrowser
  private let tab: FakeTab
  private let controller: BrowserWindowController
  private let toolbar: ToolbarPreference
  private let window: NSWindow
  private let top: SidebarTopView
  private let width: NSLayoutConstraint

  init() {
    let defaults = UserDefaults(suiteName: "SidebarTopTests")!
    defaults.removePersistentDomain(forName: "SidebarTopTests")
    browser = FakeBrowser(host: host)
    toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = false
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, developerMode: .fake(defaults),
      preferences: SidebarPreferences(defaults: defaults), peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults),
      toolbarPreference: toolbar)
    browser.clairWindow = controller
    // The window's own sidebar reads where its buttons are, and would set the
    // model's controls over the tests' places: hidden buttons say nothing.
    browser.window.standardWindowButton(.closeButton)?.isHidden = true
    tab = browser.addTab(title: "Page", url: "https://example.com/path")
    top = SidebarTopView(model: controller.model, actions: controller)
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: top)
    // As the sidebar's column places it: at its top, as wide as the sidebar,
    // as tall as what it holds.
    width = top.widthAnchor.constraint(equalToConstant: SidebarState.defaultWidth)
    NSLayoutConstraint.activate([
      top.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      top.topAnchor.constraint(equalTo: content.topAnchor), width,
    ])
    Self.windows.append(window)
    settle()
  }

  private var model: BrowserWindowModel { controller.model }

  /// Turns for the model's effects, then layout passes, with nothing telling
  /// the views what changed.
  private func settle() {
    for _ in 0..<2 {
      runLoopTurn()
      window.layoutIfNeeded()
    }
  }

  private func resize(to width: CGFloat) {
    self.width.constant = width
    settle()
  }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: top)
  }

  private func shows(_ identifier: String) -> Bool {
    view(identifier).map { !$0.isHiddenOrHasHiddenAncestor } ?? false
  }

  /// Where `identifier`'s view is, from the sidebar's top-leading corner.
  private func frame(_ identifier: String) throws -> NSRect {
    let view = try #require(self.view(identifier), "\(identifier) isn't in the top")
    return view.convert(view.bounds, to: top)
  }

  // MARK: The top row and the window controls

  /// "Wherever the window controls are": the buttons are centred on the
  /// controls' centre line, and hide-sidebar starts after the zoom button,
  /// clear of it, by the gap.
  @Test(arguments: places)
  func theRowIsCentredOnTheWindowControlsAndStartsAfterThem(_ place: (CGFloat, CGFloat)) throws {
    let controls = WindowControlsMetrics(centreY: place.0, trailingX: place.1)
    model.windowControls = controls
    resize(to: 300)
    let hide = try frame("clair.hideSidebar")
    #expect(hide.minX == controls.trailingX + WindowControlsMetrics.topRowGap)
    for identifier in ["clair.hideSidebar", "clair.back", "clair.forward", "clair.reload"] {
      #expect(shows(identifier), "\(identifier)")
      #expect(nearly(try frame(identifier).midY, controls.centreY, in: top), "\(identifier)")
    }
    // Back, forward and reload at the trailing edge, in that order.
    let back = try frame("clair.back"), forward = try frame("clair.forward"), reload = try frame("clair.reload")
    #expect(back.maxX + TopRowView.gap == forward.minX && forward.maxX + TopRowView.gap == reload.minX)
    #expect(reload.maxX == 300 - TopRowView.trailing)
    #expect(!shows("clair.topRowMenu"))
  }

  /// "Narrowest sidebar": the compact row's back button starts after the
  /// zoom button.
  @Test(arguments: places)
  func theNarrowestSidebarsCompactRowStartsAfterTheZoomButton(_ place: (CGFloat, CGFloat)) throws {
    let controls = WindowControlsMetrics(centreY: place.0, trailingX: place.1)
    model.windowControls = controls
    resize(to: controls.narrowestSidebar)
    #expect(top.topRow.kind == .compact)
    #expect(shows("clair.back") && shows("clair.forward") && shows("clair.topRowMenu"))
    #expect(!shows("clair.hideSidebar") && !shows("clair.reload"))
    let back = try frame("clair.back")
    #expect(back.minX >= controls.trailingX)
    #expect(nearly(back.midY, controls.centreY, in: top))
    #expect(try frame("clair.topRowMenu").maxX == controls.narrowestSidebar - TopRowView.trailing)
  }

  /// "Narrow sidebar": narrowed a point at a time, the row is full while
  /// hide-sidebar, back, forward and reload fit after the window controls,
  /// none of them over another or closer than 4 pt to the zoom button, and
  /// compact once they don't; widened again, the full row comes back.
  @Test(arguments: [places[0]])
  func theRowTurnsCompactWhenTheFullRowNoLongerFits(_ place: (CGFloat, CGFloat)) throws {
    let controls = WindowControlsMetrics(centreY: place.0, trailingX: place.1)
    model.windowControls = controls
    var widths = Array(stride(from: CGFloat(320), through: controls.narrowestSidebar, by: -1))
    widths += widths.reversed()
    var kinds: [TopRowView.Kind] = []
    for width in widths {
      resize(to: width)
      kinds.append(top.topRow.kind)
      // What the full row would need: its buttons' sizes from the trailing
      // edge, and the least gap after the zoom button.
      let full = 4 * Metrics.IconButton.regular + 3 * TopRowView.gap + TopRowView.trailing
      let fits = width - full >= controls.trailingX + WindowControlsMetrics.topRowGap - TopRowView.tightening
      #expect(top.topRow.kind == (fits ? .full : .compact), "at \(width)")
      if top.topRow.kind == .full {
        let hide = try frame("clair.hideSidebar"), back = try frame("clair.back")
        #expect(hide.minX >= controls.trailingX + WindowControlsMetrics.topRowGap - TopRowView.tightening)
        #expect(hide.maxX + TopRowView.gap <= back.minX, "at \(width)")
      } else {
        #expect(shows("clair.topRowMenu") && !shows("clair.hideSidebar"), "at \(width)")
      }
    }
    // It turned compact once, and full again once.
    let changes = zip(kinds, kinds.dropFirst()).filter { $0 != $1 }.count
    #expect(changes == 2)
  }

  /// "Toolbar shown": the row holds the window controls' room and no
  /// buttons, and goes back to its buttons when the toolbar goes.
  @Test func theToolbarTakesTheRowsButtons() throws {
    resize(to: 300)
    controller.setToolbarShown(true)
    settle()
    #expect(top.topRow.kind == .stripped)
    for identifier in ["clair.hideSidebar", "clair.back", "clair.forward", "clair.reload", "clair.topRowMenu"] {
      #expect(!shows(identifier), "\(identifier)")
    }
    // The room the window controls need, and Arc's height below the toolbar,
    // on the window's pixels.
    let controls = model.windowControls
    #expect(nearly(top.topRow.frame.height, max(TopRowView.strippedHeight, controls.centreY + 11.5), in: top))
    #expect(!shows("clair.urlField"))
    controller.setToolbarShown(false)
    settle()
    #expect(top.topRow.kind == .full && shows("clair.hideSidebar") && shows("clair.urlField"))
  }

  /// "Between tabs" and "The revealed sidebar beside developer mode pages":
  /// with the toolbar on, a developer mode page brings the row's buttons while
  /// the sidebar is shown, compact in a narrow one, at the height the row has
  /// without them; not in a sidebar that's hidden, nor in a split. The part of
  /// a button past the row's end takes its press too.
  @Test(arguments: [164, 300] as [CGFloat])
  func aDeveloperPageBringsTheRowsButtons(width: CGFloat) throws {
    resize(to: width)
    controller.setToolbarShown(true)
    settle()
    let height = top.frame.height
    #expect(top.topRow.kind == .stripped)
    browser.change(tab.with(url: "http://localhost:3000/", canGoBack: true))
    settle()
    #expect(top.topRow.kind == (width == 164 ? .compact : .full))
    #expect(shows("clair.back") && shows("clair.forward") && !shows("clair.urlField"))
    #expect(shows(width == 164 ? "clair.topRowMenu" : "clair.hideSidebar"))
    #expect(top.frame.height == height)
    let back = try frame("clair.back")
    #expect(nearly(back.midY, model.windowControls.centreY, in: top))
    #expect(back.minX >= model.windowControls.trailingX)
    if width == 300 {
      #expect(back.maxY > height)
      let past = NSPoint(x: back.midX, y: height + 1)
      #expect(top.topRow.buttonPastEnd(at: past, in: top) === view("clair.back"))
      #expect(top.topRow.buttonPastEnd(at: NSPoint(x: 20, y: height + 1), in: top) == nil)
    }
    model.sidebar.isHidden = true
    settle()
    #expect(top.topRow.kind == .stripped && top.frame.height == height)
    model.sidebar.isHidden = false
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    browser.split(tab: tab.tabID, with: other.tabID, side: .trailing)
    settle()
    #expect(top.topRow.kind == .stripped)
  }

  /// The row follows the model with nothing telling it: the window
  /// controls' place, the toolbar, and back's state.
  @Test func theRowFollowsTheModel() throws {
    resize(to: 300)
    model.windowControls = Self.controls[1]
    settle()
    #expect(try frame("clair.hideSidebar").minX == Self.controls[1].trailingX + WindowControlsMetrics.topRowGap)
    #expect(nearly(try frame("clair.back").midY, Self.controls[1].centreY, in: top))
    let back = try #require(view("clair.back") as? IconButton)
    browser.change(tab.with(canGoBack: true))
    settle()
    #expect(back.isEnabled)
    browser.change(tab.with(canGoBack: false))
    settle()
    #expect(!back.isEnabled)
  }

  // MARK: The URL field

  /// The field shows the page's host, follows a change of it, and its
  /// buttons show under the pointer, after the text and before the edge.
  @Test func theFieldFollowsThePageAndShowsItsButtonsOnHover() throws {
    resize(to: 300)
    let text = try #require(view("clair.urlField"))
    #expect(text.accessibilityLabel() == "example.com")
    browser.change(tab.with(url: "https://other.example/"))
    settle()
    #expect(text.accessibilityLabel() == "other.example")
    #expect(!shows("clair.copyURL") && !shows("clair.siteControls"))
    model.isWindowKey = true
    top.isSidebarHovered = true
    settle()
    #expect(shows("clair.copyURL") && shows("clair.siteControls"))
    let field = try #require(text.superview?.superview)
    let fieldFrame = field.convert(field.bounds, to: top)
    let copy = try frame("clair.copyURL"), site = try frame("clair.siteControls")
    #expect(copy.maxX == site.minX)
    #expect(site.maxX == fieldFrame.maxX - URLFieldView.trailingWithButtons)
    #expect(try frame("clair.urlField").maxX == copy.minX)
    top.isSidebarHovered = false
    // The fade ends at once in a window out of sight.
    settle()
    #expect(!shows("clair.copyURL"))
    #expect(try frame("clair.urlField").maxX == fieldFrame.maxX - URLFieldView.trailing)
  }

  /// The field looks pressed while letting go would open the command bar.
  @Test func theFieldLooksPressedUntilTheMouseLeavesIt() throws {
    resize(to: 300)
    let text = try #require(view("clair.urlField"))
    let field = try #require(text.superview?.superview as? URLFieldView)
    func mouse(_ type: NSEvent.EventType, dy: CGFloat = 0) throws -> NSEvent {
      let point = text.convert(NSPoint(x: text.bounds.midX, y: text.bounds.midY + dy), to: nil)
      return try #require(
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
          eventNumber: 0, clickCount: 1, pressure: 1))
    }
    field.mouseDown(with: try mouse(.leftMouseDown))
    #expect(field.isPressed && text.alphaValue == IconButton.pressedOpacity)
    field.mouseDragged(with: try mouse(.leftMouseDragged, dy: 100))
    #expect(!field.isPressed && text.alphaValue == 1)
    field.mouseDragged(with: try mouse(.leftMouseDragged))
    #expect(field.isPressed)
    field.mouseUp(with: try mouse(.leftMouseUp))
    #expect(!field.isPressed)
  }

  /// The buttons fade out where they are: the trailing room they leave once
  /// they're gone came at the fade's start, and moved them to the left.
  @Test func theButtonsStayInPlaceAsTheyFadeOut() throws {
    resize(to: 300)
    let field = try #require(view("clair.urlField")?.superview?.superview as? URLFieldView)
    field.reducesMotion = { false }
    window.showOffScreen()
    defer { window.orderOut(nil) }
    model.isWindowKey = true
    top.isSidebarHovered = true
    settle()
    let copy = try frame("clair.copyURL"), site = try frame("clair.siteControls")
    top.isSidebarHovered = false
    let deadline = Date.now + 2
    var fading = 0
    while shows("clair.copyURL") || shows("clair.siteControls"), Date.now < deadline {
      if shows("clair.copyURL") { #expect(try frame("clair.copyURL") == copy) }
      if shows("clair.siteControls") { #expect(try frame("clair.siteControls") == site) }
      fading += 1
      settle()
    }
    #expect(fading > 0, "The buttons went without a fade")
    #expect(!shows("clair.copyURL") && !shows("clair.siteControls"))
    settle()
    let fieldFrame = field.convert(field.bounds, to: top)
    #expect(try frame("clair.urlField").maxX == fieldFrame.maxX - URLFieldView.trailing)
  }

  /// "Revealed sidebar": the buttons show for as long as a hidden sidebar is
  /// out, wherever the pointer is.
  @Test func theButtonsShowWhileAHiddenSidebarIsOut() {
    resize(to: 300)
    model.sidebar.isHidden = true
    settle()
    #expect(!shows("clair.copyURL") && !shows("clair.siteControls"))
    model.sidebar.isRevealed = true
    settle()
    #expect(shows("clair.copyURL") && shows("clair.siteControls"))
    model.sidebar.isRevealed = false
    settle()
    #expect(!shows("clair.copyURL") && !shows("clair.siteControls"))
  }

  /// A text fades out only where it's longer than its room, and a room
  /// shorter than the fade is all fade.
  @Test func aTextLongerThanItsRoomFadesOut() {
    #expect(URLFieldView.fadeOut(textWidth: 100, room: 100) == nil)
    #expect(URLFieldView.fadeOut(textWidth: 101, room: 100) == 82...98)
    #expect(URLFieldView.fadeOut(textWidth: 101, room: 10) == 0...8)
    #expect(URLFieldView.fadeOut(textWidth: 101, room: 1) == 0...0)
  }

  /// The text slides as the placeholder takes an address's place, and goes at
  /// once with Reduce Motion on. Another page's address doesn't slide.
  @Test(arguments: [false, true])
  func theTextSlidesAsTheMagnifierComes(reducesMotion: Bool) throws {
    resize(to: 300)
    let field = try #require(view("clair.urlField")?.superview?.superview as? URLFieldView)
    field.reducesMotion = { reducesMotion }
    window.showOffScreen()
    defer { window.orderOut(nil) }
    field.holdAnimations()
    let label = try #require(view("clair.urlField")?.subviews.first?.layer)
    browser.change(tab.with(url: "https://other.example/"))
    settle()
    #expect(label.animation(forKey: URLFieldView.slideKey) == nil)
    browser.change(tab.with(url: "chrome://newtab/"))
    settle()
    let slide = label.animation(forKey: URLFieldView.slideKey) as? CABasicAnimation
    #expect(slide?.fromValue as? CGFloat == (reducesMotion ? nil : -21))
  }

  /// A page sharing the screen shows its indicator between the text and
  /// the buttons; the window finds it where it is.
  @Test func theScreenSharingIndicatorShowsAndIsAControl() throws {
    resize(to: 300)
    browser.change(tab.with(indicators: .screenCapture))
    settle()
    let text = try frame("clair.urlField")
    let field = try #require(view("clair.urlField")?.superview?.superview as? URLFieldView)
    let frames = field.controlFrames()
    let screen = try #require(frames[.indicator(TabIndicators.screenCapture.rawValue)])
    #expect(field.convert(screen, to: top).minX == text.maxX)
    // With an indicator, the buttons' trailing room.
    #expect(screen.maxX == field.bounds.maxX - URLFieldView.trailingWithButtons)
    browser.change(tab.with(indicators: []))
    settle()
    #expect(field.controlFrames().count == 1)
  }

  /// The camera, the microphone and location show no indicator in the URL
  /// field (the tab's row shows the recording dot instead).
  @Test func theCameraMicrophoneAndLocationShowNoIndicator() throws {
    resize(to: 300)
    let field = try #require(view("clair.urlField")?.superview?.superview as? URLFieldView)
    browser.change(tab.with(indicators: [.camera, .microphone, .location]))
    settle()
    #expect(field.controlFrames().count == 1)
    #expect(!field.controlFrames().keys.contains { if case .indicator = $0 { true } else { false } })
  }

  // MARK: The pinned extensions

  private func pin(_ count: Int) {
    controller.extensionActionsDidChange(
      (0..<count).map { FakeExtensionAction(id: "ext\($0)", name: "Extension \($0)") })
    settle()
  }

  private var tiles: [NSView] {
    func find(in view: NSView) -> [NSView] {
      (view.accessibilityIdentifier() == "clair.extensionAction" ? [view] : []) + view.subviews.flatMap(find)
    }
    return find(in: top).filter { !$0.isHiddenOrHasHiddenAncestor }
  }

  /// The tiles wrap to the sidebar's width as `PinnedExtensionsGrid` says,
  /// each as wide as the others, filling the row between the insets, and
  /// follow the model with nothing telling them.
  @Test(arguments: [1, 5, 11])
  func theTilesWrapToTheWidth(count: Int) throws {
    resize(to: 228)
    pin(count)
    let frames = tiles.map { $0.convert($0.bounds, to: top) }
    #expect(frames.count == count)
    let grid = PinnedExtensionsGrid(count: count, width: 228 - 2 * SidebarTopView.inset)
    #expect(Set(frames.map(\.minY)).count == grid.rows)
    #expect(frames.prefix(grid.columns).last?.maxX == 228 - SidebarTopView.inset)
    #expect(frames.first?.minX == SidebarTopView.inset)
    for frame in frames {
      #expect(nearly(frame.width, grid.tileWidth, in: top))
      #expect(frame.height == PinnedExtensionsGrid.tileHeight)
    }
    // The window finds each where it is.
    let anchors = top.controlFrames()
    for (index, frame) in frames.enumerated() {
      #expect(anchors[.extensionAction("ext\(index)")] == frame)
    }
    pin(0)
    #expect(tiles.isEmpty)
  }

  /// Every extension tile in the sidebar's top, hidden or not.
  private var allTiles: [PinnedExtensionTile] {
    func find(in view: NSView) -> [PinnedExtensionTile] {
      [view as? PinnedExtensionTile].compactMap(\.self) + view.subviews.flatMap(find)
    }
    return find(in: top)
  }

  /// "Extension actions": showing the toolbar takes the tiles out of the
  /// sidebar, and hiding it again brings each back once, where it was.
  @Test func theTilesShowOnceAfterTheToolbarShowsAndHides() throws {
    resize(to: 228)
    pin(3)
    let frames = tiles.map { $0.convert($0.bounds, to: top) }
    #expect(frames.count == 3)
    for _ in 0..<2 {
      toolbar.isOn = true
      settle()
      #expect(tiles.isEmpty)
      toolbar.isOn = false
      settle()
      #expect(allTiles.map(\.extensionID) == ["ext0", "ext1", "ext2"])
      #expect(tiles.map { $0.convert($0.bounds, to: top) } == frames)
    }
  }

  /// An unpinned extension's tile leaves the sidebar, and the others take
  /// its room.
  @Test func anUnpinnedExtensionsTileLeaves() throws {
    resize(to: 228)
    pin(3)
    pin(2)
    #expect(allTiles.map(\.extensionID) == ["ext0", "ext1"])
    #expect(tiles.map { $0.convert($0.bounds, to: top) }.last?.maxX == 228 - SidebarTopView.inset)
  }

  /// A resize within one column count builds no rows; crossing a count
  /// builds them once.
  @Test func theRowsAreBuiltOnlyWhenTheCountOrTheTilesChange() throws {
    let view = PinnedExtensionsView()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: view)
    // 176 pt holds four columns of ten tiles, 177 five.
    let width = view.widthAnchor.constraint(equalToConstant: 170)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      view.topAnchor.constraint(equalTo: content.topAnchor), width,
    ])
    view.show((0..<10).map { FakeExtensionAction(id: "ext\($0)", name: "\($0)") })
    content.layoutSubtreeIfNeeded()
    let built = view.builds
    for points in [172, 174, 176] as [CGFloat] {
      width.constant = points
      content.layoutSubtreeIfNeeded()
    }
    #expect(view.builds == built)
    width.constant = 177
    content.layoutSubtreeIfNeeded()
    #expect(view.builds == built + 1)
    #expect(Set(view.tiles.map(\.frame.minY)).count == 2)
    // The same actions again build nothing.
    view.show((0..<10).map { FakeExtensionAction(id: "ext\($0)", name: "\($0)") })
    content.layoutSubtreeIfNeeded()
    #expect(view.builds == built + 1)
  }

  // MARK: The incognito badge

  /// An incognito window's Clear (`pinned-tabs`, "Incognito") shows beside
  /// the badge while the pointer is over the sidebar and the window lists a
  /// tab, clears on a press, and goes when the last tab does, with nothing
  /// telling it.
  @Test func theIncognitoBadgesClearFollowsTheHoverAndTheTabs() throws {
    let defaults = UserDefaults(suiteName: "SidebarTopTests.incognito")!
    defaults.removePersistentDomain(forName: "SidebarTopTests.incognito")
    let browser = FakeBrowser(host: FakeHost(), profileKind: .incognito)
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), pinsPreferences: PinsPreferences(defaults: defaults))
    browser.clairWindow = controller
    let first = browser.addTab(title: "A")
    browser.addTab(title: "B")
    let top = SidebarTopView(model: controller.model, actions: controller)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: top)
    NSLayoutConstraint.activate([
      top.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      top.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      top.topAnchor.constraint(equalTo: content.topAnchor),
    ])
    func settle() {
      for _ in 0..<2 {
        runLoopTurn()
        window.layoutIfNeeded()
      }
    }
    func clear() throws -> ClearButtonView {
      func find(in view: NSView) -> ClearButtonView? {
        (view as? ClearButtonView) ?? view.subviews.lazy.compactMap(find).first
      }
      return try #require(find(in: top))
    }
    settle()
    #expect(try clear().isHidden && !clear().isAccessibilityElement())
    top.isSidebarHovered = true
    settle()
    #expect(try !clear().isHidden && clear().isAccessibilityElement())
    // At the row's trailing end, as far in as the badge is at its start.
    let frame = try clear().convert(clear().bounds, to: top)
    #expect(frame.maxX == 228 - IncognitoBadgeView.leading && frame.height == ClearButtonView.badgeHeight)
    browser.activate(tab: first.tabID)
    #expect(try clear().accessibilityPerformPress())
    #expect(browser.commands.contains("clearToday"))
    #expect(browser.tabs.map(\.tabID) == [first.tabID])
    // The last tab goes: no Clear, though the pointer is still there.
    browser.closeTabNow(first.tabID)
    settle()
    #expect(try !clear().isAccessibilityElement())
  }

  /// The badge lays out soundly at the sidebar's limits, with Clear beside
  /// it, and in a row too narrow for its text, the text is cut short inside
  /// its capsule rather than reaching past it.
  @Test func theIncognitoBadgeTruncatesInsideItsCapsule() throws {
    let badge = IncognitoBadgeView()
    badge.setShowsClear(true, animated: false)
    expectSoundLayout(of: badge, sizes: [NSSize(width: 164, height: 37), NSSize(width: 500, height: 37)])
    expectSoundLayout(of: badge, sizes: [NSSize(width: 90, height: 37)])
    // Laid out again where the test can read it.
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 90, height: 37), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 90, height: 37))
    window.contentView = content
    content.addSubview(constrained: badge)
    NSLayoutConstraint.activate([
      badge.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      badge.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      badge.topAnchor.constraint(equalTo: content.topAnchor),
    ])
    content.layoutSubtreeIfNeeded()
    func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    let label = try #require(views(in: badge).compactMap { $0 as? NSTextField }.first)
    let element = try #require(label.superview)
    #expect(label.frame.width < label.intrinsicContentSize.width)
    #expect(label.lineBreakMode == .byTruncatingTail)
    // A label's frame reaches past its text; its alignment rectangle is the
    // text's room.
    #expect(
      label.alignmentRect(forFrame: label.frame).maxX
        <= element.bounds.maxX - IncognitoBadgeView.trailing + onePixel(of: badge))
    #expect(element.convert(element.bounds, to: badge).maxX <= 90 - IncognitoBadgeView.leading + onePixel(of: badge))
  }
}
