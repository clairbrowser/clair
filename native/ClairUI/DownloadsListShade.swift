// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Clears what's behind the open downloads list: the tab list, which fades out over
/// `Metrics.DownloadsList.shadeHeight` above the rows, and what stands between it and
/// the footer, the media player and the update banner. What's behind goes as the list
/// opens, and comes back once its rows have gone.
///
/// The tab list is masked rather than dimmed, so that its top stays as it is; the mask
/// is there only while it's needed. The others are hidden once they've faded, out of
/// the pointer's and VoiceOver's sight, keeping their places.
final class DownloadsListShade {
  private typealias M = Metrics.DownloadsList
  static let fadeKey = "clair.downloadsShade"

  private weak var tabs: NSView?
  private let mask = CAGradientLayer()
  private var others: [NSView] = []
  private var isOn = false
  private var ending: Timer?

  init(tabs: NSView) {
    self.tabs = tabs
    mask.colors = Self.colors(isOn: false)
  }

  isolated deinit { ending?.invalidate() }

  /// Clears what's behind the list, or brings it back: `others` are what the
  /// sidebar shows between the tab list and the footer now.
  func show(_ isOn: Bool, others: [NSView], animated: Bool) {
    guard isOn != self.isOn else {
      // One that came meanwhile, as a new banner.
      if isOn {
        for view in others where !self.others.contains(view) { view.isHidden = true }
        self.others = others
      }
      return
    }
    self.isOn = isOn
    ending?.invalidate()
    ending = nil
    let from = mask.presentation()?.colors ?? mask.colors
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    mask.colors = Self.colors(isOn: isOn)
    if tabs?.layer?.mask !== mask { tabs?.layer?.mask = mask }
    CATransaction.commit()
    let shown = isOn ? others : self.others
    self.others = others
    if !isOn { for view in shown { view.isHidden = false } }
    guard animated else {
      mask.removeAnimation(forKey: Self.fadeKey)
      for view in shown { view.layer?.removeAnimation(forKey: Self.fadeKey) }
      end()
      return
    }
    mask.add(fade("colors", from: from, to: mask.colors, on: mask), forKey: Self.fadeKey)
    for view in shown {
      guard let layer = view.layer else { continue }
      // An animation alone, held at its end: the views' own opacity is theirs.
      let now = layer.animation(forKey: Self.fadeKey) == nil ? nil : layer.presentation()?.opacity
      let whole = Float(view.alphaValue)
      let animation = fade("opacity", from: now ?? (isOn ? whole : 0), to: isOn ? 0 : whole, on: layer)
      animation.fillMode = .both
      animation.isRemovedOnCompletion = false
      layer.add(animation, forKey: Self.fadeKey)
    }
    // By the clock: a window out of sight may never finish the animation.
    let delay = isOn ? M.shadeOpenDuration : M.shadeCloseDelay + M.shadeCloseDuration
    let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated { self?.end() }
    }
    RunLoop.main.add(timer, forMode: .common)
    ending = timer
  }

  private func end() {
    ending = nil
    for view in others where isOn { view.isHidden = true }
    for view in others { view.layer?.removeAnimation(forKey: Self.fadeKey) }
    if !isOn, tabs?.layer?.mask === mask { tabs?.layer?.mask = nil }
  }

  private func fade(_ keyPath: String, from: Any?, to: Any?, on layer: CALayer) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.fromValue = from
    animation.toValue = to
    animation.duration = isOn ? M.shadeOpenDuration : M.shadeCloseDuration
    animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + (isOn ? 0 : M.shadeCloseDelay)
    animation.fillMode = .backwards
    return animation
  }

  /// Opaque where the tabs show: all of the mask, or down to the list, fading out
  /// between its two middle stops.
  private static func colors(isOn: Bool) -> [CGColor] {
    let behind = isOn ? CGColor(gray: 0, alpha: 0) : .black
    return [.black, .black, behind, behind]
  }

  /// Places the mask over the tab list, clear from `listTop` down, in the tab
  /// list's coordinates, which run down.
  func place(listTop: CGFloat) {
    guard let tabs, let layer = tabs.layer else { return }
    let bounds = tabs.bounds
    guard bounds.height > 0 else { return }
    let clear = min(1, max(0, listTop / bounds.height))
    let fade = min(clear, max(0, (listTop - M.shadeHeight) / bounds.height))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    mask.frame = bounds
    let isFlipped = layer.contentsAreFlipped()
    mask.startPoint = CGPoint(x: 0.5, y: isFlipped ? 0 : 1)
    mask.endPoint = CGPoint(x: 0.5, y: isFlipped ? 1 : 0)
    mask.locations = [0, fade as NSNumber, clear as NSNumber, 1]
    CATransaction.commit()
  }
}
