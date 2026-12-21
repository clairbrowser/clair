// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The update banner at the bottom of the sidebar, above the footer
/// (add-update-banners D4, migrate-sidebar-to-appkit D21): a pill while an
/// update waits, which grows into a card with Restart and Update on hover, or
/// the "Update Complete!" card after an update.
///
/// What it shows stands 8 pt above its bottom, inset 8 pt from each side as in
/// Arc, and grows upward from there. The sidebar's slot for it is as tall as
/// that and 8 pt more above it (`room`), so the tab list ends 8 pt above the
/// pill or the card, never behind it (keep-update-cards-off-tabs D1,
/// add-sidebar-media-player D5). The view itself is taller, for the card's
/// shadow; only the cards take clicks. The line at the slot's top shows
/// while the list scrolls, unless a media player's card above shows it.
///
/// The cards are placed by constraints from the slot's bottom
/// (adopt-idiomatic-appkit-window D6); the waiting card's own animation
/// driver, which draws its opening a frame at a time, moves its layers and
/// its title's constraint, outside any layout pass (D10).
final class UpdateBannerView: NSView {
  static let pillHeight: CGFloat = 24
  static let inset: CGFloat = 8
  /// Between the tab list's end, where its line shows, and the pill or card.
  static let topRoom: CGFloat = 8
  /// The slot's height in the sidebar's stack while it shows the pill.
  static let slotHeight = pillHeight + inset + topRoom
  /// The view's height: the tallest card's slot, and room for the card's
  /// shadow and the spring's overshoot.
  static let height: CGFloat = slotHeight + WaitingCardView.openHeight - pillHeight + 16
  /// How fast one card gives way to another (D5).
  static let swapDuration: CFTimeInterval = 0.12

  weak var actions: (any WindowActions)?
  /// The system's Reduce Motion, as the waiting card opens and closes; tests
  /// set it.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private let line = CALayer()
  private var card: (any UpdateBannerCard)?
  private(set) var banner: UpdateBanner = .none
  /// The room what it shows takes above the footer: the pill's or the card's
  /// height as it's drawn, the inset below it and the room above it. While
  /// it `reservesOpenRoom`, an opening or closing card's is the open card's.
  var room: CGFloat {
    ((reservesOpenRoom ? card?.reservedHeight : card?.shownHeight) ?? 0) + Self.inset + Self.topRoom
  }
  /// Whether the slot is as tall as the open card from the moment the card
  /// starts to open until it has closed, rather than growing with it: while
  /// a media player's card sits above, which then takes its higher place at
  /// once, as in Arc (add-sidebar-media-player D6).
  var reservesOpenRoom = false {
    didSet {
      guard reservesOpenRoom != oldValue else { return }
      needsLayout = true
      onRoomChange()
    }
  }
  /// Called as the waiting card opens or closes, a frame at a time, with
  /// `room` changed.
  var onRoomChange: () -> Void = {}
  /// Whether its slot is sliding out, still showing the last banner, which
  /// takes no more clicks.
  var isLeaving = false

  /// Whether the line above the slot shows.
  var showsLine = false {
    didSet { if showsLine != oldValue { updateLine() } }
  }

