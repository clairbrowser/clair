// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// Back, forward, reload and the copy button, in the sidebar's top and the
/// page toolbar: what a press does (`sidebar`, "Holding back or
/// forward", "Glyphs that move with a press" and "A checkmark for a copied
/// URL").
@MainActor
@Suite(.serialized)
struct NavigationButtonTests {
  private let size = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular)
  private let window: NSWindow

  init() {
    window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
  }

  /// Puts `button` in the window, with the animations on or off.
  private func show(_ button: IconButton, reducesMotion: Bool = true) {
    window.contentView?.addSubview(button)
    button.pressReducesMotion = { reducesMotion }
    window.layoutIfNeeded()
  }

  private func mouse(_ type: NSEvent.EventType, x: CGFloat = 16, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: NSPoint(x: x, y: 16), modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
        eventNumber: 1, clickCount: 1, pressure: 1))
  }

  /// What a press on back does: a click goes back, one with Cmd opens the page
  /// in a new tab, in front with Shift too, and a press held on the button asks for the history and
  /// leaves its release nothing to do. One that has left the button does
  /// nothing, however long it's held.
  @Test func aPressOnBackClicksOrOpensTheHistory() throws {
    let back = HistoryButtonView(.back, glyphSize: 16, size: size)
    show(back)
    window.showOffScreen()
    defer { window.close() }
    var done: [String] = []
    back.onClick = { done.append("back") }
    back.onNewTabClick = { done.append($0 == .newBackgroundTab ? "tab behind" : "tab in front") }
    back.makeHistoryMenu = {
      done.append("history")
      return nil
    }
    func press(_ later: NSEvent...) throws -> [String] {
      done = []
      let events = PressEvents(later)
      events.post()
      back.mouseDown(with: try mouse(.leftMouseDown))
      events.end()
      #expect(!back.isPressed)
      return done
    }
    // Longer than a slow machine takes to hear of the events.
    back.holdDelay = 60
    #expect(try press(try mouse(.leftMouseUp)) == ["back"])
    #expect(try press(try mouse(.leftMouseUp, .command)) == ["tab behind"])
    #expect(try press(try mouse(.leftMouseUp, [.command, .shift])) == ["tab in front"])
    #expect(try press(try mouse(.leftMouseUp, x: 80)) == [])
    #expect(back.accessibilityPerformPress() && done == ["back"])

    back.holdDelay = 0.01
    #expect(try press() == ["history"])
    #expect(try press(try mouse(.leftMouseDragged, x: 80), try mouse(.leftMouseUp, x: 80)) == [])
  }

  /// The reload arrow turns while its button is pressed, and stop doesn't.
  @Test func reloadTurnsAndStopStays() throws {
    let reload = ReloadButtonView(glyphSize: 16, size: size)
    show(reload)
    defer { window.close() }
    let arrow = try #require(find(PressedGlyphView.self, in: reload)?.layer)
    let cell = try #require(reload.cell as? NSButtonCell)
    for (isLoading, turns) in [(false, true), (true, false)] {
      reload.isLoading = isLoading
      cell.highlight(true, withFrame: reload.bounds, in: reload)
      #expect(CATransform3DIsIdentity(arrow.sublayerTransform) != turns)
      cell.highlight(false, withFrame: reload.bounds, in: reload)
      #expect(CATransform3DIsIdentity(arrow.sublayerTransform))
    }
  }

  /// A press moves the glyph over time, and at once with Reduce Motion on.
  @Test(arguments: [false, true])
  func reduceMotionMovesTheGlyphAtOnce(reducesMotion: Bool) throws {
    let forward = HistoryButtonView(.forward, glyphSize: 16, size: size)
    show(forward, reducesMotion: reducesMotion)
    defer { window.close() }
    let arrow = try #require(find(PressedGlyphView.self, in: forward)?.layer)
    try #require(forward.cell as? NSButtonCell).highlight(true, withFrame: forward.bounds, in: forward)
    #expect(arrow.sublayerTransform.m41 == HistoryButtonView.nudge)
    #expect((arrow.animation(forKey: PressedGlyphView.moveKey) == nil) == reducesMotion)
  }

  /// A click copies and shows the checkmark for a while, which ends by itself
  /// with the link as it was; with Reduce Motion on, nothing draws or moves.
  @Test(arguments: [false, true])
  func aClickOnTheLinkCopiesAndShowsTheCheckmark(reducesMotion: Bool) throws {
    let copy = CopyURLButton(glyphSize: 14, size: size)
    show(copy, reducesMotion: reducesMotion)
    defer { window.close() }
    var copies = 0
    copy.onCopy = { copies += 1 }
    let check = try #require(find(CopiedLinkView.self, in: copy)).check
    #expect(check.animation(forKey: CopiedLinkView.checkKey) == nil)
    copy.performClick(nil)
    #expect(copies == 1)
    let shown = try #require(check.animation(forKey: CopiedLinkView.checkKey) as? CAAnimationGroup)
    #expect(shown.isRemovedOnCompletion && check.opacity == 0)
    let moves = (shown.animations ?? []).compactMap { ($0 as? CAPropertyAnimation)?.keyPath }
    #expect(moves.contains("strokeEnd") != reducesMotion)
  }

  private func find<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
    (view as? V) ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first
  }
}
