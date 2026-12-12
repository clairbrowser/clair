// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// Menus built for views (migrate-sidebar-to-appkit D16).
@MainActor
struct MenuBuilderTests {
  private final class Log {
    var ran: [String] = []
  }

  private let log = Log()

  private func run(_ item: NSMenuItem) throws {
    let target = try #require(item.target as? NSObject)
    target.perform(item.action, with: item)
  }

  @Test func actionsRun() throws {
    let menu = MenuBuilder.menu([
      .action("Copy", { [log] in log.ran.append("copy") }),
      .checked("Personal", { [log] in log.ran.append("personal") }),
    ])
    #expect(menu.items.map(\.title) == ["Copy", "Personal"])
    #expect(menu.items.map(\.state) == [.off, .on])
    #expect(menu.items.map(\.isEnabled) == [true, true])
    for item in menu.items { try run(item) }
    #expect(log.ran == ["copy", "personal"])
  }

  @Test func disabledItemsAndSeparators() {
    let menu = MenuBuilder.menu([.disabled("Off"), .separator, .disabledSubmenu("More")])
    #expect(menu.items.map(\.isSeparatorItem) == [false, true, false])
    #expect(menu.items.map(\.title) == ["Off", "", "More"])
    #expect(!menu.items[0].isEnabled && menu.items[0].submenu == nil)
    #expect(!menu.items[2].isEnabled && menu.items[2].submenu?.items.isEmpty == true)
    // The menu keeps what it's told rather than asking its items' targets.
    #expect(!menu.autoenablesItems)
  }

  @Test func iconsShowAtAMenuItemsSize() throws {
    let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
      NSColor.red.setFill()
      rect.fill()
      return true
    }
    let menu = MenuBuilder.menu([
      .icon("Page", image, { [log] in log.ran.append("page") }), .icon("No icon", nil, {}),
    ])
    #expect(menu.items.map(\.image?.size) == [HistoryMenuBuilder.iconSize, HistoryMenuBuilder.iconSize])
    try run(menu.items[0])
    #expect(log.ran == ["page"])
  }

  @Test func submenusHoldItemsOfEveryKind() throws {
    let menu = MenuBuilder.menu([
      .submenu(
        "Split with Tab",
        [.action("a", { [log] in log.ran.append("a") }), .separator, .submenu("b", [.disabled("c")])])
    ])
    let submenu = try #require(menu.items[0].submenu)
    #expect(menu.items[0].isEnabled)
    #expect(submenu.items.map(\.title) == ["a", "", "b"])
    #expect(submenu.items[2].submenu?.items.map(\.title) == ["c"])
    try run(submenu.items[0])
    #expect(log.ran == ["a"])
  }

  @Test func titles() {
    let entries: [MenuBuilder.Entry] = [
      .action("a", {}), .checked("b", {}), .disabled("c"), .submenu("d", []), .icon("e", nil, {}),
      .disabledSubmenu("f"), .separator,
    ]
    #expect(entries.map(\.title) == ["a", "b", "c", "d", "e", "f", nil])
  }
}

/// The tooltip's entry for AppKit views (migrate-sidebar-to-appkit D16).
@MainActor
struct ViewTooltipTests {
  /// Long enough never to show a window in a test.
  private let delay = Duration.seconds(60)
  private let center = TooltipCenter()

  private func tooltip(_ text: String) -> Tooltip { Tooltip(text: text) }

  @Test func innermostViewOwnsIt() {
    let row = NSView(), button = NSView()
    row.addSubview(button)
    // Whichever the pointer is reported over first.
    for order in [[row, button], [button, row]] {
      for view in order {
        center.pointer(isOver: true, view, tooltip: tooltip(view === row ? "row" : "button"), delay: delay)
      }
      #expect(center.owner?.text == "button")
      center.pointer(isOver: false, button, tooltip: nil)
      #expect(center.owner?.text == "row")
      center.pointer(isOver: false, row, tooltip: nil)
      #expect(center.owner == nil)
    }
  }

  @Test func noTooltipIsNone() {
    let view = NSView()
    center.pointer(isOver: true, view, tooltip: tooltip("a"), delay: delay)
    center.pointer(isOver: true, view, tooltip: nil)
    #expect(center.owner == nil)
  }

  @Test func followsAChangingLabel() {
    let view = NSView()
    center.pointer(isOver: true, view, tooltip: tooltip("Reload"), delay: delay)
    center.pointer(isOver: true, view, tooltip: tooltip("Stop"), delay: delay)
    #expect(center.owner?.text == "Stop")
  }
}

/// Hover for AppKit views (migrate-sidebar-to-appkit D16).
@MainActor
struct HoverTrackerTests {
  @Test func answersTheTrackingAreasMessages() throws {
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    var changes: [Bool] = []
    let tracker = HoverTracker(view) { changes.append($0) }
    tracker.update()
    let area = try #require(view.trackingAreas.first)
    #expect(area.owner === tracker)
    let event = try #require(
      NSEvent.enterExitEvent(
        with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        eventNumber: 0, trackingNumber: 0, userData: nil))
    // AppKit's names for them.
    for name in ["mouseEntered:", "mouseExited:"] {
      let selector = NSSelectorFromString(name)
      try #require(tracker.responds(to: selector))
      tracker.perform(selector, with: event)
    }
    #expect(changes == [true, false])
  }

  /// As the Space header did when its window closed: a view leaving the
  /// window hides another, whose tracker updates while the window is being
  /// freed. Keeping a weak reference to that window aborted Clair.
  @Test func survivesItsWindowBeingFreed() {
    let tracked = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    let tracker = HoverTracker(tracked) { _ in }
    let leaving = LeavingView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    leaving.onLeave = { tracker.update() }
    autoreleasepool {
      var window: NSWindow? = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
        defer: true)
      window?.isReleasedWhenClosed = false
      // The leaving view first, so it leaves while the other is still in.
      window?.contentView?.addSubview(leaving)
      window?.contentView?.addSubview(tracked)
      tracker.update()
      window = nil
    }
    #expect(leaving.left)
    #expect(tracked.window == nil)
    #expect(!tracker.isHovered)
  }

  @Test func endsOutsideAWindow() throws {
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    var changes: [Bool] = []
    let tracker = HoverTracker(view) { changes.append($0) }
    tracker.perform(NSSelectorFromString("mouseEntered:"), with: nil)
    tracker.update()
    #expect(changes == [true, false])
  }
}

/// A view that runs `onLeave` as it leaves its window.
private final class LeavingView: NSView {
  var onLeave: (() -> Void)?
  private(set) var left = false

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard window == nil else { return }
    left = true
    onLeave?()
  }
}