  init(actions: (any WindowActions)?) {
    self.actions = actions
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(line)
    setAccessibilityElement(false)
    updateLine()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The card that shows now, for tests.
  var shownCard: NSView? { card }

  /// Shows `banner`'s card. A card that gives way to another fades out as the
  /// other fades in, unless nothing showed yet.
  func show(_ banner: UpdateBanner) {
    guard banner != self.banner else { return }
    let old = self.banner
    self.banner = banner
    if case .complete(let version) = banner, case .complete = old, let card = card as? CompleteCardView {
      card.showsWhatsNew = UpdateBanner.releaseURL(forVersion: version) != nil
      needsLayout = true
      return
    }
    if case .waiting = banner, case .waiting = old { return }
    let new: (any UpdateBannerCard)?
    switch banner {
    case .waiting:
      let waiting = WaitingCardView(
        actions: actions, reducesMotion: { [weak self] in self?.reducesMotion() ?? false })
      waiting.onHeightChange = { [weak self, weak waiting] in
        // Not a card that's fading out.
        guard let self, let waiting, self.card === waiting else { return }
        self.needsLayout = true
        self.onRoomChange()
      }
      new = waiting
    case .complete(let version):
      new = CompleteCardView(showsWhatsNew: UpdateBanner.releaseURL(forVersion: version) != nil, actions: actions)
    case .none: new = nil
    }
    let previous = card
    card = new
    if let new { place(new) }
    needsLayout = true
    guard previous != nil, window != nil else {
      previous?.removeFromSuperview()
      return
    }
    new?.alphaValue = 0
    // Ends with the group or at the window's motions' deadline, whichever
    // comes first: a window out of sight may never end the group (D10).
    WindowMotion.run({ context in
      context.duration = Self.swapDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeIn)
      new?.animator().alphaValue = 1
      previous?.animator().alphaValue = 0
    }) {
      previous?.removeFromSuperview()
      // A card that showed again meanwhile is whole.
      if let new, new === self.card { new.alphaValue = 1 }
    }
  }

  /// Puts `card` on the slot's pill: 8 pt above the bottom and in from each
  /// side, as tall as it says. The trailing inset gives way below the
  /// sidebar's chosen width, so a banner with no width leaves its card none,
  /// rather than one less than none.
  private func place(_ card: NSView) {
    addSubview(constrained: card)
    let trailing = card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset)
    trailing.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset), trailing,
      card.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
      card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.inset),
    ])
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    line.frame = CGRect(x: 0, y: bounds.height - room, width: bounds.width, height: 1)
    CATransaction.commit()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateLine()
  }

  private func updateLine() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      line.backgroundColor = SidebarFill.overflowLineColor.cgColor
    }
    line.isHidden = !showsLine
    CATransaction.commit()
  }

  /// Only the cards take the mouse: the room above them is the list's,
  /// and the slot's bottom moves the window, as the sidebar's empty space.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isLeaving else { return nil }
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }
}

/// What the banner shows: the pill that opens into a card, or the card.
protocol UpdateBannerCard: NSView {
  /// How tall it's drawn now, from its bottom.
  var shownHeight: CGFloat { get }
  /// How tall it is, or will be once it has opened, while any of its open
  /// state shows.
  var reservedHeight: CGFloat { get }
}

extension UpdateBannerCard {
  var reservedHeight: CGFloat { shownHeight }
}

// MARK: - The cards' parts

/// The card's look (D4): a pill with a faint fill and border while closed, or
/// a raised card while open. Its corners and the two looks change with
/// `openness`, from 0 for the pill to 1 for the card. Its layers lie in the
/// card's own bounds.
private final class CardBackground {
  static let cardRadius: CGFloat = 10

  let pill = CALayer()
  let card = CALayer()

  init() {
    for shape in [pill, card] {
      shape.cornerCurve = .continuous
      shape.borderWidth = 1
    }
    card.shadowRadius = 6
    // Down, as the layer's geometry runs in a flipped view.
    card.shadowOffset = CGSize(width: 0, height: 1)
  }

  /// Places both looks in `frame`, `openness` of the way from the pill's
  /// corners to the card's, each as opaque as its share.
  func show(in frame: CGRect, openness: CGFloat, pillOpacity: CGFloat? = nil, cardOpacity: CGFloat? = nil) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let radius = UpdateBannerView.pillHeight / 2 + (Self.cardRadius - UpdateBannerView.pillHeight / 2) * openness
    for shape in [pill, card] {
      shape.frame = frame
      shape.cornerRadius = radius
    }
    pill.opacity = Float(min(max(pillOpacity ?? 1 - openness, 0), 1))
    card.opacity = Float(min(max(cardOpacity ?? openness, 0), 1))
    CATransaction.commit()
  }

  func updateColors(for appearance: NSAppearance) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    appearance.performAsCurrentDrawingAppearance {
      // Arc's pill: about 4% darker than the sidebar, with a 9% border.
      pill.backgroundColor = NSColor.primary(opacity: 0.04).cgColor
      pill.borderColor = NSColor.primary(opacity: 0.09).cgColor
      card.backgroundColor = NSColor.controlBackgroundColor.cgColor
      // In Dark Mode the shadow barely shows, so a faint edge keeps the card
      // apart from the sidebar.
      let isDark = appearance.isDark
      card.borderColor = NSColor.primary(opacity: isDark ? 0.1 : 0).cgColor
      card.shadowColor = NSColor.black.cgColor
      card.shadowOpacity = isDark ? 0.4 : 0.12
    }
    CATransaction.commit()
  }
}

