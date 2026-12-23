// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

extension TabIndicators {
  /// Whether the page uses the camera, the microphone or both, or another
  /// page shares it, which shows the recording dot on its tab
  /// (add-tab-recording-indicator D2, show-shared-tab-as-arc D2). A page's
  /// own screen capture and location don't.
  var isRecording: Bool { !intersection([.camera, .microphone, .shared]).isEmpty }
}

/// The recording dot on a tab's row, a split's chip or a favorite's tile
/// (add-tab-recording-indicator D1, D3), and, larger, on a card of the tab
/// switcher (add-switcher-recording-dot D1), as in Arc: a white disc, the
/// view's own layer, holding a red core, a sublayer, whose opacity pulses
/// from 1 to 0.36 and back every 1.5 s, in phase with every other dot, and
/// stays whole under Reduce Motion. The colours are the same in Light and
/// Dark Mode.
///
/// It takes no clicks, so the row, chip, tile or card under it does. The
/// sidebar's shows its own tooltip, which `TooltipCenter` gives it over its
/// row's while the pointer is on it.
final class RecordingDotView: ElementView {
  /// What differs between the sidebar's dot and the switcher's.
  struct Style: Equatable {
    /// The disc's and the core's diameters.
    let size: CGFloat
    let coreSize: CGFloat
    /// The shadow the disc casts, and the fainter, tighter one the core casts
    /// on the disc, fitted to Arc's.
    let shadow: Shadow?
    let coreShadow: Shadow?
    let hasTooltip: Bool

    /// `y` is downward.
    struct Shadow: Equatable {
      let opacity: Float
      let radius: CGFloat
      let y: CGFloat
    }

    /// On a tab in the sidebar.
    static let tab = Style(size: 8, coreSize: 6, shadow: nil, coreShadow: nil, hasTooltip: true)
    /// On a card of the tab switcher.
    static let card = Style(
      size: 20, coreSize: 14, shadow: Shadow(opacity: 0.2, radius: 2, y: 1),
      coreShadow: Shadow(opacity: 0.12, radius: 1, y: 1), hasTooltip: false)
  }

  /// The sidebar's dot's size, which its rows make room for.
  static let size = Style.tab.size
  /// Arc's red, measured on a lossless screenshot, and its ring.
  static let red = NSColor(srgbRed: 255 / 255, green: 27 / 255, blue: 26 / 255, alpha: 1)
  static let ring = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
  /// The pulse: from whole to `faintest` and back, without a pause. The tab
  /// switcher's dot takes the same period, where Arc's takes 1.4 s, so that a
  /// tab's two dots pulse in step.
  static let period: CFTimeInterval = 1.5
  static let faintest: Float = 0.36
  static let pulseKey = "clair.recordingPulse"

  /// What its tooltip and VoiceOver say: of a tab that's shared, that alone.
  static func label(isShared: Bool) -> String {
    isShared ? sharedLabel : recordingLabel
  }

  private static var sharedLabel: String {
    String(
      localized: "This tab is being shared", bundle: #bundle,
      comment: """
        Tooltip of the pulsing red dot on a tab in the sidebar while another page, such as a video call, shares what \
        the tab shows, and what VoiceOver reads for it there and, after the tab's title, on the tab's card in the \
        switcher that Ctrl+Tab shows.
        """)
  }

  private static var recordingLabel: String {
    String(
      localized: "This tab is using your camera or microphone", bundle: #bundle,
      comment: """
        Tooltip of the pulsing red dot on a tab in the sidebar while its page uses the camera or the microphone, \
        and what VoiceOver reads for it there and, after the tab's title, on the tab's card in the switcher that \
        Ctrl+Tab shows.
        """)
  }

