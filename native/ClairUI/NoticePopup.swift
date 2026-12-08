// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation

/// Arc's popup in the card's top-trailing corner (design D18): "Copied
/// Current URL" with a share button, the full-screen and hidden-cursor
/// notices, and the zoom level. It springs in from its top centre and
/// shrinks back there.
struct Notice: Equatable, Identifiable {
  let id = UUID()
  var text: String
  /// The URL the share button shares, or nil for no share button.
  var shareURL: URL?
  var identifier: String
}

/// What the popup shows, and whether it's in (for its animation).
@MainActor
@Observable
final class NoticeState {
  private(set) var notice: Notice?
  private(set) var isShown = false
  @ObservationIgnored private var hiding: Task<Void, Never>?

  /// Every notice's time (arc-popup-notices D6): Arc keeps "Copied Current
  /// URL" up for about 5 s.
  static let duration: Duration = .seconds(5)
  /// Arc's: in with a slight overshoot in about 0.2 s, out in about 0.17 s
  /// (migrate-window-to-appkit D6).
  static let showResponse: TimeInterval = 0.28
  static let showDamping: CGFloat = 0.72
  static let hideDuration: TimeInterval = 0.17
  /// How long the popup stays in the window after it starts to leave: the
  /// way out, and a margin.
  static let removalDelay: Duration = .milliseconds(200)

  /// Waits out a notice's time; tests replace it so they don't depend on the
  /// clock.
  @ObservationIgnored var wait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  /// Shows `notice`, replacing any other, and hides it after `duration`. A
  /// notice that replaces a shown one takes its place without moving; any
  /// other springs in, from where a leaving one has got to.
  func show(_ notice: Notice) {
    hiding?.cancel()
    hiding = nil
    self.notice = notice
    isShown = true
    let wait = wait
    hiding = Task { [weak self] in
      await wait(Self.duration)
      guard !Task.isCancelled, let self, self.notice?.id == notice.id else { return }
      self.hide()
    }
  }

  /// Shrinks the popup away, then removes it.
  func hide() {
    hiding?.cancel()
    hiding = nil
    guard let notice else { return }
    isShown = false
    Task { [weak self] in
      try? await Task.sleep(for: Self.removalDelay)
      guard let self, self.notice?.id == notice.id, !self.isShown else { return }
      self.notice = nil
    }
  }
}

/// The popup, measured from Arc: 46 pt high with a 12 pt corner radius, the
/// text 14 pt semibold 13 pt in, and a 31 pt share button 8 pt from the end.
/// Arc tints it with the Space's colour; Clair with the accent colour.
///
/// It stays in the window, empty and without a size, while no notice shows,
/// so that it keeps observing the state (migrate-window-to-appkit D15). A
/// margin around the popup, for its shadow, takes no clicks.
final class NoticePopupView: ElementView {
  /// Room around the popup for its shadow.
  static let margin: CGFloat = 12

  let state: NoticeState
  /// Shares the notice's URL, from the share button.
  var share: ((URL) -> Void)?

  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  private(set) var bubble: NoticeBubbleView?
  /// Whether the bubble was last shown or sent away.
  private var bubbleIsShown = false

  init(state: NoticeState) {
    self.state = state
    super.init(.group, identifier: "")
    // A group for VoiceOver only while it holds the popup.
    setAccessibilityElement(false)
  }