/// The cards' lines of text: the system font at 13 pt, centred in their
/// room, made smaller down to 85% before they truncate with an ellipsis, so a
/// translation fits: at the 164 pt minimum the pill is 148 pt wide (D4).
@MainActor
private enum CardText {
  static let fontSize: CGFloat = 13
  static let minimumScale: CGFloat = 0.85
  /// What gives way inside a card too narrow for its insets: below the
  /// card's own trailing inset, so a card with no room has no width, rather
  /// than the width its insets add up to; and below the sidebar's chosen
  /// width, which it would otherwise widen.
  static let innerPriority = NSLayoutConstraint.Priority.sidebarWidth - 20

  /// A line, which VoiceOver doesn't read: the card's element does.
  static func label(_ text: String, color: NSColor) -> NSTextField {
    NSTextField.label(text, font: .systemFont(ofSize: fontSize), color: color, isElement: false)
  }

  /// What VoiceOver reads for a line of text, laid over it.
  static func element(_ text: String) -> ElementView {
    let element = TextElement(.staticText, identifier: "")
    element.setAccessibilityValue(text)
    return element
  }

  private final class TextElement: ElementView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }

  /// Sets `label`'s font to the largest size that fits `width`: it tries
  /// 13 pt, then 1% smaller each time, down to 85%; past that, the text
  /// truncates. A smaller size isn't just a smaller drawing: its letters sit
  /// further apart, so each size is measured. Called from a view's
  /// `layout()`, before its subviews are laid out, as its width is known.
  static func fit(_ label: NSTextField, in width: CGFloat) {
    func textWidth(_ size: CGFloat) -> CGFloat {
      NSAttributedString(string: label.stringValue, attributes: [.font: NSFont.systemFont(ofSize: size)]).size().width
    }
    var percent = 100
    while percent > Int(minimumScale * 100), textWidth(fontSize * CGFloat(percent) / 100) > width {
      percent -= 1
    }
    let font = NSFont.systemFont(ofSize: fontSize * CGFloat(percent) / 100)
    if label.font != font { label.font = font }
  }

  /// Centres `label` across `view`, `inset` clear of each side, which it may
  /// not reach past: it's cut short there, with an ellipsis, and has no
  /// width in a room with none. Its row is the caller's.
  static func centre(_ label: NSTextField, in view: NSView, inset: CGFloat) -> [NSLayoutConstraint] {
    let leading = label.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: inset)
    let trailing = label.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -inset)
    for edge in [leading, trailing] { edge.priority = innerPriority }
    return [
      label.centerXAnchor.constraint(equalTo: view.centerXAnchor), leading, trailing,
      label.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ]
  }

  /// Pins `view` across `container`, `inset` in from each side; the
  /// trailing inset gives way in a container too narrow for both.
  static func across(_ view: NSView, in container: NSView, inset: CGFloat) -> [NSLayoutConstraint] {
    let trailing = view.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -inset)
    trailing.priority = innerPriority
    return [
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: inset), trailing,
      view.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ]
  }
}

/// The line under the title row.
private final class Hairline: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    updateColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 1) }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColor()
  }

  private func updateColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = NSColor.separatorColor.cgColor
    }
  }
}

/// A plain button whose fill and label dim separately while it's pressed: a
/// drawn fill under a label, which no system button draws the same on macOS
/// 15 and 27.
private class PlainButtonView: NSView {
  var onClick: () -> Void = {}
  private var isTracking = false

  /// Whether it's drawn pressed.
  private(set) var isPressed = false {
    didSet { if isPressed != oldValue { pressChanged() } }
  }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Shows the press; the subclass dims what it draws.
  func pressChanged() {}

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

  // MARK: The keyboard

