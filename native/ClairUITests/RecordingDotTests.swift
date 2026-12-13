// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The recording dot (add-tab-recording-indicator D1 to D3): what shows it,
/// what it is, and its pulse.
@MainActor
struct RecordingDotTests {
  /// The camera or the microphone shows it, alone or with any other bit;
  /// screen capture, location and a blocked permission don't.
  @Test func theCameraOrTheMicrophoneRecords() {
    let bits: [TabIndicators] = [.camera, .microphone, .location, .screenCapture, .blockedPermission]
    for combination in 0..<(1 << bits.count) {
      var indicators: TabIndicators = []
      for (index, bit) in bits.enumerated() where combination & (1 << index) != 0 { indicators.insert(bit) }
      let expected = indicators.contains(.camera) || indicators.contains(.microphone)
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

  // MARK: Helpers

  private func shown(reducesMotion: Bool, at time: CFTimeInterval) -> (NSWindow, RecordingDotView) {
    let dot = RecordingDotView()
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
    dot.frame = NSRect(x: 6, y: 6, width: 8, height: 8)
    content.addSubview(dot)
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
