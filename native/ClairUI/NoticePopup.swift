// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation

/// Arc's popup in the card's top-trailing corner: "Copied Current URL" with a
/// share button, the full-screen and hidden-cursor notices, and the zoom
/// level. It springs in from its top centre and shrinks back there.
struct Notice: Equatable, Identifiable {
  let id = UUID()
  var text: String
  /// The URL the share button shares, or nil for no share button.
  var shareURL: URL?
  /// The button before it, or nil for none.
  var action: NoticeAction?
  var identifier: String
}

/// A notice's own button: its title and what it does.
struct NoticeAction: Equatable {
  let title: String
  let identifier: String
  let perform: () -> Void

  static func == (a: NoticeAction, b: NoticeAction) -> Bool { a.title == b.title && a.identifier == b.identifier }
}

/// What the popup shows, and whether it's in (for its animation).
@MainActor
@Observable
final class NoticeState {
  private(set) var notice: Notice?
  private(set) var isShown = false
  @ObservationIgnored private var hiding: Task<Void, Never>?

  /// Every notice's time: Arc keeps "Copied Current URL" up for about 5 s.
  static let duration: Duration = .seconds(5)
  /// Arc's: in with a slight overshoot in about 0.2 s, out in about 0.17 s.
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
/// It stays in the window, empty and without a size, while no notice shows.
/// A margin around the popup, for its shadow, takes no clicks. The popup
/// comes and goes, and springs in and out, from a `ModelEffect` on the state:
/// adding a view and starting an animation aren't layout.
final class NoticePopupView: ElementView {
  /// Room around the popup for its shadow.
  static let margin: CGFloat = 12

  let state: NoticeState
  /// Shares the notice's URL, from the share button.
  var share: ((URL) -> Void)?

  private var effect: ModelEffect?
  private(set) var bubble: NoticeBubbleView?
  /// Whether the bubble was last shown or sent away.
  private var bubbleIsShown = false

  init(state: NoticeState) {
    self.state = state
    super.init(.group, identifier: "")
    translatesAutoresizingMaskIntoConstraints = false
    // A group for VoiceOver only while it holds the popup.
    setAccessibilityElement(false)
    // No size without a popup; the popup and its margin otherwise.
    for anchor in [widthAnchor, heightAnchor] {
      let none = anchor.constraint(equalToConstant: 0)
      none.priority = .fittingSizeCompression
      none.isActive = true
    }
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      effect?.stop()
    } else if let effect {
      effect.start()
    } else {
      effect = ModelEffect { [weak self] in self?.follow() }
    }
  }

  /// Follows the state a turn after it changes.
  private func follow() {
    let notice = state.notice, isShown = state.isShown
    ModelEffect.untracked { [weak self] in self?.show(notice, isShown: isShown) }
  }

  private func show(_ notice: Notice?, isShown: Bool) {
    guard let notice else {
      bubble?.removeFromSuperview()
      bubble = nil
      bubbleIsShown = false
      setAccessibilityElement(false)
      return
    }
    if let bubble {
      if bubble.notice.id != notice.id {
        bubble.notice = notice
      }
    } else {
      let bubble = NoticeBubbleView(notice: notice)
      bubble.onShare = { [weak self] url in self?.share?(url) }
      addSubview(constrained: bubble)
      let margin = Self.margin
      NSLayoutConstraint.activate([
        bubble.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin),
        bubble.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -margin),
        bubble.topAnchor.constraint(equalTo: topAnchor, constant: margin),
        bubble.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -margin),
      ])
      setAccessibilityElement(true)
      self.bubble = bubble
      bubbleIsShown = false
    }
    guard let bubble, isShown != bubbleIsShown else { return }
    bubbleIsShown = isShown
    // The popup's place, before it springs from its top centre.
    (window?.contentView ?? superview ?? self).layoutSubtreeIfNeeded()
    if isShown {
      bubble.springIn()
    } else {
      bubble.shrinkAway()
    }
  }

  /// The margin takes no clicks; the popup takes them all.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let superview, bubble != nil else { return nil }
    let local = convert(point, from: superview)
    guard bounds.insetBy(dx: Self.margin, dy: Self.margin).contains(local) else { return nil }
    return super.hitTest(point)
  }

  /// Marks a bare "Esc" as a key labelled "esc", as Arc labels it, so the
  /// text never says it as well as the key cap: "To exit full screen, press
  /// Esc" reads as "…press [esc]".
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

