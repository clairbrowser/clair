// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The button that comes in over the page's bottom-leading corner for a download to
/// land on while the sidebar, with its own downloads button, is hidden. It slides in
/// from the page's side, which cuts it off meanwhile, shows the glyph on its corner
/// once it has landed, and slides back out a moment later, unless the pointer is on
/// it. A click does what the downloads button's does.
///
/// `WindowOverlaysView` places it. It takes the clicks on its button alone.
final class DownloadLandingView: NSView {
  private typealias M = Metrics.DownloadLandingButton
  static let slideKey = "clair.slide"
  /// The room it slides in: the button's inset, the button, and its margin.
  static let side = M.inset + M.size + M.margin

  let button: IconButton
  /// The download's glyph, once one has landed.
  private let glyph = LandedGlyphView()
  /// What a click does.
  var onClick: () -> Void = {}
  /// It has left, and its owner takes it out of the window.
  var onLeft: () -> Void = {}
  /// Whether the button slides.
  var animated = true
  private(set) var isLeaving = false
  /// Whether the button is still on its way in: where it will be shows nothing yet.
  private var isEntering = false
  /// How many downloads are on their way to it, and how many have landed: it leaves
  /// a while after the last landing, whichever download started last.
  private var coming = 0
  private var landings = 0

  init() {
    button = IconButton(
      glyph: .symbol("arrow.down.circle", size: M.glyphSize, weight: Metrics.Footer.glyphWeight),
      size: NSSize(width: M.size, height: M.size))
    super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
    wantsLayer = true
    layer?.masksToBounds = true
    button.cornerRadius = M.cornerRadius
    button.hasHoverBackground = false
    button.dimsWhenInactive = false
    button.foreground = .white
    button.showsTooltip = false
    button.help = DownloadsButtonView.name
    button.setAccessibilityIdentifier("clair.downloadLanding")
    button.onClick = { [weak self] in self?.onClick() }
    glyph.isHidden = true
    let tile = TileView()
    addSubview(constrained: tile)
    addSubview(constrained: button)
    addSubview(constrained: glyph)
    NSLayoutConstraint.activate([
      button.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.inset),
      button.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -M.inset),
      tile.leadingAnchor.constraint(equalTo: button.leadingAnchor),
      tile.trailingAnchor.constraint(equalTo: button.trailingAnchor),
      tile.topAnchor.constraint(equalTo: button.topAnchor), tile.bottomAnchor.constraint(equalTo: button.bottomAnchor),
      glyph.centerXAnchor.constraint(equalTo: button.trailingAnchor, constant: -M.landedInset.width),
      glyph.centerYAnchor.constraint(equalTo: button.topAnchor, constant: M.landedInset.height),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }

  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === button && !isEntering && !isLeaving ? hit : nil
  }

  /// Where the glyph's centre lands, in window coordinates, once it's laid out.
  var landingPoint: CGPoint { convert(CGPoint(x: glyph.frame.midX, y: glyph.frame.midY), to: nil) }
  var showsLanded: Bool { !glyph.isHidden }

  /// Slides in, from the side its leading edge is on.
  func enter() {
    guard animated else { return }
    isEntering = true
    slide(from: -1, to: 0, timing: .easeOut)
    after(M.slideDuration) { [weak self] in self?.isEntering = false }
  }

  /// A download lands on it after `delay` seconds, and it leaves a while after the
  /// last one has.
  func land(after delay: TimeInterval, wait: @escaping (Duration) async -> Void) {
    coming += 1
    Task { [weak self] in
      await wait(.seconds(delay))
      guard let landing = self?.landed() else { return }
      await wait(.seconds(M.stay))
      while let self, self.coming == 0, self.landings == landing, !self.isLeaving {
        // Someone is about to click it.
        guard self.button.hover.isHovered else { return self.leave() }
        await wait(.seconds(M.stayUnderPointer))
      }
    }
  }

  /// A download is on the button. Returns which landing that is.
  private func landed() -> Int {
    coming -= 1
    landings += 1
    glyph.isHidden = false
    return landings
  }

  /// Slides out, and is gone.
  func leave() {
    guard !isLeaving else { return }
    isLeaving = true
    guard animated, window != nil else { return onLeft() }
    slide(from: 0, to: -1, timing: .easeIn)
    after(M.slideDuration) { [weak self] in self?.onLeft() }
  }

  /// By the clock: a window out of sight may never finish an animation.
  private func after(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
    let timer = Timer(timeInterval: delay, repeats: false) { _ in MainActor.assumeIsolated { action() } }
    RunLoop.main.add(timer, forMode: .common)
  }

  /// Moves all it holds across, by shares of its width.
  private func slide(from: CGFloat, to: CGFloat, timing: CAMediaTimingFunctionName) {
    guard animated, let layer else { return }
    let away = userInterfaceLayoutDirection == .rightToLeft ? -Self.side : Self.side
    let slide = CABasicAnimation(keyPath: "sublayerTransform.translation.x")
    slide.fromValue = from * away
    slide.toValue = to * away
    slide.duration = M.slideDuration
    slide.timingFunction = CAMediaTimingFunction(name: timing)
    slide.fillMode = .both
    slide.isRemovedOnCompletion = to == 0
    layer.add(slide, forKey: Self.slideKey)
  }

  /// The button's fill, the accent colour, with its shadow, which the button's own
  /// layer would cut off.
  private final class TileView: NSView {
    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      layer?.masksToBounds = false
      layer?.cornerRadius = M.cornerRadius
      layer?.cornerCurve = .continuous
      layer?.shadowOpacity = M.shadow.opacity
      layer?.shadowRadius = M.shadow.radius
      layer?.shadowOffset = .zero
      setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = NSColor.controlAccentColor.cgColor }
  }

  /// The download's glyph once it's on the button.
  private final class LandedGlyphView: NSView {
    /// The room the symbol's ink takes past its size.
    static let side = M.landedSize + 4

    override init(frame: NSRect) {
      super.init(frame: frame)
      setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
      DownloadGlyph.draw(size: M.landedSize, centredIn: bounds, glow: false, scale: window?.backingScaleFactor ?? 2)
    }
  }
}