  /// The view's size: the popup's and its margin, or none without a notice.
  func size() -> CGSize {
    guard let bubble else { return .zero }
    let size = bubble.size
    return CGSize(width: size.width + 2 * Self.margin, height: size.height + 2 * Self.margin)
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  private func update() {
    let notice = state.notice, isShown = state.isShown
    guard let notice else {
      bubble?.removeFromSuperview()
      bubble = nil
      bubbleIsShown = false
      setAccessibilityElement(false)
      superview?.needsLayout = true
      return
    }
    if let bubble {
      if bubble.notice.id != notice.id {
        bubble.notice = notice
        superview?.needsLayout = true
      }
    } else {
      let bubble = NoticeBubbleView(notice: notice)
      bubble.onShare = { [weak self] url in self?.share?(url) }
      addSubview(bubble)
      setAccessibilityElement(true)
      self.bubble = bubble
      bubbleIsShown = false
      superview?.needsLayout = true
    }
    guard let bubble, isShown != bubbleIsShown else { return }
    bubbleIsShown = isShown
    // The popup's place, before it springs from its top centre.
    superview?.layoutSubtreeIfNeeded()
    layoutSubtreeIfNeeded()
    if isShown {
      bubble.springIn()
    } else {
      bubble.shrinkAway()
    }
  }

  override func layout() {
    super.layout()
    guard let bubble else { return }
    bubble.frame = CGRect(origin: CGPoint(x: Self.margin, y: Self.margin), size: bubble.size)
  }

  /// The margin takes no clicks; the popup takes them all.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let superview, bubble != nil else { return nil }
    let local = convert(point, from: superview)
    guard bounds.insetBy(dx: Self.margin, dy: Self.margin).contains(local) else { return nil }
    return super.hitTest(point)
  }

  /// Marks a bare "Esc" as a key labelled "esc", as Arc labels it
  /// (arc-popup-notices D2), so the text never says it as well as the key
  /// cap: "To exit full screen, press Esc" reads as "…press [esc]".
  static func markingKeys(in text: String) -> String {
    guard !text.contains("|") else { return text }
    return text.replacingOccurrences(of: #"\bEsc\b"#, with: "|esc|", options: .regularExpression)
  }

  /// A part of a notice's message: words, or a key drawn as a key cap.
  enum Part: Equatable {
    case text(String)
    case key(String)
  }

  /// The parts of a notice's text, in order: its words, and its keys marked
  /// as "|esc|". Words are trimmed, and empty ones left out.
  static func parts(of text: String) -> [Part] {
    markingKeys(in: text).components(separatedBy: "|").enumerated().compactMap { index, part in
      if index % 2 == 1 { return .key(part) }
      let words = part.trimmingCharacters(in: .whitespaces)
      return words.isEmpty ? nil : .text(words)
    }
  }
}

/// The popup itself: its tinted gradient with a hairline and a shadow, the
/// message and the share button.
final class NoticeBubbleView: ElementView {
  enum Metrics {
    static let height: CGFloat = 46
    static let cornerRadius: CGFloat = 12
    static let leading: CGFloat = 13
    static let trailing: CGFloat = 13
    /// The gap after the message, and the share button's room at the end.
    static let spacing: CGFloat = 13
    static let shareTrailing: CGFloat = 8
    /// The gap between the message's words and its keys.
    static let partSpacing: CGFloat = 4
    static let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
    static let borderWidth: CGFloat = 0.5
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.18, 8, 3)
    /// How small it is where it springs from and shrinks to.
    static let startScale: CGFloat = 0.1
  }

  var notice: Notice {
    didSet { if notice != oldValue { showContent() } }
  }
  var onShare: ((URL) -> Void)?

  /// The fill's shadow, the gradient, and the hairline over it with a shadow
  /// of its own: the shadow falls from the fill and the hairline each, so
  /// the hairline's shades the fill.
  private let shadowLayer = CALayer()
  private let gradient = CAGradientLayer()
  private let stroke = CALayer()
  /// The message, which VoiceOver reads as one text.
  private let message = ElementView(.staticText, identifier: "")
  private var parts: [NSView] = []
  private let shareButton = NoticeShareButton()

