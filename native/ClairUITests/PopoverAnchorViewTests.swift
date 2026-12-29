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
    /// How many times the anchor said its popover goes.
    var goes = 0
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
    window.showOffScreen()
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
    #expect(runLoop(within: 2, until: { first?.isShown == false }), "The first popover didn't finish closing")
    settle()
    #expect(model.closes == 0)
    #expect(model.isOpen)
    window.orderOut(nil)
  }

  /// An anchor whose model learns of the person's close as it starts, in
  /// place of the suite's.
  private func promptAnchor(reducesMotion: Bool = false) -> PopoverAnchorView {
    let model = model
    let prompt = PopoverAnchorView(
      edge: .maxY, wants: { model.isOpen }, tellsAsItLeaves: true,
      content: {
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        return controller
      },
      closed: {
        model.closes += 1
        model.isOpen = false
      }, gone: { model.goes += 1 })
    prompt.reducesMotion = { reducesMotion }
    prompt.frame = anchor.frame
    anchor.removeFromSuperview()
    owner.addSubview(prompt)
    return prompt
  }

  /// The model learns before the closing animation, only once, and another
  /// popover can show while the first still leaves. The anchor says at once
  /// that it goes, too, which gives the page the keyboard: keys typed during
  /// the animation were lost.
  @Test func canTellAsItStartsToLeave() throws {
    let anchor = promptAnchor()
    open()
    let first = try #require(anchor.popover)
    #expect(first.animates)
    first.performClose(nil)
    #expect(anchor.popover == nil)
    #expect(model.closes == 1 && !model.isOpen)
    #expect(model.goes == 1)
    open()
    #expect(anchor.popover != nil && anchor.popover !== first)
    #expect(runLoop(within: 2, until: { !first.isShown }), "The first popover didn't finish closing")
    settle()
    #expect(anchor.popover?.isShown == true, "The first popover's end closed the second")
    #expect(model.closes == 1)
    window.orderOut(nil)
  }

  /// With Reduce Motion, it shows and goes at once.
  @Test func reduceMotionShowsAndClosesAtOnce() throws {
    let anchor = promptAnchor(reducesMotion: true)
    open()
    let popover = try #require(anchor.popover)
    #expect(!popover.animates)
    popover.performClose(nil)
    #expect(!popover.isShown)
    #expect(anchor.popover == nil && model.closes == 1)
    window.orderOut(nil)
  }
}