/// The popup itself: its tinted gradient with a hairline and a shadow, and a
/// row of the message, its words and its keys, its action and the share
/// button. Its
/// width is its content's.
final class NoticeBubbleView: ElementView {
  enum Metrics {
    static let height: CGFloat = 46
    static let cornerRadius: CGFloat = 12
    static let leading: CGFloat = 13
    static let trailing: CGFloat = 13
    /// The gap after the message, and the share button's room at the end.
    static let spacing: CGFloat = 13
    static let shareTrailing: CGFloat = 8
    /// The gap between two buttons.
    static let buttonSpacing: CGFloat = 8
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
  private let row = NSStackView()
  /// The message, which VoiceOver reads as one text.
  private let message = ElementView(.staticText, identifier: "")
  /// Its words and its keys.
  private let parts = NSStackView()
  private let shareButton = NoticeShareButton()
  /// The notice's own button, made for each notice that has one.
  private(set) var actionButton: NoticeShareButton?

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
    parts.orientation = .horizontal
    parts.alignment = .centerY
    parts.distribution = .fill
    parts.hugsItsViewsAcross()
    message.addSubview(constrained: parts)
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.detachesHiddenViews = true
    row.spacing = Metrics.spacing
    row.addArrangedSubview(message)
    row.addArrangedSubview(shareButton)
    addSubview(constrained: row)
    NSLayoutConstraint.activate([
      parts.leadingAnchor.constraint(equalTo: message.leadingAnchor),
      parts.trailingAnchor.constraint(equalTo: message.trailingAnchor),
      parts.topAnchor.constraint(equalTo: message.topAnchor),
      parts.bottomAnchor.constraint(equalTo: message.bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: Metrics.height),
    ])
    shareButton.onClick = { [weak self] in
      guard let self, let url = self.notice.shareURL else { return }
      self.onShare?(url)
    }
    showContent()
    updateColors()
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The message's words and keys, its action's button, and the share button
  /// while the notice has a URL.
  private func showContent() {
    parts.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let pieces = NoticePopupView.parts(of: notice.text)
    for piece in pieces {
      switch piece {
      case .text(let words):
        let label = NSTextField.label(words, font: Metrics.font, color: Self.textColor, isElement: false)
        label.setContentCompressionResistancePriority(.control, for: .horizontal)
        parts.addArrangedSubview(label)
        parts.holds(label)
      case .key(let key):
        let cap = KeyCapView(key: key)
        for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
          cap.setContentHuggingPriority(.defaultHigh, for: orientation)
          cap.setContentCompressionResistancePriority(.control, for: orientation)
        }
        parts.addArrangedSubview(cap)
        parts.holds(cap)
      }
    }
    parts.spacing = Metrics.partSpacing
    let hasShare = notice.shareURL != nil
    row.edgeInsets = NSEdgeInsets(
      top: 0, left: Metrics.leading, bottom: 0, right: hasShare || notice.action != nil ? Metrics.shareTrailing : Metrics.trailing)
    showAction(notice.action)
    message.setAccessibilityIdentifier(notice.identifier)
    message.setAccessibilityValue(notice.text.replacingOccurrences(of: "|", with: ""))
    // A press on Share for the notice before doesn't share this one's page.
    shareButton.cancelPress()
    shareButton.isHidden = !hasShare
  }

