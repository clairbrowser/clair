// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import Testing

@testable import ClairUI

/// The one popover presenter: it shows while its condition holds, closes when
/// it's hidden or leaves its window, and tells the model once.
@MainActor
@Suite(.serialized)
struct PopoverAnchorViewTests {
  @Observable
  final class Model {
    var isOpen = false
    var shows = "first"
    var closes = 0
  }

  private static var windows: [NSWindow] = []

  private let model = Model()
  private let window: NSWindow
  private let owner = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
  private let anchor: PopoverAnchorView

  init() {
    let model = model
    anchor = PopoverAnchorView(
      edge: .maxY, wants: { model.isOpen }, shows: { model.shows },
      content: {
        let controller = NSViewController()
        controller.title = model.shows
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        return controller
      },
      closed: {
        model.closes += 1
        model.isOpen = false
      })
    anchor.frame = NSRect(x: 10, y: 10, width: 28, height: 28)
    owner.addSubview(anchor)
    window = NSWindow(contentRect: owner.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(owner)
    Self.windows.append(window)
    window.orderFront(nil)
  }

  /// Lets the run loop's pending blocks run, and a popover's animation end.
  private func settle(_ seconds: TimeInterval? = nil) {
    if let seconds { RunLoop.main.run(until: .now + seconds) } else { runLoopTurn() }
  }

  private func open() {
    model.isOpen = true
    settle()
  }

  @Test func showsWhileItsConditionHolds() {
    #expect(anchor.popover == nil)
    #expect(!anchor.isAccessibilityElement())
    open()
    #expect(anchor.popover?.isShown == true)
    #expect(anchor.popover?.behavior == .transient)
    #expect(anchor.isAccessibilityElement())
    window.orderOut(nil)
  }

  /// The model closed it: it goes, and the model isn't told.
  @Test func closesWhenItsConditionStops() {
    open()
    model.isOpen = false
    runLoop(within: 2) { anchor.popover == nil }
    settle()
    #expect(anchor.popover == nil)
    #expect(model.closes == 0)
    #expect(!anchor.isAccessibilityElement())
    window.orderOut(nil)
  }

  /// Hiding the view it's in closes it, and the model learns a turn later.
  @Test func closesOnHide() {
    open()
    owner.isHidden = true
    #expect(anchor.popover == nil)
    #expect(model.closes == 0)
    settle()
    #expect(model.closes == 1)
    #expect(!model.isOpen)
    // Shown again, it stays closed: the model no longer wants it.
    owner.isHidden = false
    settle(0.8)
    #expect(anchor.popover == nil)
    #expect(model.closes == 1)
    window.orderOut(nil)
  }

  /// Hidden while wanted, it doesn't show, and shows once it's unhidden.
  @Test func waitsWhileHidden() {
    owner.isHidden = true
    open()
    #expect(anchor.popover == nil)
    owner.isHidden = false
    #expect(anchor.popover?.isShown == true)
    #expect(model.closes == 0)
    window.orderOut(nil)
  }

  /// Leaving its window closes it, and the model learns a turn later.
  @Test func closesOnLeavingItsWindow() {
    open()
    owner.removeFromSuperview()
    #expect(anchor.popover == nil)
    settle()
    #expect(model.closes == 1)
    #expect(!model.isOpen)
    window.orderOut(nil)
  }

  /// The person closed it: the model learns at once, and only once.
  @Test func reportsTheCloseOnce() {
    open()
    anchor.popover?.performClose(nil)
    // After the popover's closing animation.
    runLoop(within: 2) { anchor.popover == nil && model.closes == 1 }
    settle()
    #expect(anchor.popover == nil)
    #expect(model.closes == 1)
    #expect(!model.isOpen)
    // Nothing more comes once the anchor goes.
    owner.removeFromSuperview()
    settle()
    #expect(model.closes == 1)
    window.orderOut(nil)
  }

  /// Reopened before the turn in which the model would learn of the close,
  /// it shows again and the model isn't told.
  @Test func backBeforeTheAcknowledgement() {
    open()
    owner.isHidden = true
    owner.isHidden = false
    settle()
    #expect(anchor.popover?.isShown == true)
    #expect(model.closes == 0)
    #expect(model.isOpen)
    window.orderOut(nil)
  }

  /// Asked for other content while it shows, it gives its place to a new
  /// popover, and the model isn't told of the old one's close.
  @Test func showsOtherContentInItsPlace() {
    open()
    let first = anchor.popover
    model.shows = "second"
    settle()
    #expect(anchor.popover?.contentViewController?.title == "second")
    #expect(anchor.popover?.isShown == true)
    runLoop(within: 2) { first?.isShown == false }
    settle()
    #expect(model.closes == 0)
    #expect(model.isOpen)
    window.orderOut(nil)
  }

  // MARK: The motion

  /// Another anchor over the same place, with the motion of a popover with an
  /// arrow, in place of the suite's.
  private func movingAnchor(reducesMotion: Bool = false) -> PopoverAnchorView {
    let model = model
    let moving = PopoverAnchorView(
      edge: .maxY, wants: { model.isOpen }, motion: .arrow,
      content: {
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        return controller
      },
      closed: {
        model.closes += 1
        model.isOpen = false
      })
    moving.reducesMotion = { reducesMotion }
    moving.frame = anchor.frame
    anchor.removeFromSuperview()
    owner.addSubview(moving)
    return moving
  }

  /// It starts transparent and a little small, and ends whole.
  @Test func growsInFromItsArrow() throws {
    let anchor = movingAnchor()
    model.isOpen = true
    runLoop(within: 2) { anchor.popover != nil }
    let popover = try #require(anchor.popover)
    let panel = try #require(popover.contentViewController?.view.window)
    let growing = try #require(anchor.appearing)
    #expect(!popover.animates)
    #expect(panel.alphaValue < 1)
    growing.finishNow()
    #expect(anchor.appearing == nil)
    #expect(panel.alphaValue == 1)
    let frame = try #require(panel.contentView?.superview?.layer)
    #expect(CATransform3DIsIdentity(frame.sublayerTransform))
    popover.close()
    window.orderOut(nil)
  }

  /// The person closes it before it has grown: the model learns at once, and
  /// only once, and the popover shrinks from where it had got to, taking no
  /// clicks, and then closes.
  @Test func shrinksAwayOnceTheModelKnows() throws {
    let anchor = movingAnchor()
    model.isOpen = true
    runLoop(within: 2) { anchor.popover != nil }
    let popover = try #require(anchor.popover)
    let shown = try #require(anchor.appearing).shown
    popover.performClose(nil)
    #expect(anchor.popover == nil && anchor.appearing == nil)
    #expect(model.closes == 1 && !model.isOpen)
    let going = try #require(anchor.leaving.first)
    #expect(going.shown == shown)
    #expect(going.panel.ignoresMouseEvents)
    // Asked again on its way out, it doesn't start again.
    popover.performClose(nil)
    #expect(anchor.leaving.count == 1)
    going.finishNow()
    #expect(anchor.leaving.isEmpty)
    #expect(!popover.isShown)
    settle()
    #expect(model.closes == 1)
    window.orderOut(nil)
  }

  /// The model closes it: it shrinks away too, and the model isn't told.
  @Test func shrinksAwayWhenItsConditionStops() throws {
    let anchor = movingAnchor()
    model.isOpen = true
    runLoop(within: 2) { anchor.popover != nil }
    let popover = try #require(anchor.popover)
    anchor.appearing?.finishNow()
    model.isOpen = false
    runLoop(within: 2) { anchor.popover == nil && anchor.leaving.isEmpty }
    #expect(anchor.popover == nil && anchor.leaving.isEmpty)
    #expect(!popover.isShown)
    #expect(model.closes == 0)
    window.orderOut(nil)
  }

  /// With Reduce Motion, it shows whole and goes at once.
  @Test func reduceMotionShowsAndClosesAtOnce() throws {
    let anchor = movingAnchor(reducesMotion: true)
    model.isOpen = true
    runLoop(within: 2) { anchor.popover != nil }
    let popover = try #require(anchor.popover)
    #expect(!popover.animates && anchor.appearing == nil)
    #expect(popover.contentViewController?.view.window?.alphaValue == 1)
    popover.performClose(nil)
    #expect(!popover.isShown)
    #expect(anchor.popover == nil && anchor.leaving.isEmpty)
    #expect(model.closes == 1)
    window.orderOut(nil)
  }

  /// The tip is where the popover is nearest the button's middle, whichever
  /// side it opened on.
  @Test func theTipFollowsTheAnchor() {
    let button = NSRect(x: 100, y: 200, width: 28, height: 28)
    let below = NSRect(x: 60, y: 50, width: 200, height: 148)
    #expect(PopoverMotion.tip(of: below, pointingAt: button) == CGPoint(x: 54, y: 148))
    let above = NSRect(x: 60, y: 230, width: 200, height: 148)
    #expect(PopoverMotion.tip(of: above, pointingAt: button) == CGPoint(x: 54, y: 0))
    let beside = NSRect(x: 130, y: 150, width: 200, height: 148)
    #expect(PopoverMotion.tip(of: beside, pointingAt: button) == CGPoint(x: 0, y: 64))
  }
}
