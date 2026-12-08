// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Where the Space switcher's strip goes between the footer's buttons, as
/// SwiftUI's stack put it on `main` (migrate-sidebar-to-appkit D21). The room
/// is between the downloads button and the plus button: 40 pt in from each
/// side of the sidebar.
struct SpaceSwitcherLayoutTests {
  /// The strip's x and width, as measured on `main` for that many Spaces in a
  /// sidebar that wide.
  @Test(arguments: [
    // In the middle, with its items at 36 pt.
    (2, 228.0, 79.0, 70.0), (3, 228.0, 62.0, 104.0), (2, 180.0, 55.0, 70.0),
    // Narrower items, 2 pt clear of each button.
    (3, 180.0, 42.0, 96.0), (6, 228.0, 42.0, 144.0), (9, 228.0, 42.0, 144.0),
    // At 14 pt, too long for the room: the plus button moves out.
    (9, 180.0, 42.0, 110.0),
  ])
  func theStrip(spaces: Int, width: CGFloat, x: CGFloat, stripWidth: CGFloat) {
    let room = CGRect(x: 40, y: 0, width: width - 80, height: Metrics.Footer.height)
    let strip = SpaceSwitcherView.frame(items: spaces, dot: false, in: room)
    #expect(strip.minX == x)
    #expect(strip.width == stripWidth)
    #expect(strip.minY == 8)
    #expect(strip.height == SpaceSwitcherView.itemHeight)
  }

  /// The New Space form's dot is 36 pt however narrow the items are.
  @Test func theNewSpaceDotKeepsItsWidth() {
    let room = CGRect(x: 40, y: 0, width: 148, height: Metrics.Footer.height)
    #expect(SpaceSwitcherView.width(items: 1, dot: true, in: 144) == 70)
    let least: CGFloat = 9 * 14 + 36 - 9 * 2
    #expect(SpaceSwitcherView.width(items: 9, dot: true, in: 100) == least)
    #expect(SpaceSwitcherView.frame(items: 1, dot: true, in: room).minX == 79)
  }
}

/// The footer's views in a window, with the window's model.
@MainActor
@Suite(.serialized)
struct SidebarFooterTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SidebarFooterTests")
  private let window: NSWindow
  private let footer: SidebarFooterView

  init() {
    footer = SidebarFooterView(model: w.model, actions: w.controller)
    footer.frame = NSRect(x: 0, y: 0, width: 228, height: Metrics.Footer.height)
    window = NSWindow(contentRect: footer.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(footer)
    Self.windows.append(window)
    settle()
  }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    footer.layoutSubtreeIfNeeded()
  }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: footer)
  }

  @Test func oneSpaceHasNoSwitcher() {
    #expect(view("clair.spaceSwitcher")?.isHidden ?? true)
    #expect(view("clair.downloads")?.frame == NSRect(x: 8, y: 9, width: 32, height: 32))
    #expect(view("clair.footerNew")?.frame == NSRect(x: 188, y: 9, width: 32, height: 32))
  }

  @Test func eachSpaceHasAnItem() throws {
    w.host.addSpaces("Work")
    settle()
    let switcher = try #require(view("clair.spaceSwitcher"))
    #expect(!switcher.isHidden)
    #expect(switcher.frame == NSRect(x: 79, y: 8, width: 70, height: 34))
    let first = try #require(view("clair.space.1"))
    let second = try #require(view("clair.space.2"))
    #expect(first.frame == NSRect(x: 0, y: 0, width: 36, height: 34))
    #expect(second.frame == NSRect(x: 34, y: 0, width: 36, height: 34))
    #expect(first.isAccessibilitySelected())
    #expect(!second.isAccessibilitySelected())
    #expect(second.accessibilityLabel() == "Work")
  }

  @Test func theDownloadsButtonReadsItsProgressAndTheUnseenDownloads() throws {
    let button = try #require(view("clair.downloads"))
    #expect(button.accessibilityValue() as? String == "")
    w.browser.setDownloads(
      [FakeDownload(id: "a", fileName: "a.txt", received: 50, total: 100)],
      progress: DownloadProgress(count: 1, isIndeterminate: false, fraction: 0.5))
    settle()
    #expect(button.accessibilityValue() as? String == 0.5.formatted(.percent))
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: .complete, received: 100, total: 100)])
    settle()
    #expect(button.accessibilityValue() as? String == "New")
  }

  @Test func theDownloadsButtonOpensTheList() throws {
    let button = try #require(view("clair.downloads") as? IconButtonView)
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    button.onClick()
    settle()
    #expect(w.model.isDownloadsListOpen)
    #expect(footer.popover?.isShown == true)
    // A click while it's open goes to the popover, which closes.
    #expect(button.ignoresClicks)
    // Closed without its animation, which never ends on a CI runner whose screen
    // doesn't draw, so `popoverDidClose` comes at once.
    footer.popover?.animates = false
    footer.popover?.performClose(nil)
    settle()
    #expect(!w.model.isDownloadsListOpen)
    #expect(footer.popover == nil)
    #expect(!button.ignoresClicks)
  }

  @Test func theLineShowsWhileTheListScrolls() {
    let line = footer.layer?.sublayers?.first
    #expect(line?.isHidden ?? false)
    w.model.tabListOverflows = true
    settle()
    #expect(line?.isHidden == false)
  }
}