  init(notice: Notice) {
    self.notice = notice
    super.init(.group, identifier: "")
    wantsLayer = true
    layer?.masksToBounds = false
    for shadow in [shadowLayer, stroke] {
      shadow.shadowColor = NSColor.black.cgColor
      shadow.shadowOpacity = Metrics.shadow.opacity
      shadow.shadowRadius = Metrics.shadow.radius
      shadow.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
    }
    layer?.addSublayer(shadowLayer)
    for shape in [gradient, stroke] {
      shape.cornerRadius = Metrics.cornerRadius
      shape.cornerCurve = .continuous
    }
    gradient.masksToBounds = true
    stroke.borderWidth = Metrics.borderWidth
    layer?.addSublayer(gradient)
    layer?.addSublayer(stroke)
    addSubview(message)
    shareButton.onClick = { [weak self] in
      guard let self, let url = self.notice.shareURL else { return }
      self.onShare?(url)
    }
    addSubview(shareButton)
    showContent()
    updateColors()
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The popup's size, for its notice.
  var size: CGSize { Self.size(of: notice, scale: window?.backingScaleFactor ?? 2) }

  static func size(of notice: Notice, scale: CGFloat = 2) -> CGSize {
    let message = messageSize(NoticePopupView.parts(of: notice.text), scale: scale)
    let end =
      notice.shareURL == nil
      ? Metrics.trailing : Metrics.spacing + NoticeShareButton.size.width + Metrics.shareTrailing
    return CGSize(width: Metrics.leading + message.width + end, height: Metrics.height)
  }

  private static func partSize(_ part: NoticePopupView.Part, scale: CGFloat) -> CGSize {
    switch part {
    case .text(let words): TextSize.of(words, font: Metrics.font, scale: scale)
    case .key(let key): KeyCapView.size(for: key, scale: scale)
    }
  }

  private static func messageSize(_ parts: [NoticePopupView.Part], scale: CGFloat) -> CGSize {
    let sizes = parts.map { partSize($0, scale: scale) }
    let width = sizes.map(\.width).reduce(0, +) + Metrics.partSpacing * CGFloat(max(0, sizes.count - 1))
    return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
  }

  private func showContent() {
    parts.forEach { $0.removeFromSuperview() }
    parts = NoticePopupView.parts(of: notice.text).map { part in
      switch part {
      case .text(let words):
        let label = TextLabel(words, font: Metrics.font, color: Self.textColor)
        label.setAccessibilityElement(false)
        return label
      case .key(let key):
        return KeyCapView(key: key)
      }
    }
    parts.forEach(message.addSubview)
    message.setAccessibilityIdentifier(notice.identifier)
    message.setAccessibilityValue(notice.text.replacingOccurrences(of: "|", with: ""))
    // A press on Share for the notice before doesn't share this one's page.
    shareButton.cancelPress()
    shareButton.isHidden = notice.shareURL == nil
    needsLayout = true
  }

  /// White in Dark Mode, the label colour in Light Mode.
  static let textColor = NSColor(name: nil) { $0.isDark ? .white : .labelColor }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  /// Arc's tinted gradient: in Dark Mode the accent mixed into deep grey,
  /// not black, about (54, 77, 122) to (42, 62, 101); in Light Mode into the
  /// window's background.
  private func updateColors() {
    let accent = OverlayStyle.accentColor
    let isDark = effectiveAppearance.isDark
    let top =
      isDark
      ? NSColor.sRGBGrey(0.17).mix(with: accent, by: 0.24) : OverlayStyle.backgroundColor.mix(with: accent, by: 0.18)
    let bottom =
      isDark
      ? NSColor.sRGBGrey(0.13).mix(with: accent, by: 0.22) : OverlayStyle.backgroundColor.mix(with: accent, by: 0.26)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      gradient.colors = [top.cgColor, bottom.cgColor]
      stroke.borderColor = NSColor.labelColor.faded(by: 0.12).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    gradient.frame = bounds
    stroke.frame = bounds
    shadowLayer.frame = bounds
    shadowLayer.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: Metrics.cornerRadius)
    CATransaction.commit()
    let scale = window?.backingScaleFactor ?? 2
    let partSizes = NoticePopupView.parts(of: notice.text).map { Self.partSize($0, scale: scale) }
    let messageSize = Self.messageSize(NoticePopupView.parts(of: notice.text), scale: scale)
    // Each placed on its own on the window's pixels, from where the row puts
    // it, so its edges and glyphs stay on the pixel grid.
    let messageRect = CGRect(
      x: Metrics.leading, y: (Metrics.height - messageSize.height) / 2, width: messageSize.width,
      height: messageSize.height)
    message.frame = onPixels(messageRect)
    var x: CGFloat = 0
    for (view, size) in zip(parts, partSizes) {
      let rect = CGRect(
        x: messageRect.minX + x, y: messageRect.minY + (messageSize.height - size.height) / 2, width: size.width,
        height: size.height)
      let placed = onPixels(rect)
      view.frame = placed.offsetBy(dx: -message.frame.minX, dy: -message.frame.minY)
      x += size.width + Metrics.partSpacing
    }
    let button = NoticeShareButton.size
    shareButton.frame = onPixels(
      CGRect(
        x: messageRect.maxX + Metrics.spacing, y: (Metrics.height - button.height) / 2, width: button.width,
        height: button.height))
  }