  /// Full Keyboard Access reaches the button, and a click doesn't focus it.
  /// Space presses it, as it does a system button.
  override var acceptsFirstResponder: Bool {
    NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  /// The ring's corners: the button's own.
  var focusCornerRadius: CGFloat { 5 }

  override var focusRingMaskBounds: NSRect { bounds }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: focusCornerRadius, yRadius: focusCornerRadius).fill()
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      onClick()
    } else {
      super.keyDown(with: event)
    }
  }

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }

  override func accessibilityPerformPress() -> Bool {
    onClick()
    return true
  }
}

// MARK: - The waiting update

/// "New Clair Version Available": a pill that opens into a card with Restart
/// and Update while the pointer is over it (D4, D5). Whether it's open is the
/// window's own. It grows upward, its bottom edge fixed; with Reduce Motion
/// the pill and the card cross-fade in place.
///
/// Its frame is the open card's; what's laid out in it is the pill or the
/// open card (`region`). The opening, drawn a frame at a time by
/// `BannerAnimation`, moves the background's layers and the title's row
/// constraint from the driver, never from a layout pass (D10).
final class WaitingCardView: ElementView, UpdateBannerCard {
  static let title = String(
    localized: "New Clair Version Available", bundle: #bundle,
    comment: "Sidebar update banner: the pill shown while a downloaded update waits for a restart.")
  /// The open card's height: the title row, the line, and the button with
  /// 8 pt around it.
  static let openHeight: CGFloat = UpdateBannerView.pillHeight + 1 + 8 + RestartButton.height + 8
  /// Arc's card is fully drawn within about 120 ms, overshoots slightly and
  /// settles by about 300 ms: a spring with a response of 0.25 s and a
  /// damping fraction of 0.8.
  static let openResponse: CGFloat = 0.25
  static let openDamping: CGFloat = 0.8
  static let closeDuration: CGFloat = 0.15
  static let reducedMotionDuration: CGFloat = 0.15
  /// The title's room: 10 pt clear of each side.
  static let titleInset: CGFloat = 10

  weak var actions: (any WindowActions)?
  private let systemReducesMotion: () -> Bool
  private let background: CardBackground
  let titleText = CardText.label(WaitingCardView.title, color: .labelColor)
  /// The title as VoiceOver reads it, framed as the whole card.
  private let titleElement = CardText.element(WaitingCardView.title)
  /// The open card's title while the two cross-fade, with Reduce Motion.
  let openTitleText = CardText.label(WaitingCardView.title, color: .labelColor)
  private let hairline = Hairline()
  private let restart = RestartButton()
  /// The part of the card the pointer opens or keeps open: the pill while
  /// it's closed, and the whole card while it's open.
  let region = HoverRegion()
  private lazy var progress = BannerAnimation(self) { [weak self] in self?.opennessChanged() }
  private var regionHeight: NSLayoutConstraint!
  /// The title's row: its centre's distance above the card's bottom.
  private var titleRow: NSLayoutConstraint!

  private(set) var isOpen = false
  /// How it opens and closes, set as it starts to.
  private var reducesMotion: Bool

  /// The card's height as it's laid out: the open card's while the pointer
  /// is over it.
  private var layoutHeight: CGFloat { isOpen ? Self.openHeight : UpdateBannerView.pillHeight }

  /// The pill's height, the card's, or one in between as it opens or closes.
  /// With Reduce Motion the card fades in and out at its full height, which
  /// it has for as long as any of it shows.
  var shownHeight: CGFloat {
    let pill = UpdateBannerView.pillHeight
    if reducesMotion { return isOpen || progress.value > 0 ? Self.openHeight : pill }
    return pill + (Self.openHeight - pill) * progress.value
  }
  /// The open card's height from the moment it starts to open until it has
  /// closed.
  var reservedHeight: CGFloat {
    isOpen || progress.value > 0 ? Self.openHeight : UpdateBannerView.pillHeight
  }
  /// Called as it opens and closes, a frame at a time.
  var onHeightChange: () -> Void = {}

