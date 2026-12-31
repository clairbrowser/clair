// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// The raised button of Clair's popovers.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct PopoverButtonTests {
  /// A tile, and a title's button at the width it asks for and stretched.
  @Test func itsLayoutIsSound() {
    expectSoundLayout(of: PopoverButton(symbol: "link", help: "Copy Link"), sizes: [PopoverButton.Metrics.tile])
    let titled = PopoverButton(title: "Open in Safari")
    #expect(titled.intrinsicContentSize.height == PopoverButton.Metrics.tile.height)
    expectSoundLayout(of: titled, sizes: [titled.intrinsicContentSize, NSSize(width: 300, height: 32)])
    let both = PopoverButton(symbol: "camera.viewfinder", title: "Capture Full Page")
    expectSoundLayout(of: both, sizes: [both.intrinsicContentSize, NSSize(width: 300, height: 32)])
  }

  /// A regression: in a row narrower than it asks for, a longer language's
  /// title reached the button's edges, its symbol first. It keeps its padding,
  /// and the title is cut short.
  @Test(arguments: [nil, "camera.viewfinder"])
  func aTitleTooLongKeepsItsPadding(symbol: String?) throws {
    let title = String(repeating: "Lange Beschriftung ", count: 3)
    let button = symbol.map { PopoverButton(symbol: $0, title: title) } ?? PopoverButton(title: title)
    expectSoundLayout(of: button, sizes: [NSSize(width: 216, height: 32)])
    button.widthAnchor.constraint(equalToConstant: 216).isActive = true
    button.layoutSubtreeIfNeeded()
    let content = try #require(button.face.subviews.last)
    let shown = content.alignmentRect(forFrame: content.frame)
    #expect(shown.minX == 12 && shown.maxX == 204, "\(shown)")
  }

  /// Under the pointer it lights and grows, a wide one's edges by as many
  /// points as a tile's, and with Reduce Motion it only lights. Without the
  /// pointer itself, whose tooltip is the app's one, which other suites read.
  @Test func itAnswersThePointer() throws {
    let wide = PopoverButton(title: "Open in Safari")
    wide.setFrameSize(NSSize(width: 192, height: 32))
    wide.layoutSubtreeIfNeeded()
    wide.reducesMotion = { false }
    wide.showHover(true)
    #expect(wide.face.isLit && wide.face.isGrown)
    let transform = try #require(wide.face.layer).sublayerTransform
    #expect(abs(transform.m11 - 1.005) < 0.0001 && abs(transform.m22 - 1.02) < 0.0001)
    wide.showHover(false)
    #expect(!wide.face.isLit && !wide.face.isGrown)
    #expect(CATransform3DIsIdentity(try #require(wide.face.layer).sublayerTransform))
    wide.reducesMotion = { true }
    wide.showHover(true)
    #expect(wide.face.isLit && !wide.face.isGrown)
  }

  /// VoiceOver reads each by its name, and only the tile, which shows no
  /// text, has a tooltip.
  @Test func itsNameIsRead() {
    let tile = PopoverButton(symbol: "link", help: "Copy Link"), titled = PopoverButton(title: "Open in Safari")
    #expect(tile.accessibilityLabel() == "Copy Link" && tile.showsTooltip)
    #expect(titled.accessibilityLabel() == "Open in Safari" && !titled.showsTooltip)
  }
}

/// Tab from a popover's content, which has the keyboard as the popover opens.
@MainActor
struct PopoverTabTests {
  private final class Control: NSView {
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }
  }

  private func press(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
        characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode))
  }

  /// Through the controls that show, however deep, round the ends, and back
  /// with Shift; any other key is left alone. Tab used to stay at the first.
  @Test func itGoesToTheControls() throws {
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
    let window = NSWindow(contentRect: content.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = content
    defer { window.close() }
    #expect(try !content.tabsThroughPopover(press(48)), "With no control, Tab went somewhere")
    let hidden = NSView(), row = NSView(), first = Control(), last = Control()
    hidden.isHidden = true
    hidden.addSubview(Control())
    row.addSubview(first)
    for view in [hidden, row, last] { content.addSubview(view) }
    #expect(try content.tabsThroughPopover(press(48)))
    #expect(window.firstResponder === first)
    #expect(try content.tabsThroughPopover(press(48)))
    #expect(window.firstResponder === last)
    #expect(try content.tabsThroughPopover(press(48)))
    #expect(window.firstResponder === first)
    #expect(try content.tabsThroughPopover(press(48, .shift)))
    #expect(window.firstResponder === last)
    #expect(try !content.tabsThroughPopover(press(53)))
    #expect(try !content.tabsThroughPopover(press(48, .control)))
    #expect(window.firstResponder === last)
  }
}
