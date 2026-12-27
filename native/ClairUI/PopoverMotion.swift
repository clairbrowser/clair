// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// How a popover grows in as it shows and shrinks back as it goes, as Arc's
/// do: transparent and at `startScale` of its size at first, easing out, and
/// back there easing in.
struct PopoverMotion: Equatable {
  var showDuration: TimeInterval
  var hideDuration: TimeInterval
  var startScale: CGFloat

  /// A closed folder's popover, out of the folder's row.
  static let folder = PopoverMotion(
    showDuration: Metrics.FolderPopover.showDuration, hideDuration: Metrics.FolderPopover.hideDuration,
    startScale: Metrics.FolderPopover.startScale)
  /// A popover that hangs from a button by its arrow, out of the arrow's
  /// tip: the plus menu's times and scale.
  static let arrow = PopoverMotion(
    showDuration: Metrics.PlusMenu.fade, hideDuration: Metrics.PlusMenu.fade, startScale: Metrics.PlusMenu.growFrom)

  /// How far the motion has gone `t` of its way through its time, 0 to 1:
  /// easing out as the popover shows, in as it goes.
  static func eased(_ t: Double, showing: Bool) -> CGFloat {
    let t = CGFloat(min(max(t, 0), 1))
    return showing ? 1 - pow(1 - t, 3) : t * t
  }

  /// The scale of a popover that has shown `shown` of the way.
  func scale(shown: CGFloat) -> CGFloat {
    startScale + (1 - startScale) * shown
  }

  /// The arrow's tip of a popover in `popover` that points at `anchor`, both
  /// in screen coordinates: the popover's nearest point to the anchor's
  /// middle, from the popover's bottom-leading corner.
  static func tip(of popover: NSRect, pointingAt anchor: NSRect) -> CGPoint {
    CGPoint(
      x: min(max(anchor.midX, popover.minX), popover.maxX) - popover.minX,
      y: min(max(anchor.midY, popover.minY), popover.maxY) - popover.minY)
  }
}

/// A popover growing in as it shows, or shrinking back as it goes, as in Arc:
/// its window's opacity and the scale of what's in `view` about `anchor`, a
/// frame at a time on the display link, with the window's shadow taken again
/// each frame so it follows the content's shape, which a Core Animation
/// transform alone wouldn't move. Its time starts at its first frame, so work
/// on the main thread before that doesn't cut it short.
@MainActor
final class PopoverAnimation: NSObject {
  let panel: NSWindow
  private let view: NSView
  private let motion: PopoverMotion
  private let anchor: CGPoint
  private let showing: Bool
  private let from: CGFloat
  private let duration: TimeInterval
  private var started: CFTimeInterval?
  private var link: CADisplayLink?
  /// Ends it should the display stop sending frames, as for a view whose
  /// window closed meanwhile: the link would hold it, and it the window.
  private var deadline: Timer?
  /// Runs once it has ended, not when it's stopped.
  var onEnd: (() -> Void)?
  /// How far the popover shows, from 0, transparent and small, to 1.
  private(set) var shown: CGFloat

  /// `anchor` is in the coordinates of `view`'s layer.
  init(
    _ motion: PopoverMotion, panel: NSWindow, view: NSView, anchor: CGPoint, showing: Bool, from: CGFloat
  ) {
    self.motion = motion
    self.panel = panel
    self.view = view
    self.anchor = anchor
    self.showing = showing
    self.from = from
    shown = from
    // What's left of the way, as when it goes before it has fully shown.
    let full = showing ? motion.showDuration : motion.hideDuration
    duration = full * Double(showing ? 1 - from : from)
  }

  /// Draws its first state, and follows the display from the next frame.
  func start() {
    apply(from)
    let link = view.displayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    self.link = link
    let deadline = Timer(timeInterval: duration + Self.slack, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated { self?.finishNow() }
    }
    RunLoop.main.add(deadline, forMode: .common)
    self.deadline = deadline
  }

  /// How long past its time it may go before the deadline ends it: well
  /// past a first frame the engine's work holds back.
  private static let slack: TimeInterval = 1

  /// Ends at once, as its last frame would: for tests, which can't time a
  /// frame against the run loop's other work.
  func finishNow() {
    guard link != nil else { return }
    end()
  }

  /// Stops where it is, without ending.
  func stop() {
    link?.invalidate()
    link = nil
    deadline?.invalidate()
    deadline = nil
  }

  @objc private func step(_ link: CADisplayLink) {
    let now = link.timestamp
    let started = self.started ?? now
    self.started = started
    let t = duration > 0 ? (now - started) / duration : 1
    guard t < 1 else {
      end()
      return
    }
    let eased = PopoverMotion.eased(t, showing: showing)
    apply(from + ((showing ? 1 : 0) - from) * eased)
  }

  private func end() {
    stop()
    apply(showing ? 1 : 0)
    onEnd?()
  }

  private func apply(_ shown: CGFloat) {
    self.shown = shown
    panel.alphaValue = shown
    if let layer = view.layer {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer.sublayerTransform = layer.scaling(motion.scale(shown: shown), about: anchor)
      CATransaction.commit()
    }
    panel.invalidateShadow()
  }
}