  init(actions: (any WindowActions)?, reducesMotion: @escaping () -> Bool) {
    self.actions = actions
    systemReducesMotion = reducesMotion
    self.reducesMotion = reducesMotion()
    background = CardBackground()
    super.init(.group, identifier: "clair.updateBanner")
    wantsLayer = true
    for shape in [background.pill, background.card] { layer?.addSublayer(shape) }
    restart.onClick = { [weak actions] in actions?.restartToUpdate() }
    region.onHover = { [weak self] in self?.setOpen($0) }
    for view in [region, titleText, openTitleText, hairline, restart, titleElement] { addSubview(constrained: view) }
    regionHeight = region.heightAnchor.constraint(equalToConstant: UpdateBannerView.pillHeight)
    titleRow = titleText.centerYAnchor.constraint(equalTo: bottomAnchor, constant: -UpdateBannerView.pillHeight / 2)
    let pill = UpdateBannerView.pillHeight
    NSLayoutConstraint.activate(
      [
        heightAnchor.constraint(equalToConstant: Self.openHeight),
        region.leadingAnchor.constraint(equalTo: leadingAnchor), region.trailingAnchor.constraint(equalTo: trailingAnchor),
        region.bottomAnchor.constraint(equalTo: bottomAnchor), regionHeight,
        titleElement.leadingAnchor.constraint(equalTo: region.leadingAnchor),
        titleElement.trailingAnchor.constraint(equalTo: region.trailingAnchor),
        titleElement.topAnchor.constraint(equalTo: region.topAnchor),
        titleElement.bottomAnchor.constraint(equalTo: region.bottomAnchor), titleRow,
        hairline.leadingAnchor.constraint(equalTo: leadingAnchor), hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
        hairline.topAnchor.constraint(equalTo: topAnchor, constant: pill),
        restart.topAnchor.constraint(equalTo: hairline.bottomAnchor, constant: 8),
        // The open title's row is the card's top one.
        openTitleText.centerYAnchor.constraint(equalTo: topAnchor, constant: pill / 2),
      ] + CardText.centre(titleText, in: self, inset: Self.titleInset)
        + CardText.centre(openTitleText, in: self, inset: Self.titleInset)
        + CardText.across(restart, in: self, inset: 8))
    updateColors()
    opennessChanged()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  /// A press on the card does nothing, and doesn't move the window.
  override func mouseDown(with event: NSEvent) {}

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { progress.finish() }
  }