  private func showAction(_ action: NoticeAction?) {
    actionButton?.removeFromSuperview()
    actionButton = nil
    guard let action else { return }
    let button = NoticeShareButton(title: action.title, identifier: action.identifier)
    button.onClick = action.perform
    row.insertArrangedSubview(button, at: 1)
    row.setCustomSpacing(Metrics.buttonSpacing, after: button)
    actionButton = button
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

  /// The popup's layers, in its own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    gradient.frame = bounds
    stroke.frame = bounds
    shadowLayer.frame = bounds
    shadowLayer.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: Metrics.cornerRadius)
    CATransaction.commit()
  }
  // MARK: Animation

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
      // A spring given by its response and damping fraction: mass 1,
      // stiffness (2π/response)², damping 4π·dampingFraction/response.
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
/// glyph a point above the middle of its face, or a notice's own button, the
/// same key as wide as its title. A press dims all of it, as
/// the window's other plain buttons do. Clair's own: no system button is
/// drawn as a raised key.
final class NoticeShareButton: NSView {
  static let size = CGSize(width: 31, height: 31)
  /// Each side of a title.
  static let titlePadding: CGFloat = 10
  /// The face, above the key's 2 pt depth.
  static let faceHeight: CGFloat = 29
  static let depth: CGFloat = 2
  static let cornerRadius: CGFloat = 7

  var onClick: () -> Void = {}

  /// The key and the glyph, which dim together while pressed.
  private let content = FlippedView()
  private let depthLayer = CALayer()
  private let faceLayer = CALayer()
  private let glyph: NSView
  private let hasTitle: Bool
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.updateTooltip() }
  private var isTracking = false
  private var isPressed = false {
    didSet { content.alphaValue = isPressed ? IconButton.pressedOpacity : 1 }
  }

  /// The tooltip, and what VoiceOver reads.
  private let label: String
  private static let share = String(
    localized: "Share", bundle: #bundle,
    comment: """
      The share button on the popup that says the page's address was copied: its tooltip and VoiceOver label.
      """)

  init() {
    label = Self.share
    glyph = NSImageView.symbol("square.and.arrow.up", size: 14, weight: .medium)
    hasTitle = false
    super.init(frame: .zero)
    setUp()
  }

  init(title: String, identifier: String) {
    label = title
    let text = NSTextField.label(title, font: .systemFont(ofSize: 13, weight: .medium), isElement: false)
    text.setContentCompressionResistancePriority(.control, for: .horizontal)
    glyph = text
    hasTitle = true
    super.init(frame: .zero)
    setUp()
    setAccessibilityIdentifier(identifier)
  }

  private func setUp() {
    wantsLayer = true
    content.wantsLayer = true
    for shape in [depthLayer, faceLayer] {
      shape.cornerRadius = Self.cornerRadius
      shape.cornerCurve = .continuous
      content.layer?.addSublayer(shape)
    }
    faceLayer.borderWidth = 0.5
    translatesAutoresizingMaskIntoConstraints = false
    addSubview(constrained: content)
    content.addSubview(constrained: glyph)
    // The arrow makes the glyph look low when it's centred; Arc sets it
    // about 1 pt above the middle of the key's face.
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: leadingAnchor),
      content.trailingAnchor.constraint(equalTo: trailingAnchor),
      content.topAnchor.constraint(equalTo: topAnchor),
      content.bottomAnchor.constraint(equalTo: bottomAnchor),
      glyph.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      glyph.centerYAnchor.constraint(equalTo: content.topAnchor, constant: Self.faceHeight / 2 - (hasTitle ? 0 : 1)),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override var intrinsicContentSize: NSSize {
    guard hasTitle else { return Self.size }
    return NSSize(width: glyph.intrinsicContentSize.width.rounded(.up) + 2 * Self.titlePadding, height: Self.size.height)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  /// In Dark Mode, Arc's translucent light key with a white glyph.
  private func updateColors() {
    let isDark = effectiveAppearance.isDark
    let color = isDark ? NSColor.white : .labelColor
    (glyph as? NSImageView)?.contentTintColor = color
    (glyph as? NSTextField)?.textColor = color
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

  /// The key's layers, in its own bounds.
  override func layout() {
    super.layout()
    let face = CGRect(x: 0, y: 0, width: bounds.width, height: Self.faceHeight)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    faceLayer.frame = face
    depthLayer.frame = face.offsetBy(dx: 0, dy: Self.depth)
    CATransaction.commit()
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
    TooltipCenter.shared.pointer(isOver: hover.isHovered && !hasTitle, self, tooltip: Tooltip(text: label))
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
  /// in another colour space, and comes out about 3 levels off.
  static func sRGBGrey(_ white: CGFloat, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: white, green: white, blue: white, alpha: alpha)
  }
}
