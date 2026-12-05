// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// `UpdateBannerView` for `SidebarView`, which keeps it until the sidebar's
/// root is AppKit (migrate-sidebar-to-appkit phase 8): the slot in the
/// sidebar's stack, with the view over it, reaching up over the list.
struct UpdateBannerSlot: View {
  let banner: UpdateBanner
  /// Whether the list scrolls, which shows the line above the slot.
  let showsLine: Bool
  weak var actions: (any SidebarActions)?

  /// The slot's own transition, as the pill shows or the complete card
  /// closes: Arc slides it down 15 pt as it fades (D5).
  static func transition(reduceMotion: Bool) -> AnyTransition {
    reduceMotion ? .opacity : .offset(y: 15).combined(with: .opacity)
  }

  var body: some View {
    Color.clear
      .frame(maxWidth: .infinity)
      .frame(height: UpdateBannerView.slotHeight)
      .overlay(alignment: .bottom) {
        Representable(banner: banner, showsLine: showsLine, actions: actions)
          .frame(height: UpdateBannerView.height)
      }
  }

  private struct Representable: NSViewRepresentable {
    let banner: UpdateBanner
    let showsLine: Bool
    weak var actions: (any SidebarActions)?

    func makeNSView(context: Context) -> UpdateBannerView {
      let view = UpdateBannerView(actions: actions)
      updateNSView(view, context: context)
      return view
    }

    func updateNSView(_ view: UpdateBannerView, context: Context) {
      view.actions = actions
      view.showsLine = showsLine
      view.show(banner)
    }
  }
}

/// The update banner at the bottom of the sidebar, above the footer
/// (add-update-banners D4, migrate-sidebar-to-appkit D21): a pill while an
/// update waits, which grows into a card with Restart and Update on hover, or
/// the "Update Complete!" card after an update.
///
/// It takes the pill's slot at its bottom, 24 pt tall with 8 pt below it,
/// inset 8 pt from each side as in Arc. The cards grow upward from there over
/// the tab list, in the room the view has above the slot; only the cards take
/// clicks. The line above the slot shows while the list scrolls.
final class UpdateBannerView: NSView {
  static let pillHeight: CGFloat = 24
  static let inset: CGFloat = 8
  /// The slot's height in the sidebar's stack.
  static let slotHeight = pillHeight + inset
  /// The view's height: the slot, the tallest card above it, and room for the
  /// card's shadow and the spring's overshoot.
  static let height: CGFloat = slotHeight + WaitingCardView.openHeight - pillHeight + 16
  /// How fast one card gives way to another (D5).
  static let swapDuration: CFTimeInterval = 0.12

  weak var actions: (any SidebarActions)?

  private let line = CALayer()
  private var card: NSView?
  private(set) var banner: UpdateBanner = .none

  /// Whether the line above the slot shows.
  var showsLine = false {
    didSet { if showsLine != oldValue { updateLine() } }
  }

  init(actions: (any SidebarActions)?) {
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
    let new: NSView? =
      switch banner {
      case .waiting: WaitingCardView(actions: actions)
      case .complete(let version):
        CompleteCardView(showsWhatsNew: UpdateBanner.releaseURL(forVersion: version) != nil, actions: actions)
      case .none: nil
      }
    let previous = card
    card = new
    if let new { addSubview(new) }
    needsLayout = true
    layoutSubtreeIfNeeded()
    guard previous != nil, window != nil else {
      previous?.removeFromSuperview()
      return
    }
    new?.alphaValue = 0
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.swapDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeIn)
      new?.animator().alphaValue = 1
      previous?.animator().alphaValue = 0
    } completionHandler: {
      MainActor.assumeIsolated { previous?.removeFromSuperview() }
    }
  }

  override func layout() {
    super.layout()
    let slotTop = bounds.height - Self.slotHeight
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    line.frame = CGRect(x: 0, y: slotTop, width: bounds.width, height: 1)
    CATransaction.commit()
    let width = max(0, bounds.width - 2 * Self.inset)
    let bottom = bounds.height - Self.inset
    for case let view as BannerCard in subviews {
      let height = view.frameHeight
      view.frame = onPixels(CGRect(x: Self.inset, y: bottom - height, width: width, height: height))
    }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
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

  /// Only the cards take the mouse: the room above the slot is the list's,
  /// and the slot's bottom moves the window, as the sidebar's empty space.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }
}

/// A card of the banner, which its view lays out from the bottom.
@MainActor
private protocol BannerCard: NSView {
  /// The height of the card's frame, which holds it however far it's open.
  var frameHeight: CGFloat { get }
}