  // MARK: Animation (migrate-window-to-appkit D6)

  /// The transform that shrinks the popup to `scale` about its top centre.
  private func shrunk(_ scale: CGFloat) -> CATransform3D {
    guard let layer else { return CATransform3DIdentity }
    let point = CGPoint(x: frame.midX, y: frame.minY)
    let dx = (1 - scale) * (point.x - layer.position.x)
    let dy = (1 - scale) * (point.y - layer.position.y)
    return CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1), CATransform3DMakeTranslation(dx, dy, 0))
  }

  /// Springs in from its top centre, or from where it's got to on its way
  /// out.
  func springIn() {
    guard let layer else { return }
    let presentation = layer.presentation()
    let leaving = layer.animation(forKey: "noticeOut") != nil
    let fromTransform = leaving ? presentation?.transform ?? shrunk(Metrics.startScale) : shrunk(Metrics.startScale)
    let fromOpacity = leaving ? presentation?.opacity ?? 0 : 0
    layer.removeAllAnimations()
    let response = NoticeState.showResponse, damping = NoticeState.showDamping
    for (key, from, to) in [
      ("transform", NSValue(caTransform3D: fromTransform), NSValue(caTransform3D: CATransform3DIdentity)),
      ("opacity", NSNumber(value: fromOpacity), NSNumber(value: 1)),
    ] as [(String, Any, Any)] {
      let spring = CASpringAnimation(keyPath: key)
      // A spring given by its response and damping fraction
      // (migrate-window-to-appkit D6): mass 1, stiffness (2π/response)²,
      // damping 4π·dampingFraction/response.
      spring.mass = 1
      spring.stiffness = pow(2 * .pi / response, 2)
      spring.damping = 4 * .pi * damping / response
      spring.fromValue = from
      spring.toValue = to
      spring.duration = spring.settlingDuration
      layer.add(spring, forKey: "noticeIn.\(key)")
    }
  }

  /// Shrinks back to its top centre and fades, then stays so until the
  /// popup removes it.
  func shrinkAway() {
    guard let layer else { return }
    let presentation = layer.presentation()
    let group = CAAnimationGroup()
    let shrink = CABasicAnimation(keyPath: "transform")
    shrink.fromValue = NSValue(caTransform3D: presentation?.transform ?? CATransform3DIdentity)
    shrink.toValue = NSValue(caTransform3D: shrunk(Metrics.startScale))
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = presentation?.opacity ?? 1
    fade.toValue = 0
    group.animations = [shrink, fade]
    group.duration = NoticeState.hideDuration
    group.timingFunction = CAMediaTimingFunction(name: .easeIn)
    group.fillMode = .forwards
    group.isRemovedOnCompletion = false
    layer.removeAllAnimations()
    layer.add(group, forKey: "noticeOut")
  }
}

/// The share button: a key cap of its own, as Arc draws it, with the share
/// glyph a point above the middle of its face. A press dims all of it, as
/// the window's other plain buttons do.
final class NoticeShareButton: NSView {
  static let size = CGSize(width: 31, height: 31)
  /// The face, above the key's 2 pt depth.
  static let faceHeight: CGFloat = 29
  static let depth: CGFloat = 2
  static let cornerRadius: CGFloat = 7