  let style: Style
  /// Whether it shows for a tab another page shares, which it then says.
  var isShared = false {
    didSet {
      guard isShared != oldValue else { return }
      setAccessibilityLabel(Self.label(isShared: isShared))
      // The one that shows changes with it.
      if style.hasTooltip, hover.isHovered { updateTooltip() }
    }
  }
  /// The red core, centred in the disc.
  let core = CALayer()
  /// Whether animations are left out, as under Reduce Motion; tests say.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The clock the pulse's phase is taken from, in media time; tests say.
  var now: () -> CFTimeInterval = CACurrentMediaTime
  private var displayOptions: NSObjectProtocol?
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateTooltip() }

  init(style: Style = .tab) {
    self.style = style
    super.init(.image, identifier: "clair.recordingDot")
    setAccessibilityLabel(Self.label(isShared: false))
    wantsLayer = true
    layer?.backgroundColor = Self.ring.cgColor
    layer?.cornerRadius = style.size / 2
    // AppKit clips a view whose own layer is rounded, and so its shadow. The
    // sidebar's stays clipped: without it, its ring's edge is drawn softer.
    if style.shadow != nil { clipsToBounds = false }
    core.backgroundColor = Self.red.cgColor
    core.cornerRadius = style.coreSize / 2
    layer?.addSublayer(core)
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    displayOptions = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.updatePulse() }
    }
  }

  isolated deinit {
    if let displayOptions { NSWorkspace.shared.notificationCenter.removeObserver(displayOptions) }
  }

  override var intrinsicContentSize: NSSize { NSSize(width: style.size, height: style.size) }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The core is a layer in the view's own bounds (adopt-idiomatic-appkit-window
  /// D6, rule 7). The shadows are set here too: AppKit clears one set on a
  /// view's own layer as the view is made.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    core.frame = CGRect(
      x: bounds.midX - style.coreSize / 2, y: bounds.midY - style.coreSize / 2, width: style.coreSize,
      height: style.coreSize)
    if let layer { cast(style.shadow, from: layer) }
    cast(style.coreShadow, from: core)
    CATransaction.commit()
  }

  /// The shadow of `layer`'s circle; none without `shadow`.
  private func cast(_ shadow: Style.Shadow?, from layer: CALayer) {
    guard let shadow else { return }
    layer.shadowColor = NSColor.black.cgColor
    layer.shadowOpacity = shadow.opacity
    layer.shadowRadius = shadow.radius
    layer.shadowOffset = CGSize(width: 0, height: shadow.y)
    layer.shadowPath = CGPath(ellipseIn: layer.bounds, transform: nil)
  }

  // MARK: The pulse

  /// Pulses while in a window and Reduce Motion is off; otherwise the core
  /// stays whole.
  func updatePulse() {
    guard window != nil, !reducesMotion() else {
      core.removeAnimation(forKey: Self.pulseKey)
      return
    }
    guard core.animation(forKey: Self.pulseKey) == nil else { return }
    core.add(Self.pulse(beginningAt: core.convertTime(Self.phaseStart(at: now()), from: nil)), forKey: Self.pulseKey)
  }

  /// The pulse, which starts at full red at `beginTime`.
  static func pulse(beginningAt beginTime: CFTimeInterval) -> CABasicAnimation {
    let pulse = CABasicAnimation(keyPath: "opacity")
    pulse.fromValue = Float(1)
    pulse.toValue = faintest
    pulse.duration = period / 2
    pulse.autoreverses = true
    pulse.repeatCount = .infinity
    pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    pulse.beginTime = beginTime
    pulse.isRemovedOnCompletion = false
    return pulse
  }

  /// The last start of a period at or before `time`, on a clock every dot
  /// shares, so a dot that appears later pulses with the others.
  static func phaseStart(at time: CFTimeInterval) -> CFTimeInterval {
    (time / period).rounded(.down) * period
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updatePulse()
    updateHover()
  }

  // MARK: The tooltip

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    updateHover()
  }

  override func viewDidHide() {
    super.viewDidHide()
    updateHover()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    updateHover()
  }

  /// Follows the pointer, for a style with a tooltip.
  private func updateHover() {
    if style.hasTooltip { hover.update() }
  }

  /// Its tooltip, while the pointer is on it, for a style that has one.
  var tooltip: Tooltip { Tooltip(text: Self.label(isShared: isShared)) }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(isOver: hover.isHovered, self, tooltip: hover.isHovered ? tooltip : nil)
  }
}