/// The update banner's view (add-update-banners D4).
@MainActor
@Suite(.serialized)
struct UpdateBannerViewTests {
  private let banner = UpdateBannerView(actions: nil)
  /// The banner's superview, flipped as the sidebar is, whose coordinates
  /// `hitTest` takes.
  private let sidebar = Flipped()

  init() {
    sidebar.frame = NSRect(x: 0, y: 0, width: 228, height: UpdateBannerView.height)
    banner.frame = sidebar.bounds
    sidebar.addSubview(banner)
    banner.layoutSubtreeIfNeeded()
  }

  private final class Flipped: NSView {
    override var isFlipped: Bool { true }
  }

  private func identifiers() -> [String] {
    banner.subviews.map { $0.accessibilityIdentifier() }
  }

  @Test func eachBannerHasItsCard() {
    banner.show(.waiting(version: "1.2.3"))
    #expect(identifiers() == ["clair.updateBanner"])
    banner.show(.complete(version: "1.2.3"))
    #expect(identifiers() == ["clair.updateComplete"])
    banner.show(.none)
    #expect(identifiers().isEmpty)
  }

  /// The card sits on the slot's pill, 8 pt in from each side and above the
  /// bottom, and the room above it is the list's.
  @Test func onlyTheCardTakesClicks() throws {
    banner.show(.waiting(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    let pill = CGPoint(x: 114, y: UpdateBannerView.height - 8 - 12)
    #expect(banner.hitTest(pill) != nil)
    #expect(banner.hitTest(CGPoint(x: 114, y: 10)) == nil)
    #expect(banner.hitTest(CGPoint(x: 114, y: UpdateBannerView.height - 4)) == nil)
    #expect(banner.hitTest(CGPoint(x: 4, y: UpdateBannerView.height - 8 - 12)) == nil)
  }

  /// A banner laid out before it has a width, as SwiftUI may, lays its cards
  /// out without room for their text.
  @Test func aBannerWithoutAWidthLaysOut() {
    banner.frame.size.width = 0
    banner.show(.waiting(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    #expect(banner.subviews.first?.frame.width == 0)
    banner.show(.complete(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    #expect(identifiers() == ["clair.updateComplete"])
    #expect(banner.subviews.first?.frame.width == 0)
    // No view in the card gets a negative width either.
    func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    #expect(views(banner).allSatisfy { $0.frame.width >= 0 })
  }

  @Test func theCompleteCardHasWhatsNewOnlyForAReleasedVersion() throws {
    banner.show(.complete(version: "1.2.3"))
    let card = try #require(banner.subviews.first)
    #expect(card.frame.height == 59)
    banner.show(.complete(version: "dev"))
    banner.layoutSubtreeIfNeeded()
    #expect(card.frame.height == 24)
  }
}

/// Dragging a Space's item along the switcher, and clicking one while the
/// command bar shows, in a window on the fake host (spaces spec, "Reordering
/// Spaces" and "Switching Spaces").
@MainActor
@Suite(.serialized)
struct SpaceSwitcherPressTests {
  private let host: FakeHost
  private let browser: FakeBrowser
  private let controller: BrowserWindowController

  init() {
    (host, browser, controller) = spacesWindow(["Work", "Travel"], suite: "SpaceSwitcherPressTests")
    settle()
  }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    controller.rootView.layoutSubtreeIfNeeded()
  }

  /// Lets the window's tasks run too, such as the one that shows the command
  /// bar once the model has it.
  private func settleTasks() async throws {
    try await Task.sleep(for: .milliseconds(200))
    settle()
  }

  /// The switcher's items, left to right.
  private var items: [SpaceSwitcherItemView] {
    func find(in view: NSView) -> [SpaceSwitcherItemView] {
      ((view as? SpaceSwitcherItemView).map { [$0] } ?? []) + view.subviews.flatMap(find)
    }
    return find(in: controller.rootView).filter { $0.item != nil }.sorted { $0.frame.minX < $1.frame.minX }
  }

  private var names: [String] { host.spaces.map(\.name) }

  /// A mouse event at `dx` points from the middle of `item`.
  private func mouse(_ type: NSEvent.EventType, _ item: NSView, dx: CGFloat = 0) throws -> NSEvent {
    let point = item.convert(NSPoint(x: item.bounds.midX + dx, y: item.bounds.midY), to: nil)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: controller.window.windowNumber, context: nil, eventNumber: 7, clickCount: 1, pressure: 1))
  }

  private func key(
    _ type: NSEvent.EventType, code: UInt16, _ characters: String, isARepeat: Bool = false
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: controller.window.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: isARepeat, keyCode: code))
  }

  /// Drags Travel's item 70 pt to the left, past Home's, and lets go there,
  /// pressing Esc on the way when `escape` is set.
  private func dragTravelToTheFront(escape: Bool) throws {
    let travel = try #require(items.last)
    let start = travel.frame
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    settle()
    #expect(travel.frame.minX < start.minX - 60, "The item doesn't follow the pointer")
    if escape {
      // Esc goes no further; other keys do, and so does the repeat of an Esc
      // held since before the drag, which cancels nothing.
      #expect(travel.handleKey(try key(.keyDown, code: 0, "a")) != nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
      settle()
      #expect(travel.frame.minX < start.minX - 60, "A repeat cancelled the drag")
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
      settle()
      #expect(travel.frame == start, "Esc didn't put the item back")
      // The rest of the press does nothing.
      travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -80))
      settle()
      #expect(travel.frame == start)
    }
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    settle()
    if escape {
      // Esc's repeats and release, after the mouse's, are the item's too;
      // the next Esc, after the press, isn't.
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) == nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    }
  }

  @Test func aDropMovesTheSpace() throws {
    try dragTravelToTheFront(escape: false)
    #expect(names == ["Travel", "Home", "Work"])
  }

  @Test func escCancelsTheDrag() throws {
    var ended = 0
    let observer = NotificationCenter.default.addObserver(
      forName: SidebarDragItem.dragEnded, object: nil, queue: nil) { _ in ended += 1 }
    defer { NotificationCenter.default.removeObserver(observer) }
    try dragTravelToTheFront(escape: true)
    #expect(names == ["Home", "Work", "Travel"])
    // Every sidebar drag says when it ends.
    #expect(ended == 1)
  }

  /// Once Esc has cancelled the drag and been released, another Esc before
  /// the mouse's release is the page's: there's no drag left to cancel.
  @Test func aSecondEscIsThePages() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(names == ["Home", "Work", "Travel"])
  }

  /// The taken Esc let go in another app, unseen: the next Esc, its repeats
  /// and its release are the page's.
  @Test func anEscReleasedElsewhereIsLetGo() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
  }

  /// Esc during the drag goes through the window's key monitor and stops
  /// there: the view that has the keyboard, as a page would, never gets it
  /// or its release, while other keys reach it.
  @Test func escNeverReachesThePage() throws {
    let recorder = KeyRecorderView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    controller.rootView.card.addSubview(recorder)
    controller.window.makeKeyAndOrderFront(nil)
    defer { controller.window.orderOut(nil) }
    controller.window.makeFirstResponder(recorder)
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 0, "a"))
    NSApp.sendEvent(try key(.keyUp, code: 0, "a"))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true))
    NSApp.sendEvent(try key(.keyUp, code: 53, "\u{1B}"))
    #expect(recorder.keys == ["down 0", "up 0"])
    #expect(names == ["Home", "Work", "Travel"])
    // After the press, Esc is the page's again.
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    #expect(recorder.keys.last == "down 53")
  }

  /// Switching to Work, which has no tab here, opens the command bar. The
  /// first click on Travel's item switches to Travel: the command bar's
  /// scrim doesn't take presses in the sidebar.
  @Test func theFirstClickOnASpaceUnderTheCommandBarSwitches() async throws {
    // On screen, so the press finds its window.
    controller.window.orderFront(nil)
    defer { controller.window.orderOut(nil) }
    controller.showSpace(host.spaces[1].spaceID)
    try await settleTasks()
    #expect(controller.model.commandBar != nil)
    #expect(controller.rootView.commandBarView != nil)
    let travel = try #require(items.last)
    let down = try mouse(.leftMouseDown, travel)
    // The view AppKit gives the press to.
    let root = controller.rootView
    let hit = root.hitTest(try #require(root.superview).convert(down.locationInWindow, from: nil))
    #expect(hit === travel)
    // What the window's monitor does before the press reaches the item.
    root.pressBegan(down)
    #expect(controller.model.commandBar == nil)
    travel.mouseDown(with: down)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel))
    #expect(browser.shownSpaceID == host.spaces[2].spaceID)
  }

  /// A press on the page beside the command bar still only closes it.
  @Test func aPressOnThePageOnlyClosesTheCommandBar() async throws {
    controller.newTab()
    try await settleTasks()
    #expect(controller.rootView.commandBarView != nil)
    let root = controller.rootView
    let point = NSPoint(x: root.card.frame.maxX - 20, y: root.card.frame.maxY - 20)
    let hit = try #require(root.hitTest(root.convert(point, to: root.superview)))
    #expect(hit is ClickCatcherView)
    hit.mouseDown(with: try mouse(.leftMouseDown, hit))
    #expect(controller.model.commandBar == nil)
    #expect(browser.shownSpaceID == FakeHost.homeID)
  }
}

/// Records the keys that reach it, as the page would get them.
private final class KeyRecorderView: NSView {
  var keys: [String] = []
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) { keys.append("down \(event.keyCode)") }
  override func keyUp(with event: NSEvent) { keys.append("up \(event.keyCode)") }
}
