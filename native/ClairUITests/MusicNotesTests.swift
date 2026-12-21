// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// The music notes (add-sidebar-media-player D7): what they do in a period,
/// when they show, and that they're nothing to the mouse or to VoiceOver.
@MainActor
struct MusicNotesTests {
  /// A notes view in a window, playing.
  private func shown(reducesMotion: Bool, at time: CFTimeInterval = 10) -> (NSWindow, MusicNotesView) {
    let notes = MusicNotesView()
    notes.reducesMotion = { reducesMotion }
    notes.now = { time }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(notes)
    notes.frame = NSRect(origin: .zero, size: notes.intrinsicContentSize)
    notes.isPlaying = true
    return (window, notes)
  }

  /// A single note, then a beamed pair, one every 0.8 s: each is there
  /// almost at once, rises 9 pt as it fades, and is clear for the rest of
  /// the period, for ever.
  @Test func theNotesRiseInTurns() throws {
    let motion = MusicNotesView.motion
    #expect(MusicNotesView.symbols == ["music.note", "music.quarternote.3"])
    #expect(motion.period == 1.6)
    for (index, turn) in [(0, [0, 0.03, 0.28]), (1, [0.5, 0.53, 0.78])] {
      let group = MusicNotesView.animation(forNote: index, beginningAt: 4)
      #expect(group.duration == motion.period && group.repeatCount == .infinity && group.beginTime == 4)
      let parts = try #require(group.animations as? [CAKeyframeAnimation])
      #expect(parts.map(\.keyPath) == ["position.y", "position.x", "opacity"])
      for part in parts {
        let times = try #require(part.keyTimes?.map(\.doubleValue))
        #expect(zip(times, [0] + turn + [1]).allSatisfy { abs($0 - $1) < 1e-9 })
      }
      // Up is negative in a flipped view; nothing shows outside its turn.
      #expect(parts[0].values as? [CGFloat] == [0, 0, -1, -9, 0])
      #expect(parts[1].values as? [CGFloat] == [0, 0, 0, 1.5, 0])
      #expect(parts[2].values as? [Float] == [0, 0, 0.85, 0, 0])
      #expect(parts[0].isAdditive && parts[1].isAdditive && !parts[2].isAdditive)
    }
    // On a favorite's tile they drift the other way.
    let leading = MusicNotesView.animation(forNote: 0, driftsToLeading: true, beginningAt: 0)
    #expect((leading.animations?[1] as? CAKeyframeAnimation)?.values as? [CGFloat] == [0, 0, 0, -1.5, 0])
  }

  /// Every notes view starts its period on the same clock.
  @Test func theNotesShareAPhase() {
    #expect(abs(MusicNotesView.phaseStart(at: 10.7) - 9.6) < 1e-9)
    #expect(abs(MusicNotesView.phaseStart(at: 11.1) - 9.6) < 1e-9)
    #expect(abs(MusicNotesView.phaseStart(at: 11.3) - 11.2) < 1e-9)
  }

  /// They rise while playing in a window, and stop, with nothing left
  /// showing, when the media pauses.
  @Test func theyRiseOnlyWhilePlaying() {
    let (window, notes) = shown(reducesMotion: false)
    defer { window.close() }
    #expect(notes.isAnimating)
    #expect(notes.glyphs.allSatisfy { $0.animation(forKey: MusicNotesView.animationKey) != nil })
    notes.isPlaying = false
    #expect(!notes.isAnimating)
    // At rest a glyph is clear.
    #expect(notes.glyphs.allSatisfy { $0.opacity == 0 })
  }

  /// With Reduce Motion nothing shows, and the setting is followed as it
  /// changes.
  @Test func nothingShowsUnderReduceMotion() {
    var reduces = true
    let (window, notes) = shown(reducesMotion: false)
    defer { window.close() }
    notes.reducesMotion = { reduces }
    #expect(!notes.isAnimating && notes.glyphs.allSatisfy { $0.opacity == 0 })
    reduces = false
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    #expect(notes.isAnimating)
  }

  @Test func theyTakeNoClicksAndVoiceOverSkipsThem() {
    let (window, notes) = shown(reducesMotion: false)
    defer { window.close() }
    #expect(notes.hitTest(NSPoint(x: notes.frame.midX, y: notes.frame.midY)) == nil)
    #expect(!notes.isAccessibilityElement())
    #expect((notes.accessibilityChildren() ?? []).isEmpty)
  }
}
