// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import Testing

@testable import ClairUI

/// The shared pieces new window code is built from.
@MainActor
@Suite(.serialized)
struct SharedControlsTests {
  @Test func aLabelHasItsTextsSizeAndGivesWayFirst() {
    let label = NSTextField.label("Downloads", font: .systemFont(ofSize: 13))
    let size = label.intrinsicContentSize
    #expect(size.width > 20 && size.height > 10)
    #expect(!label.translatesAutoresizingMaskIntoConstraints)
    #expect(label.lineBreakMode == .byTruncatingTail)
    #expect(label.contentCompressionResistancePriority(for: .horizontal) < .defaultHigh)
    #expect(!label.isEditable && !label.isSelectable)
    #expect(!NSTextField.label("Inside a row", isElement: false).isAccessibilityElement())
  }

  /// Bug: a hovered tile flashed lighter than it ends, as its fill went from
  /// a faint white to an opaque grey. Halfway between two steps, Core
  /// Animation mixes the colour and the alpha each on its own.
  @Test func aFadingFillStaysBetweenItsColours() {
    let faint = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.1)
    let opaque = CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1)
    func shown(_ white: CGFloat, _ alpha: CGFloat) -> CGFloat { white * alpha + 0.12 * (1 - alpha) }
    let steps = FadingFillView.fade(from: faint, to: opaque).map { ($0.components![0], $0.alpha) }
    #expect(steps.count > 2)
    for (from, to) in zip(steps, steps.dropFirst()) {
      #expect(shown(from.0, from.1) <= shown(to.0, to.1) + 0.001)
      #expect(shown((from.0 + to.0) / 2, (from.1 + to.1) / 2) <= shown(0.27, 1) + 0.001)
    }
  }

  @Test func aSymbolHasItsOwnSize() {
    let symbol = NSImageView.symbol("plus", size: 18, weight: .medium)
    let size = symbol.intrinsicContentSize
    #expect(size.width > 10 && size.width < 30)
    #expect(size.height > 10 && size.height < 30)
    #expect(!symbol.translatesAutoresizingMaskIntoConstraints)
    #expect(symbol.contentCompressionResistancePriority(for: .horizontal) > NSTextField.label("").contentCompressionResistancePriority(for: .horizontal))
    #expect(!symbol.isAccessibilityElement())
  }

  // MARK: IconButton

  private let size = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular)

  /// What VoiceOver and the runtime suite read of it: a button named by its
  /// tooltip, or by `accessibilityText`, with no children, enabled as the
  /// button is.
  @Test func anIconButtonReadsAsAButton() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    button.setAccessibilityIdentifier("clair.test")
    button.help = "New"
    for isEnabled in [true, false] {
      button.isEnabled = isEnabled
      #expect(button.isAccessibilityElement())
      #expect(button.accessibilityRole() == .button)
      #expect(button.accessibilityLabel() == "New")
      #expect(button.isAccessibilityEnabled() == isEnabled)
      #expect(button.accessibilityIdentifier() == "clair.test")
      #expect(button.accessibilityChildren()?.isEmpty ?? true)
    }
    button.accessibilityText = "Expand Peek into a tab"
    #expect(button.accessibilityLabel() == "Expand Peek into a tab")
    #expect(button.acceptsFirstMouse(for: nil))
  }

  /// A pull-down reads as a menu button named by its title, as an AppKit
  /// menu button is.
  @Test func aMenuIconButtonReadsAsAMenuButton() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    button.help = "New"
    button.makeMenu = { nil }
    #expect(button.accessibilityRole() == .menuButton)
    #expect(button.accessibilityLabel() ?? "" == "")
    #expect(button.accessibilityTitle() == "New")
  }

  @Test func anIconButtonSendsItsActionOnAClick() throws {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(button)
    button.frame = NSRect(origin: NSPoint(x: 10, y: 10), size: size)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    var clicks = 0
    button.onClick = { clicks += 1 }

    // A press and a release inside it: the button tracks the press until the
    // release, which waits in the queue.
    let point = button.convert(NSPoint(x: 16, y: 16), to: nil)
    func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    }
    let release = PressEvents([try mouse(.leftMouseUp)])
    release.post()
    button.mouseDown(with: try mouse(.leftMouseDown))
    release.end()
    #expect(clicks == 1)
    #expect(!button.isPressed)

    // The keyboard and VoiceOver press it too.
    button.performClick(nil)
    #expect(clicks == 2)
    #expect(button.accessibilityPerformPress())
    #expect(clicks == 3)

    // Disabled, it takes no clicks: what's behind it does.
    button.isEnabled = false
    #expect(!button.accessibilityPerformPress())
    #expect(button.hitTest(button.convert(NSPoint(x: 16, y: 16), to: button.superview)) == nil)
    #expect(clicks == 3)
  }

  @Test func anIconButtonDimsWhileItsWindowIsntKey() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    #expect(button.contentTintColor == GlyphInk.restingColor)
    button.isWindowKey = false
    #expect(button.contentTintColor == .tertiaryLabelColor)
    button.dimsWhenInactive = false
    #expect(button.contentTintColor == GlyphInk.restingColor)
    button.isEnabled = false
    #expect(button.contentTintColor == .tertiaryLabelColor)
    #expect(button.alphaValue == IconButton.disabledOpacity)
  }

  /// A press shrinks the fill, or the whole button, and darkens the glyph,
  /// at once with Reduce Motion on. The button itself doesn't fade.
  @Test func aPressShrinksTheFillAndDarkensTheGlyph() throws {
    for shrinksWhole in [false, true] {
      let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
      button.pressReducesMotion = { true }
      button.shrinksWhole = shrinksWhole
      let cell = try #require(button.cell as? NSButtonCell)
      let layer = try #require(button.layer)
      func opacity() throws -> CGFloat { try #require(button.contentTintColor?.usingColorSpace(.sRGB)).alphaComponent }
      let resting = try opacity()

      cell.highlight(true, withFrame: button.bounds, in: button)
      #expect(button.isPressed && button.alphaValue == 1)
      #expect(abs(button.fillLayer.transform.m11 - (shrinksWhole ? 1 : IconButton.pressedScale)) < 0.001)
      #expect(abs(layer.sublayerTransform.m11 - (shrinksWhole ? IconButton.pressedScale : 1)) < 0.001)
      #expect(try abs(opacity() - GlyphInk.pressedOpacity) < 0.01)

      cell.highlight(false, withFrame: button.bounds, in: button)
      #expect(CATransform3DIsIdentity(button.fillLayer.transform) && CATransform3DIsIdentity(layer.sublayerTransform))
      #expect(try opacity() == resting)

      // So it looks while what it opens is open, whatever the press does.
      button.isOpen = true
      cell.highlight(false, withFrame: button.bounds, in: button)
      #expect(button.isPressed)
      button.isOpen = false
      #expect(!button.isPressed)
    }
  }

  /// In a window, the glyph gets there after a moment. One that's more opaque
  /// than that at rest stays as it is.
  @Test func aPressFadesTheGlyph() throws {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    button.pressReducesMotion = { false }
    button.foreground = .black.withAlphaComponent(0.5)
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(button)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    func opacity() -> CGFloat { button.contentTintColor?.usingColorSpace(.sRGB)?.alphaComponent ?? 0 }
    try #require(button.cell as? NSButtonCell).highlight(true, withFrame: button.bounds, in: button)
    #expect(opacity() == 0.5)
    #expect(runLoop(within: 5) { abs(opacity() - GlyphInk.pressedOpacity) < 0.001 })
    #expect(GlyphInk.color(.systemRed, press: 1).usingColorSpace(.sRGB)?.alphaComponent == 1)
  }

  /// A click on a button whose glyph turns releases the press as the turn
  /// starts: the glyph's colour, on its way back, cut the turn short.
  @Test func aNewTintLeavesATurnUnderWay() {
    let glyph = RotatingGlyphView(symbol: "chevron.down", size: 12, weight: .bold)
    glyph.frame = NSRect(x: 0, y: 0, width: 32, height: 32)
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(glyph)
    glyph.layoutSubtreeIfNeeded()
    glyph.setAngle(-.pi / 2, motion: .eased(10))
    glyph.tint = .black
    #expect(glyph.glyph.animation(forKey: RotatingGlyphView.turnKey) != nil)
    glyph.setAngle(0, motion: nil)
    #expect(glyph.glyph.animation(forKey: RotatingGlyphView.turnKey) == nil)
  }

  // MARK: ModelEffect

  @Observable
  final class Model {
    var shown = 0
    var other = 0
  }

  /// Lets the run loop's pending blocks run.
  private func turn() async {
    await withCheckedContinuation { continuation in
      RunLoop.main.perform(inModes: [.common]) {
        RunLoop.main.perform(inModes: [.common]) { continuation.resume() }
      }
    }
  }

  @Test func anEffectRunsOncePerTurnAfterAChange() async {
    let model = Model()
    var runs: [Int] = []
    let effect = ModelEffect { runs.append(model.shown) }
    #expect(runs == [0])
    model.shown = 1
    model.shown = 2
    // Not as the value changes: on a later turn, once.
    #expect(runs == [0])
    await turn()
    #expect(runs == [0, 2])
    model.other = 1
    await turn()
    #expect(runs == [0, 2])
    withExtendedLifetime(effect) {}
  }

  /// What an effect reads inside `untracked`, as the views it lays out read,
  /// doesn't run it again.
  @Test func anEffectDoesntFollowWhatItReadsUntracked() async {
    let model = Model()
    var runs = 0
    var acted = 0
    let effect = ModelEffect {
      _ = model.shown
      runs += 1
      ModelEffect.untracked {
        _ = model.other
        acted += 1
      }
    }
    // In the same turn, once the effect has read the model.
    #expect(acted == 1)
    var atOnce = false
    ModelEffect.untracked { atOnce = true }
    #expect(atOnce)
    model.other = 1
    await turn()
    #expect(runs == 1)
    model.shown = 1
    await turn()
    #expect(runs == 2)
    withExtendedLifetime(effect) {}
  }

  @Test func anEffectStopsWhenReleasedOrStopped() async {
    let model = Model()
    var runs = 0
    var effect: ModelEffect? = ModelEffect { _ = model.shown; runs += 1 }
    #expect(runs == 1)
    effect = nil
    model.shown = 1
    await turn()
    #expect(runs == 1)
    #expect(effect == nil)

    let stopped = ModelEffect { _ = model.shown; runs += 1 }
    #expect(runs == 2)
    model.shown = 2
    stopped.stop()
    await turn()
    #expect(runs == 2)
    stopped.start()
    #expect(runs == 3)
  }
}