  /// Only the part that's laid out takes the mouse: the pill while closed.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point), region.frame.contains(convert(point, from: superview)) else { return nil }
    return hit === region ? self : hit
  }

  private func setOpen(_ open: Bool) {
    guard open != isOpen else { return }
    isOpen = open
    reducesMotion = systemReducesMotion()
    regionHeight.constant = layoutHeight
    let curve: BannerAnimation.Curve =
      reducesMotion
      ? .easeInOut(Self.reducedMotionDuration)
      : open ? .spring(response: Self.openResponse, damping: Self.openDamping) : .easeOut(Self.closeDuration)
    // A window out of sight may never draw the frames that end it.
    progress.go(to: open ? 1 : 0, curve: curve, animated: window?.isVisible == true)
    opennessChanged()
    NSAccessibility.post(element: self, notification: .layoutChanged)
  }

  /// The opening moved: the title's row follows the card's top edge, or,
  /// with Reduce Motion, stays on the pill while the open title fades in
  /// over the card's top row. The driver calls it a frame at a time, outside
  /// layout; the layers and opacities follow in `layout()`.
  private func opennessChanged() {
    let pill = UpdateBannerView.pillHeight
    let height = reducesMotion ? pill : pill + (Self.openHeight - pill) * progress.value
    let constant = -(height - pill / 2)
    if titleRow.constant != constant { titleRow.constant = constant }
    needsLayout = true
    onHeightChange()
  }

  override func layout() {
    // The titles' font fits their room, as the card's width is known.
    for text in [titleText, openTitleText] { CardText.fit(text, in: bounds.width - 2 * Self.titleInset) }
    let openness = progress.value
    let contentOpacity = min(max(openness, 0), 1)
    for view in [hairline, restart] {
      view.alphaValue = contentOpacity
      view.isHidden = !isOpen && openness <= 0
    }
    if reducesMotion {
      titleText.alphaValue = 1 - contentOpacity
      openTitleText.isHidden = false
      openTitleText.alphaValue = contentOpacity
    } else {
      titleText.alphaValue = 1
      openTitleText.isHidden = true
    }
    super.layout()
    // The pill and the card, drawn in the card's own bounds from its bottom.
    let width = bounds.width
    let bottom = bounds.height
    let pill = UpdateBannerView.pillHeight
    if reducesMotion {
      // The pill and the card cross-fade, each at its own height.
      background.show(
        in: CGRect(x: 0, y: bottom - pill, width: width, height: pill), openness: 0, pillOpacity: 1 - contentOpacity,
        cardOpacity: 0)
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      background.card.frame = CGRect(x: 0, y: bottom - Self.openHeight, width: width, height: Self.openHeight)
      background.card.cornerRadius = CardBackground.cardRadius
      background.card.opacity = Float(contentOpacity)
      CATransaction.commit()
    } else {
      let height = pill + (Self.openHeight - pill) * openness
      background.show(in: CGRect(x: 0, y: bottom - height, width: width, height: height), openness: openness)
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    background.updateColors(for: effectiveAppearance)
  }

  /// The group's frame is the card's, as it's laid out.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(region.frame, to: nil))
  }

  override func accessibilityChildren() -> [Any]? {
    isOpen ? [titleElement, restart] : [titleElement]
  }

  /// Where the pointer opens the card: the pill, or the open card.
  final class HoverRegion: NSView {
    var onHover: (Bool) -> Void = { _ in }
    private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover($0) }

    override func hitTest(_ point: NSPoint) -> NSView? {
      frame.contains(point) ? self : nil
    }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      hover.update()
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      hover.update()
    }

    override func setFrameSize(_ newSize: NSSize) {
      super.setFrameSize(newSize)
      hover.update()
    }

    override func isAccessibilityElement() -> Bool { false }
  }
}

/// The card's button: a plain accent fill with white text, without Arc's
/// colour animation (proposal).
private final class RestartButton: PlainButtonView {
  static let height: CGFloat = 22

  override var focusCornerRadius: CGFloat { 6 }

  private let fill = CALayer()
  private let text = CardText.label(
    String(
      localized: "Restart and Update", bundle: #bundle,
      comment: "Sidebar update banner: the button that restarts Clair now to install the downloaded update."),
    color: .white)

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    fill.cornerRadius = 6
    fill.cornerCurve = .continuous
    layer?.addSublayer(fill)
    addSubview(constrained: text)
    NSLayoutConstraint.activate(
      CardText.centre(text, in: self, inset: 6) + [text.centerYAnchor.constraint(equalTo: centerYAnchor)])
    setAccessibilityIdentifier("clair.updateBanner.restart")
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  override func accessibilityLabel() -> String? { text.stringValue }

  override func layout() {
    CardText.fit(text, in: bounds.width - 12)
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
  }

  override func pressChanged() {
    let opacity = isPressed ? IconButton.pressedOpacity : 1
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.opacity = Float(opacity)
    CATransaction.commit()
    text.alphaValue = opacity
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      fill.backgroundColor = NSColor.controlAccentColor.cgColor
    }
    CATransaction.commit()
  }
}

// MARK: - The update that's complete

/// "Update Complete!", open without hover, with a close button and See What's
/// New (D4). Nothing on it animates while it sits open. It's as tall as what
/// it shows.
final class CompleteCardView: ElementView, UpdateBannerCard {
  /// The close button's size.
  static let closeSize: CGFloat = 20

  var showsWhatsNew: Bool {
    didSet {
      if showsWhatsNew != oldValue {
        hairline.isHidden = !showsWhatsNew
        whatsNew.isHidden = !showsWhatsNew
        invalidateIntrinsicContentSize()
      }
    }
  }

  private let background: CardBackground
  let titleText = CardText.label(
    String(
      localized: "Update Complete!", bundle: #bundle,
      comment: "Sidebar update banner: the card shown after Clair restarted into an update."),
    color: .labelColor)
  private lazy var titleElement = CardText.element(titleText.stringValue)
  private let close = IconButton(
    glyph: .symbol("xmark", size: 11, weight: .semibold),
    size: NSSize(width: CompleteCardView.closeSize, height: CompleteCardView.closeSize))
  private let hairline = Hairline()
  private let whatsNew = WhatsNewButton()

