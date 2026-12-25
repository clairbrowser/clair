// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// Menus built for views.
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
    let menu = MenuBuilder.menu([.disabled("Off"), .separator])
    #expect(menu.items.map(\.isSeparatorItem) == [false, true])
    #expect(menu.items.map(\.title) == ["Off", ""])
    #expect(!menu.items[0].isEnabled && menu.items[0].submenu == nil)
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
}

/// The tooltip's entry for AppKit views.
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

  // MARK: Groups

  private func grouped(_ text: String, _ group: String? = "switcher") -> Tooltip {
    Tooltip(text: text, group: group)
  }

  /// Waits for the centre to show `text`, or nothing for nil.
  private func shows(_ text: String?) async throws -> Bool {
    for _ in 0..<1000 where center.current?.text != text {
      try await Task.sleep(for: .milliseconds(5))
    }
    return center.current?.text == text
  }

  /// Once a tooltip shows, the next control of its group shows its own at
  /// once, whichever the pointer is reported over first: the one it leaves
  /// or the one it enters.
  @Test(arguments: [true, false])
  func aGroupPassesAShowingTooltipOn(leavesFirst: Bool) async throws {
    let first = NSView(), second = NSView()
    defer { center.dismiss() }
    center.pointer(isOver: true, first, tooltip: grouped("first"), delay: .milliseconds(1))
    #expect(try await shows("first"))
    if leavesFirst { center.pointer(isOver: false, first, tooltip: nil) }
    center.pointer(isOver: true, second, tooltip: grouped("second"), delay: delay)
    #expect(center.current?.text == "second")
    if !leavesFirst { center.pointer(isOver: false, first, tooltip: nil) }
    #expect(center.current?.text == "second")
    // It's the second's now: leaving it hides it after the grace.
    center.pointer(isOver: false, second, tooltip: nil)
    #expect(center.current?.text == "second")
    #expect(try await shows(nil))
  }

  /// Crossing a control before its tooltip shows passes nothing on: the next
  /// one waits for its delay.
  @Test func aGroupWaitsWhileNothingShows() {
    let first = NSView(), second = NSView()
    center.pointer(isOver: true, first, tooltip: grouped("first"), delay: delay)
    center.pointer(isOver: false, first, tooltip: nil)
    center.pointer(isOver: true, second, tooltip: grouped("second"), delay: delay)
    #expect(center.current == nil)
    #expect(center.owner?.text == "second")
  }

  /// A control of another group, or of none, doesn't take a showing tooltip
  /// over: it waits for its own delay, and the showing one goes after the
  /// grace.
  @Test(arguments: ["other", nil] as [String?])
  func anotherGroupStillWaits(group: String?) async throws {
    let first = NSView(), second = NSView()
    defer { center.dismiss() }
    center.pointer(isOver: true, first, tooltip: grouped("first"), delay: .milliseconds(1))
    #expect(try await shows("first"))
    center.pointer(isOver: false, first, tooltip: nil)
    center.pointer(isOver: true, second, tooltip: grouped("second", group), delay: delay)
    #expect(center.current?.text == "first")
    #expect(try await shows(nil))
    #expect(center.owner?.text == "second")
  }

  /// A click hides a tooltip at once, during its group's grace too.
  @Test func aClickHidesAGroupsTooltipAtOnce() async throws {
    let first = NSView()
    center.pointer(isOver: true, first, tooltip: grouped("first"), delay: .milliseconds(1))
    #expect(try await shows("first"))
    center.pointer(isOver: false, first, tooltip: nil)
    #expect(center.current != nil)
    center.mouseWentDown()
    #expect(center.current == nil)
  }

  /// A tooltip shows over its own control's window, not over another that is
  /// under the pointer, and never brings a hidden window back. Ctrl+Tab's
  /// switcher stayed on screen when a covered row's tooltip came due just as
  /// Ctrl was let go: the tooltip took the hidden panel for its parent, and
  /// AppKit shows a parent with its child.
  @Test func aTooltipStaysWithItsControlsWindow() async throws {
    let pointer = NSEvent.mouseLocation
    let frame = NSRect(x: pointer.x - 100, y: pointer.y - 100, width: 200, height: 200)
    let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    let panel = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    for shown in [window, panel] {
      shown.isReleasedWhenClosed = false
      shown.level = .floating
    }
    let first = NSView(), second = NSView()
    window.contentView?.addSubview(first)
    window.contentView?.addSubview(second)
    defer {
      center.dismiss()
      window.removeChildWindow(panel)
      panel.close()
      window.close()
    }
    window.orderFrontRegardless()
    window.addChildWindow(panel, ordered: .above)
    center.pointer(isOver: true, first, tooltip: grouped("first"), delay: .milliseconds(1))
    #expect(try await shows("first"))
    let tooltipWindow = try #require((window.childWindows ?? []).first { $0 is TooltipWindow })
    #expect(tooltipWindow.isVisible)
    #expect(panel.childWindows?.isEmpty != false)
    // The next of its group shows at once, but its window has gone meanwhile.
    window.orderOut(nil)
    center.pointer(isOver: true, second, tooltip: grouped("second"), delay: delay)
    #expect(!window.isVisible)
    #expect(!tooltipWindow.isVisible)
  }

  /// A tooltip without a group hides as the pointer leaves, with no grace.
  @Test func aTooltipWithoutAGroupHidesAtOnce() async throws {
    let view = NSView()
    center.pointer(isOver: true, view, tooltip: tooltip("plain"), delay: .milliseconds(1))
    #expect(try await shows("plain"))
    center.pointer(isOver: false, view, tooltip: nil)
    #expect(center.current == nil)
  }
}

/// Hover for AppKit views.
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

  /// The regression: a tab's row stayed lit after the pointer swept over it
  /// into the sidebar. `update()` found the pointer over the row, and the
  /// pointer left before AppKit heard of the new area, which never reports
  /// that exit. It leaves here after `looks` looks at it, with no exit.
  @Test(arguments: [1, 2]) func endsWhenThePointerLeavesBeforeItsAreaIsHeardOf(looks: Int) async throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    window.contentView?.addSubview(view)
    let tracker = HoverTracker(view) { _ in }
    var looked = 0
    tracker.pointerIsOverForTests = {
      looked += 1
      return looked <= looks
    }
    tracker.update()
    #expect(tracker.isHovered)
    for _ in 0..<1000 where tracker.isHovered {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(!tracker.isHovered)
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