  var onClick: () -> Void = {}

  /// The key and the glyph, which dim together while pressed.
  private let content = FlippedView()
  private let depthLayer = CALayer()
  private let faceLayer = CALayer()
  private let glyph = SymbolView()
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.updateTooltip() }
  private var isTracking = false
  private var isPressed = false {
    didSet { content.alphaValue = isPressed ? IconButtonView.pressedOpacity : 1 }
  }

  /// The tooltip, and what VoiceOver reads.
  private let label = String(
    localized: "Share", bundle: #bundle,
    comment: """
      The share button on the popup that says the page's address was copied: its tooltip and VoiceOver label.
      """)

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    content.wantsLayer = true
    for shape in [depthLayer, faceLayer] {
      shape.cornerRadius = Self.cornerRadius
      shape.cornerCurve = .continuous
      content.layer?.addSublayer(shape)
    }
    faceLayer.borderWidth = 0.5
    glyph.show("square.and.arrow.up", size: 14, weight: .medium)
    content.addSubview(glyph)
    addSubview(content)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  /// In Dark Mode, Arc's translucent light key with a white glyph.
  private func updateColors() {
    let isDark = effectiveAppearance.isDark
    glyph.color = isDark ? .white : .labelColor
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      faceLayer.backgroundColor =
        (isDark
          ? NSColor.white.withAlphaComponent(0.3)
          : OverlayStyle.backgroundColor.mix(with: OverlayStyle.accentColor, by: 0.08)).cgColor
      faceLayer.borderColor = NSColor.labelColor.faded(by: 0.18).cgColor
      depthLayer.backgroundColor = NSColor.labelColor.faded(by: 0.16).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    content.frame = bounds
    let face = CGRect(x: 0, y: 0, width: bounds.width, height: Self.faceHeight)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    faceLayer.frame = face
    depthLayer.frame = face.offsetBy(dx: 0, dy: Self.depth)
    CATransaction.commit()
    // The arrow makes the glyph look low when it's centred; Arc sets it
    // about 1 pt above the middle of the key's face.
    glyph.place(in: face.offsetBy(dx: 0, dy: -1))
  }

  // MARK: Hover and the tooltip

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    needsLayout = true
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(isOver: hover.isHovered, self, tooltip: Tooltip(text: label))
  }

  // MARK: Clicks

  override func hitTest(_ point: NSPoint) -> NSView? {
    !isHidden && frame.contains(point) ? self : nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
    isPressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    isPressed = isTracking && contains(event)
  }

  override func mouseUp(with event: NSEvent) {
    let clicked = isTracking && contains(event)
    isTracking = false
    isPressed = false
    if clicked { onClick() }
  }

  private func contains(_ event: NSEvent) -> Bool {
    bounds.contains(convert(event.locationInWindow, from: nil))
  }

  /// Forgets a press under way, as when the notice it would share changes:
  /// its release then shares nothing.
  func cancelPress() {
    isTracking = false
    isPressed = false
  }

  // MARK: The keyboard

  /// Full keyboard access reaches the button, and a click doesn't focus it;
  /// Space presses it.
  override var acceptsFirstResponder: Bool {
    NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  override var canBecomeKeyView: Bool { acceptsFirstResponder && !isHiddenOrHasHiddenAncestor }
  override var focusRingMaskBounds: NSRect { CGRect(x: 0, y: 0, width: bounds.width, height: Self.faceHeight) }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius).fill()
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      onClick()
    } else {
      super.keyDown(with: event)
    }
  }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func accessibilityLabel() -> String? { label }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  override func accessibilityPerformPress() -> Bool {
    onClick()
    return true
  }
}

extension NSColor {
  /// A grey in sRGB, as the window's other greys are: `NSColor(white:)` is
  /// in another colour space, and comes out about 3 levels off
  /// (migrate-window-to-appkit D9).
  static func sRGBGrey(_ white: CGFloat, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: white, green: white, blue: white, alpha: alpha)
  }
}
