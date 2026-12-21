// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The recording dot (add-tab-recording-indicator D1 to D3): what shows it,
/// what it is, and its pulse; and its larger style on the tab switcher's
/// cards (add-switcher-recording-dot D1, D2).
@MainActor
struct RecordingDotTests {
  /// The camera, the microphone or being shared shows it, alone or with any
  /// other bit; screen capture, location and a blocked permission don't.
  @Test func theCameraOrTheMicrophoneRecords() {
    let bits: [TabIndicators] = [.camera, .microphone, .location, .screenCapture, .blockedPermission, .shared]
    for combination in 0..<(1 << bits.count) {
      var indicators: TabIndicators = []
      for (index, bit) in bits.enumerated() where combination & (1 << index) != 0 { indicators.insert(bit) }
      let expected = indicators.contains(.camera) || indicators.contains(.microphone) || indicators.contains(.shared)
      #expect(indicators.isRecording == expected, "\(indicators.rawValue)")
    }
  }

  /// An 8 pt white disc holding a 6 pt red core, in Arc's colours, with its
  /// label for VoiceOver, and no clicks of its own.
  @Test func itIsAWhiteDiscWithARedCore() throws {
    let dot = RecordingDotView()
    #expect(dot.intrinsicContentSize == NSSize(width: 8, height: 8))
    dot.frame = NSRect(x: 0, y: 0, width: 8, height: 8)
    dot.layoutSubtreeIfNeeded()
    let disc = try #require(dot.layer)
    #expect(disc.cornerRadius == 4)
    #expect(try srgb(disc.backgroundColor) == [255, 255, 255])
    #expect(dot.core.frame == CGRect(x: 1, y: 1, width: 6, height: 6))
    #expect(dot.core.cornerRadius == 3)
    #expect(try srgb(dot.core.backgroundColor) == [255, 27, 26])
    #expect(dot.accessibilityLabel() == "This tab is using your camera or microphone")
    #expect(dot.accessibilityIdentifier() == "clair.recordingDot")
    #expect(dot.accessibilityRole() == .image && dot.isAccessibilityElement())
    #expect(dot.tooltip.text == "This tab is using your camera or microphone")
    #expect(dot.hitTest(NSPoint(x: 4, y: 4)) == nil)
  }

  /// The same colours in Dark Mode.
  @Test func itsColoursDontFollowTheAppearance() throws {
    let dot = RecordingDotView()
    dot.appearance = NSAppearance(named: .darkAqua)
    dot.viewDidChangeEffectiveAppearance()
    #expect(try srgb(dot.layer?.backgroundColor) == [255, 255, 255])
    #expect(try srgb(dot.core.backgroundColor) == [255, 27, 26])
  }

  /// From whole to 0.36 and back in 1.5 s, slow at both ends, for ever.
  @Test func itPulsesAsArcsDoes() throws {
    let (window, dot) = shown(reducesMotion: false, at: 10)
    defer { window.close() }
    let pulse = try #require(dot.core.animation(forKey: RecordingDotView.pulseKey) as? CABasicAnimation)
    #expect(pulse.keyPath == "opacity")
    #expect(pulse.fromValue as? Float == 1 && pulse.toValue as? Float == 0.36)
    #expect(pulse.duration == 0.75 && pulse.autoreverses && pulse.repeatCount == .infinity)
    #expect(controlPoints(pulse.timingFunction) == controlPoints(CAMediaTimingFunction(name: .easeInEaseOut)))
    // Only the core: the ring stays still.
    #expect(dot.layer?.animationKeys() == nil)
  }

  /// Two dots shown at different times start their periods on the same
  /// beat, so they pulse together.
  @Test func dotsPulseTogether() throws {
    let (first, early) = shown(reducesMotion: false, at: 100.2)
    let (second, late) = shown(reducesMotion: false, at: 103.9)
    defer {
      first.close()
      second.close()
    }
    let starts = try [early, late].map { dot in
      let pulse = try #require(dot.core.animation(forKey: RecordingDotView.pulseKey))
      return dot.core.convertTime(pulse.beginTime, to: nil)
    }
    #expect(abs(starts[0] - 99) < 1e-6 && abs(starts[1] - 103.5) < 1e-6, "\(starts)")
    let beats = starts.map { $0 / RecordingDotView.period }
    #expect(beats.allSatisfy { abs($0 - $0.rounded()) < 1e-6 })
  }

