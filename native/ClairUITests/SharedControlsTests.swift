// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import Testing

@testable import ClairUI

/// The shared pieces new window code is built from
/// (adopt-idiomatic-appkit-window D8, D9).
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

  @Test func aSymbolHasItsOwnSize() {
    let symbol = NSImageView.symbol("plus", size: 18, weight: .medium)
    let size = symbol.intrinsicContentSize
    #expect(size.width > 10 && size.width < 30)
    #expect(size.height > 10 && size.height < 30)
    #expect(!symbol.translatesAutoresizingMaskIntoConstraints)
    #expect(symbol.contentCompressionResistancePriority(for: .horizontal) > NSTextField.label("").contentCompressionResistancePriority(for: .horizontal))
    #expect(!symbol.isAccessibilityElement())
  }

  @Test func aConstrainedSubviewHasNoAutoresizingConstraints() {
    let container = NSView(), first = NSView(), second = NSView()
    container.addSubview(constrained: first)
    container.addSubview(constrained: second, positioned: .below, relativeTo: first)
    #expect(container.subviews == [second, first])
    #expect(!first.translatesAutoresizingMaskIntoConstraints)
    #expect(!second.translatesAutoresizingMaskIntoConstraints)
  }

  // MARK: IconButton

  private let size = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular)

  @Test func anIconButtonIsItsDesignsSize() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    #expect(button.intrinsicContentSize == size)
    #expect(!button.translatesAutoresizingMaskIntoConstraints)
    button.buttonSize = NSSize(width: 28, height: 28)
    #expect(button.intrinsicContentSize == NSSize(width: 28, height: 28))
  }

  /// What VoiceOver and the runtime suite read of it is what they read of
  /// `IconButtonView`.
  @Test func anIconButtonReadsAsTheOldOneDid() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    let old = IconButtonView(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    for view in [button, old] as [NSView] { view.setAccessibilityIdentifier("clair.test") }
    button.help = "New"
    old.help = "New"
    for isEnabled in [true, false] {
      button.isEnabled = isEnabled
      old.isEnabled = isEnabled
      #expect(button.isAccessibilityElement() == old.isAccessibilityElement())
      #expect(button.accessibilityRole() == old.accessibilityRole())
      #expect(button.accessibilityLabel() == old.accessibilityLabel())
      #expect(button.isAccessibilityEnabled() == old.isAccessibilityEnabled())
      #expect(button.accessibilityIdentifier() == old.accessibilityIdentifier())
      #expect(button.accessibilityChildren()?.isEmpty ?? true)
    }
    button.accessibilityText = "Expand Peek into a tab"
    #expect(button.accessibilityLabel() == "Expand Peek into a tab")
  }

  @Test func aMenuIconButtonReadsAsTheOldOneDid() {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    let old = IconMenuButtonView(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    button.help = "New"
    old.help = "New"
    button.makeMenu = { nil }
    #expect(button.accessibilityRole() == old.accessibilityRole())
    #expect(button.accessibilityLabel() ?? "" == old.accessibilityLabel() ?? "")
    #expect(button.accessibilityTitle() == old.accessibilityTitle())
  }

  @Test func anIconButtonSendsItsActionOnAClick() throws {
    let button = IconButton(glyph: .symbol("plus", size: 18, weight: .medium), size: size)
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(button)
    button.frame = NSRect(origin: NSPoint(x: 10, y: 10), size: size)
    window.orderFront(nil)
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
    NSApp.postEvent(try mouse(.leftMouseUp), atStart: false)
    button.mouseDown(with: try mouse(.leftMouseDown))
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
    #expect(button.contentTintColor == .secondaryLabelColor)
    button.isWindowKey = false
    #expect(button.contentTintColor == .tertiaryLabelColor)
    button.dimsWhenInactive = false
    #expect(button.contentTintColor == .secondaryLabelColor)
    button.isEnabled = false
    #expect(button.contentTintColor == .tertiaryLabelColor)
    #expect(button.alphaValue == IconButton.disabledOpacity)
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
