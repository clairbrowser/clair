// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

extension TabIndicators {
  /// Whether the page uses the camera, the microphone or both, which shows
  /// the recording dot on its tab (add-tab-recording-indicator D2). Screen
  /// capture and location don't.
  var isRecording: Bool { !intersection([.camera, .microphone]).isEmpty }
}

/// The recording dot on a tab's row, a split's chip or a favorite's tile, as
/// in Arc (add-tab-recording-indicator D1, D3): an 8 pt white disc, the
/// view's own layer, holding a 6 pt red core, a sublayer, whose opacity
/// pulses from 1 to 0.36 and back every 1.5 s, in phase with every other
/// dot, and stays whole under Reduce Motion. The colours are the same in
/// Light and Dark Mode.
///
/// It takes no clicks, so the row, chip or tile under it does, and shows its
/// own tooltip, which `TooltipCenter` gives it over its row's while the
/// pointer is on it.
final class RecordingDotView: ElementView {
  static let size: CGFloat = 8
  static let coreSize: CGFloat = 6
  /// Arc's red, measured on a lossless screenshot, and its ring.
  static let red = NSColor(srgbRed: 255 / 255, green: 27 / 255, blue: 26 / 255, alpha: 1)
  static let ring = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
  /// The pulse: from whole to `faintest` and back, without a pause.
  static let period: CFTimeInterval = 1.5
  static let faintest: Float = 0.36
  static let pulseKey = "clair.recordingPulse"

  /// What its tooltip and VoiceOver say.
  static var label: String {
    String(
      localized: "This tab is using your camera or microphone", bundle: #bundle,
      comment: """
        Tooltip of the pulsing red dot on a tab in the sidebar while its page uses the camera or the microphone, \
        and what VoiceOver reads for it.
        """)
  }

  /// The red core, centred in the disc.
  let core = CALayer()
  /// Whether animations are left out, as under Reduce Motion; tests say.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The clock the pulse's phase is taken from, in media time; tests say.
  var now: () -> CFTimeInterval = CACurrentMediaTime
  private var displayOptions: NSObjectProtocol?
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateTooltip() }

  init() {
    super.init(.image, identifier: "clair.recordingDot")
    setAccessibilityLabel(Self.label)
    wantsLayer = true
    layer?.backgroundColor = Self.ring.cgColor
    layer?.cornerRadius = Self.size / 2
    core.backgroundColor = Self.red.cgColor
    core.cornerRadius = Self.coreSize / 2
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

  override var intrinsicContentSize: NSSize { NSSize(width: Self.size, height: Self.size) }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The core is a layer in the view's own bounds (adopt-idiomatic-appkit-window
  /// D6, rule 7).
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    core.frame = CGRect(
      x: bounds.midX - Self.coreSize / 2, y: bounds.midY - Self.coreSize / 2, width: Self.coreSize,
      height: Self.coreSize)
    CATransaction.commit()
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
    hover.update()
  }

  // MARK: The tooltip

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  /// Its tooltip, while the pointer is on it.
  var tooltip: Tooltip { Tooltip(text: Self.label) }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(isOver: hover.isHovered, self, tooltip: hover.isHovered ? tooltip : nil)
  }
}