  /// Its height: the title row, and below it the line and See What's New.
  override var intrinsicContentSize: NSSize {
    NSSize(
      width: NSView.noIntrinsicMetric,
      height: UpdateBannerView.pillHeight + (showsWhatsNew ? 1 + 6 + WhatsNewButton.height + 6 : 0))
  }

  var shownHeight: CGFloat { intrinsicContentSize.height }

  init(showsWhatsNew: Bool, actions: (any WindowActions)?) {
    self.showsWhatsNew = showsWhatsNew
    background = CardBackground()
    super.init(.group, identifier: "clair.updateComplete")
    wantsLayer = true
    layer?.addSublayer(background.card)
    close.help = String(
      localized: "Close", bundle: #bundle, comment: "Button or menu item that closes the thing it's on.")
    close.cornerRadius = 5
    close.dimsWhenInactive = false
    close.onClick = { [weak actions] in actions?.closeUpdateComplete() }
    close.setAccessibilityIdentifier("clair.updateComplete.close")
    whatsNew.onClick = { [weak actions] in actions?.updateWhatsNewChosen() }
    hairline.isHidden = !showsWhatsNew
    whatsNew.isHidden = !showsWhatsNew
    for view in [titleText, titleElement, close, hairline, whatsNew] { addSubview(constrained: view) }
    let pill = UpdateBannerView.pillHeight
    NSLayoutConstraint.activate(
      // The title in the room the × leaves each side, read where it shows.
      CardText.centre(titleText, in: self, inset: Self.closeSize + 6) + [
        titleText.centerYAnchor.constraint(equalTo: topAnchor, constant: pill / 2),
        titleElement.leadingAnchor.constraint(equalTo: titleText.leadingAnchor),
        titleElement.trailingAnchor.constraint(equalTo: titleText.trailingAnchor),
        titleElement.topAnchor.constraint(equalTo: titleText.topAnchor),
        titleElement.bottomAnchor.constraint(equalTo: titleText.bottomAnchor),
        close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
        close.centerYAnchor.constraint(equalTo: topAnchor, constant: pill / 2),
        hairline.leadingAnchor.constraint(equalTo: leadingAnchor), hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
        hairline.topAnchor.constraint(equalTo: topAnchor, constant: pill),
        whatsNew.topAnchor.constraint(equalTo: hairline.bottomAnchor, constant: 6),
      ] + CardText.across(whatsNew, in: self, inset: 4))
    background.updateColors(for: effectiveAppearance)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}

  override func layout() {
    CardText.fit(titleText, in: bounds.width - 2 * (Self.closeSize + 6))
    super.layout()
    background.show(in: bounds, openness: 1)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    background.updateColors(for: effectiveAppearance)
  }

  override func accessibilityChildren() -> [Any]? {
    showsWhatsNew ? [titleElement, close, whatsNew] : [titleElement, close]
  }
}

/// "See What's New" with a heart, in plain accent colour, and a hover
/// highlight (D4): the heart 8 pt from the card's leading edge, with the
/// row's 4 pt inset, and the text 6 pt after it, cut short at the row's end.
private final class WhatsNewButton: PlainButtonView {
  static let height: CGFloat = 22

  private let fill = FadingFillView(cornerRadius: 5)
  private let heart = NSImageView.symbol("heart.circle.fill", size: 14, color: .controlAccentColor)
  private let text = NSTextField.label(
    String(
      localized: "See What's New", bundle: #bundle,
      comment: "Sidebar update banner: the link that opens the release notes of the update just installed."),
    font: .systemFont(ofSize: 13), color: .controlAccentColor, isElement: false)
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.updateFill(animated: true) }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    for view in [fill, heart, text] { addSubview(constrained: view) }
    let end = text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4)
    end.priority = CardText.innerPriority
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
      heart.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      heart.centerYAnchor.constraint(equalTo: centerYAnchor),
      text.leadingAnchor.constraint(equalTo: heart.trailingAnchor, constant: 6),
      text.centerYAnchor.constraint(equalTo: centerYAnchor), end,
      text.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ])
    setAccessibilityIdentifier("clair.updateComplete.whatsNew")
    updateFill(animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  override func accessibilityLabel() -> String? { text.stringValue }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  override func pressChanged() {
    let opacity = isPressed ? IconButton.pressedOpacity : 1
    fill.alphaValue = opacity
    heart.alphaValue = opacity
    text.alphaValue = opacity
  }

  private func updateFill(animated: Bool) {
    fill.show(.primary(opacity: hover.isHovered ? 0.06 : 0), animated: animated)
  }
}

