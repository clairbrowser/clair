// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The Space pager, its pages and the Space header (migrate-sidebar-to-appkit
/// D18).
@MainActor
@Suite(.serialized)
struct SpacePagerTests {
  /// The tests' windows, kept: a field focuses itself in a task that may run
  /// after its test ends.
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SpacePagerTests")
  private let window: NSWindow
  private let pager: SpacePagerView

  /// A window with a pinned tab and a Today tab, and its pager in a window of
  /// its own.
  init() {
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.browser.addTab(title: "News")
    pager = SpacePagerView(model: w.model, actions: w.controller)
    pager.frame = NSRect(x: 0, y: 0, width: 228, height: 600)
    window = NSWindow(contentRect: pager.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(pager)
    Self.windows.append(window)
    settle()
  }

  /// Lets the views follow the model, and lays them out.
  private func settle(for seconds: TimeInterval = 0.05) {
    RunLoop.main.run(until: .now + seconds)
    pager.layoutSubtreeIfNeeded()
  }

  private var header: SpaceHeaderView? { pager.page?.header }

  /// An event at `point` of the header.
  private func event(_ type: NSEvent.EventType, at point: NSPoint, in header: SpaceHeaderView) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: header.convert(point, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  @Test func theFormTakesThePagesPlace() {
    #expect(pager.page != nil)
    #expect(pager.form == nil)
    w.controller.beginNewSpace()
    settle()
    #expect(pager.page == nil)
    #expect(pager.form != nil)
    w.controller.cancelNewSpace()
    settle()
    #expect(pager.page != nil)
    #expect(pager.form == nil)
  }

  @Test func aSlideEnds() throws {
    let space = try #require(w.model.shownSpace)
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: true)
    settle()
    #expect(pager.outgoing != nil)
    settle(for: 0.6)
    #expect(w.model.spaceSlide == nil)
    #expect(pager.outgoing == nil)
  }

  /// A pager with no width yet still ends its slide, however many layouts
  /// come before it has one.
  @Test func aSlideWithoutAWidthStillEnds() throws {
    pager.frame.size.width = 0
    let space = try #require(w.model.shownSpace)
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: true)
    for _ in 0..<3 {
      pager.needsLayout = true
      settle()
    }
    #expect(pager.outgoing == nil)
    settle(for: 0.6)
    #expect(w.model.spaceSlide == nil)
  }

  @Test func theFormEndsASlide() throws {
    let space = try #require(w.model.shownSpace)
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: false)
    settle()
    w.controller.beginNewSpace()
    settle()
    #expect(w.model.spaceSlide == nil)
    #expect(pager.outgoing == nil)
  }

  @Test func aClickOnTheHeaderCollapsesThePinnedSection() throws {
    let header = try #require(header)
    #expect(!w.model.isPinnedSectionCollapsed)
    header.mouseDown(with: try event(.leftMouseDown, at: NSPoint(x: 120, y: 16), in: header))
    header.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 120, y: 16), in: header))
    #expect(w.model.isPinnedSectionCollapsed)
    // A release away from the header does nothing.
    header.mouseDown(with: try event(.leftMouseDown, at: NSPoint(x: 120, y: 16), in: header))
    header.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 120, y: 200), in: header))
    #expect(w.model.isPinnedSectionCollapsed)
  }

  @Test func theHeadersMenuStaysAwayFromItsField() throws {
    let header = try #require(header)
    let strip = try event(.rightMouseDown, at: NSPoint(x: 8, y: 16), in: header)
    #expect(header.menu(for: strip)?.items.map(\.title).contains("Rename Space…") == true)
    w.controller.beginRenamingSpace()
    settle()
    #expect(header.menu(for: strip) == nil)
    // Below the field, where the list's room starts, the menu still opens.
    #expect(header.menu(for: try event(.rightMouseDown, at: NSPoint(x: 8, y: 34), in: header)) != nil)
    w.controller.endEditingSpaceHeader()
    settle()
    #expect(header.menu(for: strip) != nil)
  }
}