  /// Under Reduce Motion the core stays whole, and the dot follows the
  /// setting as it changes.
  @Test func underReduceMotionItDoesntPulse() {
    var reduces = true
    let dot = RecordingDotView()
    dot.reducesMotion = { reduces }
    let window = host(dot)
    defer { window.close() }
    #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) == nil)
    #expect(dot.core.opacity == 1)
    reduces = false
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: NSWorkspace.shared)
    #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) != nil)
    reduces = true
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: NSWorkspace.shared)
    #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) == nil)
  }

  /// Out of a window it doesn't pulse.
  @Test func itPulsesOnlyInAWindow() {
    let (window, dot) = shown(reducesMotion: false, at: 10)
    #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) != nil)
    dot.removeFromSuperview()
    #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) == nil)
    window.close()
  }

  // MARK: The switcher's card's (add-switcher-recording-dot D1, D2)

  /// A 20 pt white disc holding a 14 pt red core, in the same colours and
  /// with the same label, and no clicks of its own.
  @Test func theCardsIsLarger() throws {
    let dot = RecordingDotView(style: .card)
    #expect(dot.intrinsicContentSize == NSSize(width: 20, height: 20))
    let window = host(dot)
    defer { window.close() }
    let disc = try #require(dot.layer)
    #expect(disc.cornerRadius == 10)
    #expect(try srgb(disc.backgroundColor) == [255, 255, 255])
    #expect(dot.core.frame == CGRect(x: 3, y: 3, width: 14, height: 14))
    #expect(dot.core.cornerRadius == 7)
    #expect(try srgb(dot.core.backgroundColor) == [255, 27, 26])
    #expect(dot.accessibilityLabel() == "This tab is using your camera or microphone")
    #expect(dot.hitTest(NSPoint(x: 10, y: 10)) == nil)
  }

  /// The card's disc casts a faint shadow downward, and its core a fainter,
  /// tighter one, each of its own circle and inside no mask; the sidebar's
  /// cast none.
  @Test func onlyTheCardsCastsShadows() throws {
    let card = RecordingDotView(style: .card), tab = RecordingDotView()
    let windows = [host(card), host(tab)]
    defer { windows.forEach { $0.close() } }
    let disc = try #require(card.layer)
    #expect(disc.shadowOpacity == 0.2 && disc.shadowRadius == 2)
    #expect(card.core.shadowOpacity == 0.12 && card.core.shadowRadius == 1)
    for layer in [disc, card.core] {
      #expect(layer.shadowOffset == CGSize(width: 0, height: 1))
      #expect(layer.shadowPath?.boundingBox == layer.bounds)
      #expect(!layer.masksToBounds)
    }
    for layer in [try #require(tab.layer), tab.core] {
      #expect(layer.shadowOpacity == 0 && layer.shadowPath == nil)
    }
    // Its ring's edge is as it was before the card's.
    #expect(tab.clipsToBounds)
  }

  /// The sidebar's follows the pointer for its tooltip; the card's has none,
  /// and tracks nothing.
  @Test func theCardsHasNoTooltip() {
    let card = RecordingDotView(style: .card), tab = RecordingDotView()
    let windows = [host(card), host(tab)]
    defer { windows.forEach { $0.close() } }
    for dot in [card, tab] {
      dot.updateTrackingAreas()
      dot.isHidden = true
      dot.isHidden = false
    }
    #expect(card.trackingAreas.isEmpty)
    #expect(!tab.trackingAreas.isEmpty)
  }

  /// A tab's two dots, which can show at once, pulse in step, and only their
  /// cores do.
  @Test func bothPulseInStep() throws {
    let (first, tab) = shown(reducesMotion: false, at: 100.2)
    let (second, card) = shown(.card, reducesMotion: false, at: 103.9)
    defer {
      first.close()
      second.close()
    }
    let pulses = try [tab, card].map { dot in
      try #require(dot.core.animation(forKey: RecordingDotView.pulseKey) as? CABasicAnimation)
    }
    #expect(pulses[1].keyPath == "opacity" && pulses[1].autoreverses && pulses[1].repeatCount == .infinity)
    #expect(pulses[0].duration == pulses[1].duration)
    #expect(pulses[0].fromValue as? Float == pulses[1].fromValue as? Float)
    #expect(pulses[0].toValue as? Float == pulses[1].toValue as? Float)
    #expect(controlPoints(pulses[0].timingFunction) == controlPoints(pulses[1].timingFunction))
    let starts = zip([tab, card], pulses).map { $0.core.convertTime($1.beginTime, to: nil) }
    let beats = (starts[1] - starts[0]) / RecordingDotView.period
    #expect(abs(beats - beats.rounded()) < 1e-6, "\(starts)")
    #expect(card.layer?.animationKeys() == nil)
  }

  /// Neither pulses under Reduce Motion: the core stays whole.
  @Test func neitherPulsesUnderReduceMotion() {
    for style in [RecordingDotView.Style.tab, .card] {
      let (window, dot) = shown(style, reducesMotion: true, at: 10)
      defer { window.close() }
      #expect(dot.core.animation(forKey: RecordingDotView.pulseKey) == nil)
      #expect(dot.core.opacity == 1)
    }
  }

  // MARK: Helpers

  private func shown(
    _ style: RecordingDotView.Style = .tab, reducesMotion: Bool, at time: CFTimeInterval
  ) -> (NSWindow, RecordingDotView) {
    let dot = RecordingDotView(style: style)
    dot.reducesMotion = { reducesMotion }
    dot.now = { time }
    return (host(dot), dot)
  }

  private func host(_ dot: RecordingDotView) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 20, height: 20), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
    window.contentView = content
    let size = dot.intrinsicContentSize
    dot.frame = NSRect(
      x: (20 - size.width) / 2, y: (20 - size.height) / 2, width: size.width, height: size.height)
    content.addSubview(dot)
    dot.layoutSubtreeIfNeeded()
    return window
  }

  private func controlPoints(_ function: CAMediaTimingFunction?) -> [Float] {
    guard let function else { return [] }
    return (1...2).flatMap { index in
      var point: [Float] = [0, 0]
      function.getControlPoint(at: index, values: &point)
      return point
    }
  }

  /// A colour's sRGB components, 0 to 255.
  private func srgb(_ color: CGColor?) throws -> [Int] {
    let color = try #require(color.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) })
    return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
  }
}