// MARK: - The cards' parts

/// The card's look (D4): a pill with a faint fill and border while closed, or
/// a raised card while open. Its corners and the two looks change with
/// `openness`, from 0 for the pill to 1 for the card.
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
/// room, made smaller down to 85% before they truncate, as SwiftUI's
/// `minimumScaleFactor(0.85)`: at the 164 pt minimum the pill is 148 pt wide
/// (D4).
@MainActor
private enum CardText {
  static let fontSize: CGFloat = 13
  static let minimumScale: CGFloat = 0.85

  static func label(_ text: String, color: NSColor) -> TextLabel {
    let label = TextLabel(text, font: .systemFont(ofSize: fontSize), color: color)
    // VoiceOver reads the card's `TextElement` in its place.
    label.setAccessibilityElement(false)
    return label
  }

  /// What VoiceOver reads for a line of text, where SwiftUI put its element.
  static func element(_ text: String) -> ElementView {
    let element = TextElement(.staticText, identifier: "")
    element.setAccessibilityValue(text)
    return element
  }

  private final class TextElement: ElementView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }

  /// Sets `label`'s font to the largest size that fits `room`, as SwiftUI's
  /// `minimumScaleFactor` does: it tries 13 pt, then 1% smaller each time,
  /// down to 85%; past that, the text truncates. A smaller size isn't just a
  /// smaller drawing: its letters sit further apart, so each size is
  /// measured. (Measured on `main` in 180 pt and 195 pt sidebars.)
  static func fit(_ label: TextLabel, in room: CGRect) {
    func width(_ size: CGFloat) -> CGFloat {
      NSAttributedString(string: label.stringValue, attributes: [.font: NSFont.systemFont(ofSize: size)]).size().width
    }
    var percent = 100
    while percent > Int(minimumScale * 100), width(fontSize * CGFloat(percent) / 100) > room.width {
      percent -= 1
    }
    label.font = .systemFont(ofSize: fontSize * CGFloat(percent) / 100)
  }

  /// Where `label` shows, its font fitted to `room`: centred in `room`,
  /// before SwiftUI's rounding, which is where its element is.
  static func unrounded(_ label: TextLabel, in room: CGRect) -> CGRect {
    fit(label, in: room)
    let size = label.intrinsicContentSize
    let width = max(0, min(size.width, room.width))
    return CGRect(
      x: room.minX + (room.width - width) / 2, y: room.minY + (room.height - size.height) / 2, width: width,
      height: size.height)
  }

  /// Places `label` centred in `room`, on its pixels, in `view`'s
  /// coordinates, in the font that fits.
  static func place(_ label: TextLabel, in room: CGRect, of view: NSView) {
    label.frame = view.onPixels(unrounded(label, in: room))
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

/// A plain button whose fill and label dim separately while it's pressed, as
/// SwiftUI's plain buttons.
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

  /// Full Keyboard Access reaches the button, as it reached SwiftUI's, and a
  /// click doesn't focus it. Space presses it, as it does a SwiftUI button.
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
private final class WaitingCardView: ElementView, BannerCard {
  static let title = String(
    localized: "New Clair Version Available", bundle: #bundle,
    comment: "Sidebar update banner: the pill shown while a downloaded update waits for a restart.")
  /// The open card's height: the title row, the line, and the button with
  /// 8 pt around it.
  static let openHeight: CGFloat = UpdateBannerView.pillHeight + 1 + 8 + RestartButton.height + 8
  /// Arc's card is fully drawn within about 120 ms, overshoots slightly and
  /// settles by about 300 ms: SwiftUI's spring of 0.25 s, damped by 0.8.
  static let openResponse: CGFloat = 0.25
  static let openDamping: CGFloat = 0.8
  static let closeDuration: CGFloat = 0.15
  static let reducedMotionDuration: CGFloat = 0.15

  weak var actions: (any SidebarActions)?
  private let background: CardBackground
  private let titleText = CardText.label(WaitingCardView.title, color: .labelColor)
  /// The title as VoiceOver reads it: SwiftUI's element was the whole card.
  private let titleElement = CardText.element(WaitingCardView.title)
  /// The open card's title while the two cross-fade, with Reduce Motion.
  private let openTitleText = CardText.label(WaitingCardView.title, color: .labelColor)
  private let hairline = Hairline()
  private let restart = RestartButton()
  /// The part of the card the pointer opens or keeps open: the pill while
  /// it's closed, and the whole card while it's open.
  private let region = HoverRegion()
  private lazy var progress = BannerAnimation(self) { [weak self] in self?.needsLayout = true }

  private(set) var isOpen = false
  /// How it opens and closes, set as it starts to.
  private var reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

  /// The card's height as it's laid out, which SwiftUI's stack gave it: the
  /// open card's while the pointer is over it.
  private var layoutHeight: CGFloat { isOpen ? Self.openHeight : UpdateBannerView.pillHeight }
  var frameHeight: CGFloat { Self.openHeight }

  init(actions: (any SidebarActions)?) {
    self.actions = actions
    background = CardBackground()
    super.init(.group, identifier: "clair.updateBanner")
    wantsLayer = true
    for shape in [background.pill, background.card] { layer?.addSublayer(shape) }
    restart.onClick = { [weak actions] in actions?.restartToUpdate() }
    region.onHover = { [weak self] in self?.setOpen($0) }
    for view in [region, titleText, openTitleText, hairline, restart, titleElement] { addSubview(view) }
    updateColors()
    show(openness: 0)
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
    reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let curve: BannerAnimation.Curve =
      reducesMotion
      ? .easeInOut(Self.reducedMotionDuration)
      : open ? .spring(response: Self.openResponse, damping: Self.openDamping) : .easeOut(Self.closeDuration)
    progress.go(to: open ? 1 : 0, curve: curve, animated: window != nil)
    needsLayout = true
    NSAccessibility.post(element: self, notification: .layoutChanged)
  }

  override func layout() {
    super.layout()
    show(openness: progress.value)
  }

  /// Lays the card out `openness` of the way from the pill to the open card,
  /// from the bottom of its frame, which is as tall as it's laid out.
  private func show(openness: CGFloat) {
    let width = bounds.width
    let bottom = bounds.height
    let pill = UpdateBannerView.pillHeight
    region.frame = CGRect(x: 0, y: bottom - layoutHeight, width: width, height: layoutHeight)
    titleElement.frame = region.frame
    let contentOpacity = min(max(openness, 0), 1)
    let contentTop = bottom - Self.openHeight + pill
    hairline.frame = CGRect(x: 0, y: contentTop, width: width, height: 1)
    restart.frame = onPixels(CGRect(x: 8, y: contentTop + 1 + 8, width: width - 16, height: RestartButton.height))
    for view in [hairline, restart] {
      view.alphaValue = contentOpacity
      view.isHidden = !isOpen && openness <= 0
    }
    if reducesMotion {
      // The pill and the card cross-fade, each at its own height.
      background.show(
        in: CGRect(x: 0, y: bottom - pill, width: width, height: pill), openness: 0, pillOpacity: 1 - contentOpacity,
        cardOpacity: 0)
      let card = CGRect(x: 0, y: bottom - Self.openHeight, width: width, height: Self.openHeight)
      background.card.frame = card
      background.card.cornerRadius = CardBackground.cardRadius
      background.card.opacity = Float(contentOpacity)
      place(titleText, row: bottom - pill, width: width)
      titleText.alphaValue = 1 - contentOpacity
      openTitleText.isHidden = false
      place(openTitleText, row: card.minY, width: width)
      openTitleText.alphaValue = contentOpacity
    } else {
      let height = pill + (Self.openHeight - pill) * openness
      background.show(in: CGRect(x: 0, y: bottom - height, width: width, height: height), openness: openness)
      place(titleText, row: bottom - height, width: width)
      titleText.alphaValue = 1
      openTitleText.isHidden = true
    }
  }

  /// The title in its 24 pt row, 10 pt clear of each side.
  private func place(_ text: TextLabel, row top: CGFloat, width: CGFloat) {
    CardText.place(text, in: CGRect(x: 10, y: top, width: width - 20, height: UpdateBannerView.pillHeight), of: self)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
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
  private final class HoverRegion: NSView {
    var onHover: (Bool) -> Void = { _ in }
    private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover($0) }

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
    text.setAccessibilityElement(false)
    addSubview(text)
    setAccessibilityIdentifier("clair.updateBanner.restart")
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func accessibilityLabel() -> String? { text.stringValue }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
    CardText.place(text, in: bounds.insetBy(dx: 6, dy: 0), of: self)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func pressChanged() {
    let opacity = isPressed ? IconButtonView.pressedOpacity : 1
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
/// New (D4). Nothing on it animates while it sits open.
private final class CompleteCardView: ElementView, BannerCard {
  /// The close button's size.
  static let closeSize: CGFloat = 20

  var showsWhatsNew: Bool {
    didSet {
      if showsWhatsNew != oldValue {
        hairline.isHidden = !showsWhatsNew
        whatsNew.isHidden = !showsWhatsNew
        superview?.needsLayout = true
      }
    }
  }

  private let background: CardBackground
  private let titleText = CardText.label(
    String(
      localized: "Update Complete!", bundle: #bundle,
      comment: "Sidebar update banner: the card shown after Clair restarted into an update."),
    color: .labelColor)
  private lazy var titleElement = CardText.element(titleText.stringValue)
  private let close = IconButtonView(
    glyph: .symbol("xmark", size: 11, weight: .semibold),
    size: NSSize(width: CompleteCardView.closeSize, height: CompleteCardView.closeSize))
  private let hairline = Hairline()
  private let whatsNew = WhatsNewButton()

  var frameHeight: CGFloat {
    UpdateBannerView.pillHeight + (showsWhatsNew ? 1 + 6 + WhatsNewButton.height + 6 : 0)
  }

  init(showsWhatsNew: Bool, actions: (any SidebarActions)?) {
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
    for view in [titleText, titleElement, close, hairline, whatsNew] { addSubview(view) }
    background.updateColors(for: effectiveAppearance)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}

  override func layout() {
    super.layout()
    let width = bounds.width
    background.show(in: bounds, openness: 1)
    let side = Self.closeSize + 6
    let room = CGRect(x: side, y: 0, width: width - 2 * side, height: UpdateBannerView.pillHeight)
    CardText.place(titleText, in: room, of: self)
    titleElement.frame = CardText.unrounded(titleText, in: room)
    close.frame = onPixels(
      CGRect(
        x: width - 2 - Self.closeSize, y: (UpdateBannerView.pillHeight - Self.closeSize) / 2, width: Self.closeSize,
        height: Self.closeSize))
    hairline.frame = CGRect(x: 0, y: UpdateBannerView.pillHeight, width: width, height: 1)
    whatsNew.frame = onPixels(
      CGRect(x: 4, y: UpdateBannerView.pillHeight + 1 + 6, width: max(0, width - 8), height: WhatsNewButton.height))
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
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
/// highlight (D4).
private final class WhatsNewButton: PlainButtonView {
  static let height: CGFloat = 22

  private let fill = FadingFillView(cornerRadius: 5)
  private let heart = SymbolView()
  private let text = TextLabel(
    String(
      localized: "See What's New", bundle: #bundle,
      comment: "Sidebar update banner: the link that opens the release notes of the update just installed."),
    font: .systemFont(ofSize: 13), color: .controlAccentColor)
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.updateFill(animated: true) }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    heart.show("heart.circle.fill", size: 14)
    heart.color = .controlAccentColor
    text.setAccessibilityElement(false)
    for view in [fill, heart, text] { addSubview(view) }
    setAccessibilityIdentifier("clair.updateComplete.whatsNew")
    updateFill(animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func accessibilityLabel() -> String? { text.stringValue }

  override func layout() {
    super.layout()
    fill.frame = bounds
    // 8 pt from the card's leading edge, with the row's 4 pt inset, and the
    // text 6 pt after the heart.
    if let image = heart.image {
      let box = CGRect(x: 4, y: 0, width: image.alignmentRect.width, height: bounds.height)
      heart.place(in: box)
      let size = text.intrinsicContentSize
      let start = box.maxX + 6
      text.frame = onPixels(
        CGRect(
          x: start, y: (bounds.height - size.height) / 2, width: max(0, min(size.width, bounds.width - 4 - start)),
          height: size.height))
    }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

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
    let opacity = isPressed ? IconButtonView.pressedOpacity : 1
    fill.alphaValue = opacity
    heart.alphaValue = opacity
    text.alphaValue = opacity
  }

  private func updateFill(animated: Bool) {
    fill.show(.primary(opacity: hover.isHovered ? 0.06 : 0), animated: animated)
  }
}

// MARK: - Animation

/// A number from 0 to 1 that goes to its target with a SwiftUI curve, a frame
/// at a time, for a view that lays itself out by it.
@MainActor
private final class BannerAnimation: NSObject {
  enum Curve {
    /// SwiftUI's `spring(response:dampingFraction:)`.
    case spring(response: CGFloat, damping: CGFloat)
    case easeOut(CGFloat)
    case easeInOut(CGFloat)
  }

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
      guard time < response * SpringProgress.settled else { return nil }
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
  /// curves, which SwiftUI's eased animations use.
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