// MARK: - Animation

/// A number from 0 to 1 that goes to its target along a spring or an eased
/// curve, a frame at a time, for a view that lays itself out by it.
@MainActor
private final class BannerAnimation: NSObject {
  enum Curve {
    /// A spring given by its response, the period it would have undamped,
    /// and its damping fraction.
    case spring(response: CGFloat, damping: CGFloat)
    case easeOut(CGFloat)
    case easeInOut(CGFloat)
  }

  /// When a spring counts as at rest, in responses.
  static let settled: CGFloat = 2.5

  private(set) var value: CGFloat = 0
  private weak var view: NSView?
  private let onChange: () -> Void
  private var start: CGFloat = 0
  private var target: CGFloat = 0
  private var curve = Curve.easeOut(0)
  private var startTime: CFTimeInterval?
  private var link: CADisplayLink?

  init(_ view: NSView, onChange: @escaping () -> Void) {
    self.view = view
    self.onChange = onChange
  }

  func go(to target: CGFloat, curve: Curve, animated: Bool) {
    self.target = target
    self.curve = curve
    guard animated, let view, view.window != nil else {
      finish()
      return
    }
    start = value
    startTime = nil
    if link == nil {
      let link = view.displayLink(target: self, selector: #selector(step))
      link.add(to: .main, forMode: .common)
      self.link = link
    }
  }

  /// Is at its target at once.
  func finish() {
    link?.invalidate()
    link = nil
    set(target)
  }

  @objc private func step(_ link: CADisplayLink) {
    let startTime = self.startTime ?? link.timestamp
    self.startTime = startTime
    let time = CGFloat(link.targetTimestamp - startTime)
    guard let fraction = Self.fraction(of: curve, at: time) else {
      finish()
      return
    }
    set(start + (target - start) * fraction)
  }

  private func set(_ value: CGFloat) {
    guard value != self.value else { return }
    self.value = value
    onChange()
  }

  /// How far along `curve` is after `time` seconds, or nil once it's done.
  static func fraction(of curve: Curve, at time: CGFloat) -> CGFloat? {
    switch curve {
    case .spring(let response, let damping):
      guard time < response * settled else { return nil }
      let frequency = 2 * CGFloat.pi / response
      let decay = damping * frequency
      let oscillation = frequency * (1 - damping * damping).squareRoot()
      return 1 - exp(-decay * time) * (cos(oscillation * time) + decay / oscillation * sin(oscillation * time))
    case .easeOut(let duration):
      guard time < duration else { return nil }
      return bezier(0, 0, 0.58, 1, at: time / duration)
    case .easeInOut(let duration):
      guard time < duration else { return nil }
      return bezier(0.42, 0, 0.58, 1, at: time / duration)
    }
  }

  /// A cubic Bézier timing curve's value at `x`, as Core Animation's named
  /// curves give it.
  static func bezier(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, at x: CGFloat) -> CGFloat {
    func coordinate(_ t: CGFloat, _ p1: CGFloat, _ p2: CGFloat) -> CGFloat {
      3 * (1 - t) * (1 - t) * t * p1 + 3 * (1 - t) * t * t * p2 + t * t * t
    }
    // The curve's t for x, by bisection: x grows with t.
    var low: CGFloat = 0
    var high: CGFloat = 1
    for _ in 0..<30 {
      let middle = (low + high) / 2
      if coordinate(middle, x1, x2) < x { low = middle } else { high = middle }
    }
    return coordinate((low + high) / 2, y1, y2)
  }
}
