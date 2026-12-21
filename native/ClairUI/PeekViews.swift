// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Where a Peek and its parent sit in the page card (add-peek design D4), as
/// measured in Arc at a 1723×1030 pt card.
enum PeekLayout {
  /// The Peek's width over the card's: Arc's 1386 pt at a 1723 pt card.
  static let widthFraction: CGFloat = 1386.0 / 1723.0
  /// Between the Peek and the card's top and bottom edges.
  static let verticalInset: CGFloat = 2
  /// How far the parent page shrinks on each side behind the Peek: 9 pt in
  /// Arc at any window size.
  static let parentInset: CGFloat = 9
  static let cornerRadius: CGFloat = 10
  /// The card's shadow: tight and even on every side, as in Arc, about 15%
  /// darker at the card's edge and gone 7.5 pt out.
  static let shadowOpacity: Float = 0.3
  static let shadowRadius: CGFloat = 4
  /// The round buttons beside the Peek's top-trailing corner.
  static let buttonSize = CGSize(width: 34.5, height: 33.5)
  /// From the Peek's trailing edge to the buttons.
  static let buttonGap: CGFloat = 13
  /// From the Peek's top to the first button's.
  static let buttonTop: CGFloat = 7.5
  /// From one button's top to the next one's.
  static let buttonPitch: CGFloat = 43.5

  /// The Peek's frame in a card with `bounds` (top-left origin), in whole
  /// points.
  static func peekFrame(in bounds: CGRect) -> CGRect {
    let width = (bounds.width * widthFraction).rounded()
    let height = max(0, bounds.height - 2 * verticalInset)
    return CGRect(
      x: (bounds.midX - width / 2).rounded(), y: bounds.minY + verticalInset, width: width, height: height)
  }

  /// The parent page's frame behind the Peek: the card less `parentInset` on
  /// each side.
  static func parentFrame(in bounds: CGRect) -> CGRect {
    bounds.insetBy(dx: min(parentInset, bounds.width / 2), dy: min(parentInset, bounds.height / 2))
  }

  /// Whether Confirm grows over the Peek in an area `width` wide: whether
  /// the room after the buttons' gap, beside a centred Peek as wide as its
  /// constraints make it, is less than Confirm needs, `confirm` points
  /// (Arc's room for it, or the pill's width where a longer language makes
  /// it wider). The Peek is `widthFraction` of the area, and no wider than
  /// leaves its buttons room (`PeekView`).
  static func confirmGrowsTowardPeek(inWidth width: CGFloat, confirm: CGFloat = confirmWidth) -> Bool {
    let peek = min(width * widthFraction, width - 2 * (buttonGap + buttonSize.width))
    return width - (width + peek) / 2 - buttonGap < max(confirmWidth, confirm)
  }

  /// The buttons' frames beside a Peek at `peek`, top first: Close, then
  /// Expand.
  static func buttonFrames(beside peek: CGRect, count: Int = 2) -> [CGRect] {
    (0..<count).map { index in
      CGRect(
        x: peek.maxX + buttonGap, y: peek.minY + buttonTop + CGFloat(index) * buttonPitch,
        width: buttonSize.width, height: buttonSize.height)
    }
  }

  /// The transform that shrinks a page of `size` into `parentFrame`, for a
  /// layer whose anchor point is `anchor`: a scale about the page's centre.
  static func parentTransform(size: CGSize, anchor: CGPoint) -> CATransform3D {
    guard size.width > 0, size.height > 0 else { return CATransform3DIdentity }
    let target = parentFrame(in: CGRect(origin: .zero, size: size))
    let scaleX = target.width / size.width
    let scaleY = target.height / size.height
    // p' = s·p + d about the layer's origin; the layer applies the transform
    // about its anchor point, so the translation makes up the difference.
    let pivot = CGPoint(x: anchor.x * size.width, y: anchor.y * size.height)
    let dx = target.minX - (1 - scaleX) * pivot.x
    let dy = target.minY - (1 - scaleY) * pivot.y
    return CATransform3DConcat(CATransform3DMakeScale(scaleX, scaleY, 1), CATransform3DMakeTranslation(dx, dy, 0))
  }

  /// The transform that shrinks a layer at `frame` towards `point` (both in
  /// its superlayer's coordinates) to `scale`, for a layer whose `position`
  /// is `position`: what the Peek grows from and shrinks back to.
  static func growTransform(from point: CGPoint, position: CGPoint, scale: CGFloat) -> CATransform3D {
    let dx = (1 - scale) * (point.x - position.x)
    let dy = (1 - scale) * (point.y - position.y)
    return CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1), CATransform3DMakeTranslation(dx, dy, 0))
  }

  // The animations, from 60 fps recordings of Arc (add-peek design D5).
  /// How long the Peek takes to grow: it covers two thirds of the way in the
  /// first quarter, then settles.
  static let openDuration: TimeInterval = 0.19
  static let openTiming = (0.3, 1.0, 0.75, 1.0)
  /// How long the parent page and the wash take to shrink and fade in, or
  /// back.
  static let parentDuration: TimeInterval = 0.16
  static let parentTiming = (0.25, 0.8, 0.5, 1.0)
  /// How long the closing Peek takes to shrink back; it fades out in the
  /// middle of it.
  static let closeDuration: TimeInterval = 0.15
  /// The fades that replace them with Reduce Motion on.
  static let reducedMotionDuration: TimeInterval = 0.15
  /// Room the Confirm pill grows into beside the column.
  static let confirmWidth: CGFloat = 110
  /// How small the Peek starts: about a link's size in Arc, which grows it
  /// from the link.
  static let startScale: CGFloat = 0.1
  /// The glyphs' point sizes: 12 pt and 14 pt across in Arc.
  static let closeGlyphSize: CGFloat = 15
  static let expandGlyphSize: CGFloat = 14.5

  static func timing(_ points: (Double, Double, Double, Double)) -> CAMediaTimingFunction {
    CAMediaTimingFunction(
      controlPoints: Float(points.0), Float(points.1), Float(points.2), Float(points.3))
  }
}

/// The Peek's card and its buttons (add-peek design D4), over the page
/// area (adopt-idiomatic-appkit-window D4): the page area pins it to the
/// panes' edges, above both, so a Peek covers a split's whole page area
/// (add-split-view D11) and a single page's card. Only the card and the
/// buttons take clicks; a press anywhere else goes to the panes below.
///
/// The card is centred, `PeekLayout.widthFraction` of the area wide and 2
/// points from its top and bottom, and narrower where that would leave its
/// buttons no room in the area, so they never leave the window
/// (`browser-window`, "Window contents follow the window's size"). The
/// buttons sit 13 points after its trailing edge, or, with too little room
/// there for Confirm, Confirm grows over the Peek instead.
final class PeekView: NSView {
  /// The card: its shadow outside, the masked container inside.
  let card = PeekCardView()
  /// Holds the Peek's toolbar and its page's surface, masked to the card's
  /// corners: the group VoiceOver and the runtime suite find a Peek by.
  let container = FlippedView()
  /// The Peek's page, its DevTools, infobars and crashed view.
  let surface = PageSurfaceView()
  private let toolbarLine = DynamicFillView(color: ToolbarFill.line)
  /// The surface's top at the container's, while no toolbar shows.
  private var surfaceAtTop: NSLayoutConstraint!
  /// The toolbar's place, and the surface's top at its bottom, while it's
  /// here.
  private var toolbarPlace: [NSLayoutConstraint] = []
  private var surfaceBelowHeader: NSLayoutConstraint?
  /// The buttons' place: beside the card, or ending where Close does while
  /// Confirm grows over the Peek.
  private var beside: [NSLayoutConstraint] = []
  private var towardPeek: [NSLayoutConstraint] = []
  private var controlsTop: NSLayoutConstraint?

  /// Whether a Peek shows.
  var isShowing = false {
    didSet {
      guard isShowing != oldValue else { return }
      card.isHidden = !isShowing
      controls?.isHidden = !isShowing
      needsLayout = true
    }
  }

  /// Whether another page shares the Peek's tab, which draws the yellow
  /// border around its card (show-shared-tab-as-arc D3); false in page full
  /// screen, which has none.
  var isShared = false {
    didSet {
      guard isShared != oldValue else { return }
      SharedTabBorderView.show(
        isShared, &sharedBorder, over: container, in: card, cornerRadius: PeekLayout.cornerRadius)
    }
  }
  private(set) var sharedBorder: SharedTabBorderView?

  /// The Peek's toolbar, across the top of its card (add-page-toolbar D3),
  /// as tall as its controls make it (adopt-idiomatic-appkit-window D5).
  var toolbar: NSView? {
    didSet {
      guard toolbar !== oldValue else { return }
      // It goes to another Peek with its own constraints; this one's place
      // for it goes here.
      surfaceBelowHeader?.isActive = false
      NSLayoutConstraint.deactivate(toolbarPlace)
      toolbarPlace = []
      surfaceBelowHeader = nil
      if let oldValue, oldValue.superview === container { oldValue.removeFromSuperview() }
      if let toolbar {
        container.addSubview(constrained: toolbar, positioned: .below, relativeTo: toolbarLine)
        toolbarPlace = PageCardView.header(toolbar, in: container)
        NSLayoutConstraint.activate(toolbarPlace)
        surfaceBelowHeader = surface.topAnchor.constraint(equalTo: toolbar.bottomAnchor)
      }
      updateHeader()
    }
  }
  /// Whether the Peek shows its toolbar, as its card does.
  var showsToolbar = false {
    didSet { if showsToolbar != oldValue { updateHeader() } }
  }

  /// The column of buttons beside the card, as tall as its buttons.
  var controls: PeekControlsView? {
    didSet {
      guard controls !== oldValue else { return }
      // This Peek's place for it goes here; it takes another Peek's.
      NSLayoutConstraint.deactivate(beside + towardPeek + [controlsTop].compactMap { $0 })
      if let oldValue, oldValue.superview === self { oldValue.removeFromSuperview() }
      beside = []
      towardPeek = []
      controlsTop = nil
      guard let controls else { return }
      addSubview(constrained: controls)
      controls.isHidden = !isShowing
      let gap = PeekLayout.buttonGap
      beside = [
        controls.leadingAnchor.constraint(equalTo: card.trailingAnchor, constant: gap),
        controls.trailingAnchor.constraint(equalTo: trailingAnchor),
      ]
      // As wide as Confirm, which a longer language makes wider than Arc's
      // room for it.
      towardPeek = [
        controls.trailingAnchor.constraint(
          equalTo: card.trailingAnchor, constant: gap + PeekLayout.buttonSize.width),
        controls.widthAnchor.constraint(
          equalToConstant: max(PeekLayout.confirmWidth, controls.close.confirmWidth)),
      ]
      let top = controls.topAnchor.constraint(equalTo: card.topAnchor, constant: PeekLayout.buttonTop)
      NSLayoutConstraint.activate([top] + (growsTowardPeek ? towardPeek : beside))
      controlsTop = top
      // Which way Confirm grows here is this Peek's width's.
      needsLayout = true
    }
  }

  /// Called when Confirm should grow over the Peek (true) or beside the
  /// buttons, as the room beside them changes, while the Peek shows.
  var onConfirmDirectionChange: ((Bool) -> Void)?
  /// Whether Confirm grows over the Peek, as in a window too narrow for it
  /// beside the buttons.
  private(set) var growsTowardPeek = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    container.wantsLayer = true
    container.layer?.masksToBounds = true
    container.layer?.cornerRadius = PeekLayout.cornerRadius
    container.layer?.cornerCurve = .continuous
    container.setAccessibilityElement(true)
    container.setAccessibilityRole(.group)
    container.setAccessibilityLabel(
      String(
        localized: "Peek", bundle: #bundle,
        comment: "VoiceOver label of a Peek, the preview of a link that opens over the page."))
    container.setAccessibilityIdentifier("clair.peek")
    card.isHidden = true
    addSubview(constrained: card)
    card.addSubview(constrained: container)
    container.addSubview(constrained: surface)
    container.addSubview(constrained: toolbarLine)
    surfaceAtTop = surface.topAnchor.constraint(equalTo: container.topAnchor)
    let inset = PeekLayout.verticalInset
    // Below the sidebar's chosen width: above it, the Peek would rather
    // widen the page area than narrow, and push the sidebar.
    let width = card.widthAnchor.constraint(equalTo: widthAnchor, multiplier: PeekLayout.widthFraction)
    width.priority = .pageContent
    // Its buttons stay in the area: a narrower card rather than buttons
    // past the window's edge. Below required, so an area too small even
    // for the buttons alone has no conflict.
    let room = card.trailingAnchor.constraint(
      lessThanOrEqualTo: trailingAnchor, constant: -PeekLayout.buttonGap - PeekLayout.buttonSize.width)
    room.priority = .init(NSLayoutConstraint.Priority.required.rawValue - 1)
    NSLayoutConstraint.activate(
      PageCardView.pin(container, to: card) + [
        card.centerXAnchor.constraint(equalTo: centerXAnchor),
        card.topAnchor.constraint(equalTo: topAnchor, constant: inset),
        card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        width, room,
        surfaceAtTop,
        surface.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        surface.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        surface.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        toolbarLine.topAnchor.constraint(equalTo: surface.topAnchor),
        toolbarLine.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        toolbarLine.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        toolbarLine.heightAnchor.constraint(equalToConstant: 1),
      ])
    updateHeader()
    updateBacking()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The toolbar and its line, above the Peek's page, its infobars and its
  /// crashed view, or neither.
  private func updateHeader() {
    let shows = showsToolbar && toolbar != nil
    PageCardView.place(surfaceAtTop: surfaceAtTop, belowHeader: surfaceBelowHeader, showsHeader: shows)
    toolbar?.isHidden = !shows
    toolbarLine.isHidden = !shows
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBacking()
  }

  /// The card is the page's background colour under the page, so in the
  /// frames between Chromium taking a closing Peek's page away and the card
  /// animating it out, it shows a card, not its bare shadow.
  private func updateBacking() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      container.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    }
  }

  /// Confirm grows over the Peek once the room beside the buttons is less
  /// than it needs, which the view's width decides: the buttons take their
  /// place in the same pass.
  override func layout() {
    if isShowing, controls != nil {
      let toward = PeekLayout.confirmGrowsTowardPeek(
        inWidth: bounds.width, confirm: controls?.close.confirmWidth ?? PeekLayout.confirmWidth)
      if toward != growsTowardPeek {
        growsTowardPeek = toward
        NSLayoutConstraint.deactivate(toward ? beside : towardPeek)
        NSLayoutConstraint.activate(toward ? towardPeek : beside)
        onConfirmDirectionChange?(toward)
      }
    }
    super.layout()
  }

  /// The card and the buttons take presses; nothing else does.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard isShowing, !isHidden else { return nil }
    let local = convert(point, from: superview)
    if let controls, !controls.isHidden, let hit = controls.hitTest(local) {
      return hit
    }
    if !card.isHidden, card.frame.contains(local) {
      return card.hitTest(local) ?? card
    }
    return nil
  }
}

/// The Peek's card: a tight, even shadow around its rounded corners. The
/// shadow is set with its path in `layout()`: AppKit took the opacity set as
/// the view was made back to 0 (seen in a unit test), so the card cast
/// none.
final class PeekCardView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    guard let layer else { return }
    layer.shadowColor = NSColor.black.cgColor
    layer.shadowOpacity = PeekLayout.shadowOpacity
    layer.shadowRadius = PeekLayout.shadowRadius
    layer.shadowOffset = .zero
    layer.shadowPath = CGPath(
      roundedRect: bounds, cornerWidth: PeekLayout.cornerRadius, cornerHeight: PeekLayout.cornerRadius, transform: nil)
  }
}

/// What the Peek's buttons do.
@MainActor
protocol PeekActions: AnyObject {
  func closePeek()
  func expandPeek()
  /// The Peek as a tab in a split with its parent (add-split-view D11).
  func openPeekInSplit()
}

/// The column of round buttons beside the Peek (add-peek design D4, D6):
/// Close, which turns into a red Confirm pill while an Esc the page kept
/// arms the next one, Expand, and, outside a split, Open in Split View
/// (add-split-view D11). A vertical stack of the buttons, one pitch apart,
/// at its leading edge, or at its trailing one while Confirm grows toward
/// the Peek, which the Peek's view places by constraints; the card
/// animates its layer as the Peek opens (migrate-window-to-appkit D15).
/// It reads the window's split as it updates its constraints, and follows
/// Confirm from a `ModelEffect`, since Close's shapes move to their new
/// place over 0.1 s (adopt-idiomatic-appkit-window D9).
final class PeekControlsView: NSView {
  let close = PeekCloseButtonView()
  let expand = PeekButtonView(
    symbol: "arrow.up.left.and.arrow.down.right", size: PeekLayout.expandGlyphSize,
    identifier: "clair.peekExpand")
  let split = PeekButtonView(symbol: "rectangle.split.2x1", size: PeekLayout.expandGlyphSize, identifier: "clair.peekSplit")
  weak var actions: (any PeekActions)?

  private let confirm: PeekConfirmState
  /// The window's, for whether the parent is in a split, where Open in
  /// Split View doesn't show.
  private weak var model: BrowserWindowModel?
  private let column = NSStackView()
  private var confirmEffect: ModelEffect?
  /// Whether Confirm grows over the Peek, as in a window too narrow for it
  /// beside the buttons; the column's trailing edge stays put then.
  private(set) var growsTowardPeek = false

  init(confirm: PeekConfirmState, model: BrowserWindowModel?, actions: (any PeekActions)?) {
    self.confirm = confirm
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    // Arc's tooltips, read by hovering its buttons, and what VoiceOver reads.
    expand.help = String(
      localized: "Expand", bundle: #bundle,
      comment: "Tooltip of the button beside a Peek, the preview of a link over the page, that opens it as a tab.")
    expand.shortcut = ["⌘", "O"]
    expand.accessibilityText = String(
      localized: "Expand Peek into a tab", bundle: #bundle,
      comment: """
        VoiceOver label of the button beside a Peek, the preview of a link over the page, that opens it as a \
        tab.
        """)
    split.help = String(
      localized: "Open in Split View", bundle: #bundle,
      comment: """
        Tooltip of the button beside a Peek, the preview of a link over the page, that shows it beside the \
        page.
        """)
    split.accessibilityText = String(
      localized: "Open Peek in Split View", bundle: #bundle,
      comment: """
        VoiceOver label of the button beside a Peek, the preview of a link over the page, that shows it beside \
        the page.
        """)
    close.onClick = { [weak self] in self?.actions?.closePeek() }
    expand.onClick = { [weak self] in self?.actions?.expandPeek() }
    split.onClick = { [weak self] in self?.actions?.openPeekInSplit() }
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = PeekLayout.buttonPitch - PeekLayout.buttonSize.height
    column.wantsLayer = true
    column.layer?.masksToBounds = false
    for button in buttons {
      column.addArrangedSubview(button)
    }
    addSubview(constrained: column)
    NSLayoutConstraint.activate([
      column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
      column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Top first, as they show and as VoiceOver reads them.
  private var buttons: [PeekButtonView] { [close, expand, split] }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      confirmEffect?.stop()
    } else if let confirmEffect {
      confirmEffect.start()
    } else {
      confirmEffect = ModelEffect { [weak self] in self?.followConfirm() }
    }
  }

  /// Open in Split View, which a split doesn't show.
  override func updateConstraints() {
    split.setHidden(model?.shownSplit != nil)
    super.updateConstraints()
  }

  /// Follows Confirm and its direction. Close takes its new place at once,
  /// and its shapes move there over 0.1 s.
  private func followConfirm() {
    let confirming = confirm.isShowing
    let towardPeek = confirm.growsTowardPeek
    ModelEffect.untracked { [weak self] in self?.show(confirming: confirming, towardPeek: towardPeek) }
  }

  private func show(confirming: Bool, towardPeek: Bool) {
    guard confirming != close.isConfirming || towardPeek != growsTowardPeek else { return }
    let before = close.convert(close.bounds, to: self)
    let animated =
      confirming != close.isConfirming && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    growsTowardPeek = towardPeek
    close.show(confirming: confirming, towardPeek: towardPeek)
    column.alignment = towardPeek ? .trailing : .leading
    layoutSubtreeIfNeeded()
    let after = close.convert(close.bounds, to: self)
    close.settle(movingBy: animated ? CGPoint(x: before.minX - after.minX, y: before.minY - after.minY) : nil)
  }

  /// A button, or nothing: a click between or beside the buttons goes to
  /// what's under them.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden else { return nil }
    let local = column.convert(point, from: superview)
    for button in buttons.reversed() where !button.isHidden {
      if let hit = button.hitTest(local) { return hit }
    }
    return nil
  }

  // MARK: Accessibility

  /// A group, which the runtime tests and `compare.sh` read here
  /// (migrate-window-to-appkit D10), holding its buttons.
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .group }
  override func accessibilityChildren() -> [Any]? { buttons.filter { !$0.isHidden } }
}

/// A round button beside the Peek, as in Arc: a white disc (dark grey in Dark
/// Mode) with a soft shadow and a hairline, darker under the pointer at once,
/// and its glyph in the accent colour. Only the disc takes clicks. It shows
/// its own tooltip, and VoiceOver reads a longer label.
class PeekButtonView: IconButton {
  let face: PeekButtonFace

  init(symbol: String, size: CGFloat, identifier: String, confirm: String? = nil) {
    face = PeekButtonFace(symbol: symbol, size: size, confirm: confirm)
    super.init(glyph: .view(face), size: PeekLayout.buttonSize)
    hasHoverBackground = false
    dimsWhenInactive = false
    setAccessibilityIdentifier(identifier)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Only the disc's shape, or the pill's, takes a click.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return face.shape.contains(convert(point, from: superview)) ? hit : nil
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    face.isHovered = isHovered && isEnabled
  }
}

/// Close, which grows into a red pill reading "× Confirm" while another Esc
/// closes the Peek, and has no tooltip then. The pill grows from the × over
/// 0.1 s and shrinks back as fast, as in Arc: to the trailing side or, with
/// too little room there, over the Peek.
final class PeekCloseButtonView: PeekButtonView {
  /// What VoiceOver reads.
  static let help = String(
    localized: "Close Peek", bundle: #bundle,
    comment: "VoiceOver label of the × beside a Peek, the preview of a link over the page. Closes the Peek.")
  static let confirmHelp = String(
    localized: "Confirm close Peek", bundle: #bundle,
    comment: "VoiceOver label of the Peek's close button after the first Esc. Pressing it closes the Peek.")

  /// Whether it shows Confirm.
  var isConfirming: Bool { face.isConfirming }

  init() {
    super.init(
      symbol: "xmark", size: PeekLayout.closeGlyphSize, identifier: "clair.peekClose",
      confirm: String(
        localized: "Confirm", bundle: #bundle,
        comment: """
          The Peek's close button, grown red after the first Esc. Pressing Esc again or clicking closes the \
          Peek.
          """))
    help = String(localized: "Close", bundle: #bundle, comment: "Button or menu item that closes the thing it's on.")
    shortcut = ["⌘", "W"]
    accessibilityText = Self.help
  }

  /// The pill's width, which the button takes while it shows Confirm.
  var confirmWidth: CGFloat { face.confirmWidth }

  /// Shows Confirm, growing over the Peek or away from it, or the ×, and
  /// takes the pill's width or the disc's. The owner then lays it out and
  /// lets it `settle`.
  func show(confirming: Bool, towardPeek: Bool) {
    face.isConfirming = confirming
    face.growsTowardPeek = towardPeek
    showsTooltip = !confirming
    accessibilityText = confirming ? Self.confirmHelp : Self.help
    buttonSize = NSSize(width: confirming ? confirmWidth : PeekLayout.buttonSize.width, height: PeekLayout.buttonSize.height)
  }

  /// Puts the face's shapes where the button's place and state want them,
  /// moving them over 0.1 s from where they showed, `offset` from where the
  /// button is now, if given.
  func settle(movingBy offset: CGPoint?) {
    face.settle(movingFrom: offset)
  }
}

/// What a Peek button draws, under the pointer's clicks: the disc with its
/// shadow, hover and hairline, the glyph, and for Close the red pill with
/// "Confirm". The shapes are layers of its own, so Close's can move and fade
/// together (migrate-window-to-appkit D15): the pill and "Confirm" fade in where they end and out
/// where they were, the disc fades the other way where it is, and the ×
/// moves and changes colour.
final class PeekButtonFace: NSView {
  /// "Confirm" in the pill.
  static let confirmFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
  /// Between the × and "Confirm".
  static let confirmSpacing: CGFloat = 5
  /// From the pill's ends to what it says.
  static let confirmPadding: CGFloat = 12
  /// How long Confirm takes to grow, and to shrink back.
  static let confirmDuration: CFTimeInterval = 0.1
  static let discShadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.16, 3, 1)
  static let pillShadowOpacity: Float = 0.18
  /// The red pill's opacity under the pointer.
  static let pillHoverOpacity: CGFloat = 0.85

  /// The disc, its hover and its hairline, which fade together.
  private let discGroup = CALayer()
  private let disc = CALayer()
  /// The label colour at 8% over the disc, under the pointer, at once.
  private let hover = CALayer()
  private let hairline = CALayer()
  /// The red pill, with its shadow.
  private let pill = CALayer()
  /// The glyph, in its colour, through a mask of its shape.
  private let glyph = CALayer()
  private let glyphMask = CALayer()
  private let image: NSImage?
  /// "Confirm", for Close, after the × in the pill.
  let confirmLabel: NSTextField?
  /// The label's place from the face's leading edge.
  private var labelLeading: NSLayoutConstraint?

  var isHovered = false {
    didSet { if isHovered != oldValue { updateFills() } }
  }
  /// Whether the pill shows, and which way it grows. Set by Close, which
  /// then lets the face `settle`.
  fileprivate(set) var isConfirming = false {
    // "Confirm" goes after the × as the pill comes.
    didSet { if isConfirming { labelLeading?.constant = labelInset } }
  }
  fileprivate(set) var growsTowardPeek = false

  init(symbol: String, size: CGFloat, confirm: String? = nil) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: .semibold))
    confirmLabel = confirm.map {
      NSTextField.label($0, font: Self.confirmFont, color: .white, isElement: false, takesClicks: false)
    }
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [disc, hover, hairline, pill] {
      shape.cornerCurve = .continuous
    }
    // Each part of the disc casts its own shadow: the hover's and the
    // hairline's shade the disc under them (migrate-window-to-appkit D15).
    // Theirs follow what they draw, so they have no path.
    for shape in [disc, hover, hairline, pill] {
      shape.shadowColor = NSColor.black.cgColor
      shape.shadowRadius = Self.discShadow.radius
      shape.shadowOffset = CGSize(width: 0, height: Self.discShadow.y)
    }
    for shape in [disc, hover, hairline] {
      shape.shadowOpacity = Self.discShadow.opacity
    }
    hairline.borderWidth = 0.5
    hover.opacity = 0
    pill.opacity = 0
    glyph.mask = glyphMask
    for shape in [disc, hover, hairline] {
      discGroup.addSublayer(shape)
    }
    for shape in [discGroup, pill, glyph] {
      layer?.addSublayer(shape)
    }
    if let confirmLabel {
      confirmLabel.wantsLayer = true
      confirmLabel.alphaValue = 0
      confirmLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
      addSubview(constrained: confirmLabel)
      let leading = confirmLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: labelInset)
      NSLayoutConstraint.activate([leading, confirmLabel.centerYAnchor.constraint(equalTo: centerYAnchor)])
      labelLeading = leading
    }
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The shape that takes clicks: the pill while it shows, the disc
  /// otherwise.
  var shape: CGPath {
    let rect = isConfirming ? bounds : discFrame
    return CGPath.continuousRoundedRect(rect, cornerRadius: rect.height / 2)
  }

  /// The pill's width: the × and "Confirm", 5 pt apart, with 12 pt at each
  /// end, and at least the disc's.
  var confirmWidth: CGFloat {
    let text = confirmLabel?.intrinsicContentSize.width ?? 0
    let width = 2 * Self.confirmPadding + glyphWidth + Self.confirmSpacing + text
    return max(width, PeekLayout.buttonSize.width)
  }

  /// The glyph's width in a row: its alignment rectangle's, by which
  /// `SymbolDrawing` centres a symbol too.
  private var glyphWidth: CGFloat { image?.alignmentRect.width ?? 0 }

  /// Where "Confirm" starts in the pill: after the × and the spacing.
  private var labelInset: CGFloat { Self.confirmPadding + glyphWidth + Self.confirmSpacing }

  /// The disc: the whole button, or, while the pill shows, the end of it the
  /// pill grew from.
  private var discFrame: CGRect {
    let size = PeekLayout.buttonSize
    guard isConfirming else { return CGRect(origin: .zero, size: size) }
    return CGRect(x: growsTowardPeek ? bounds.maxX - size.width : 0, y: 0, width: size.width, height: size.height)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    updateColors()
    needsLayout = true
  }

  private func updateColors() {
    let scale = window?.backingScaleFactor ?? 2
    let appearance = effectiveAppearance
    appearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      // A grey in sRGB, as the window's greys are (migrate-window-to-appkit D9).
      disc.backgroundColor =
        (appearance.isDark ? NSColor(srgbRed: 0.22, green: 0.22, blue: 0.22, alpha: 1) : NSColor.white).cgColor
      hover.backgroundColor = NSColor.primary(opacity: IconButton.hoverOpacity).cgColor
      hairline.borderColor = NSColor.primary(opacity: appearance.isDark ? 0.12 : 0.06).cgColor
      glyph.backgroundColor = glyphColor.cgColor
      if let image {
        glyphMask.contents = SymbolDrawing.image(of: image, color: .white, scale: scale, appearance: appearance)
        glyphMask.contentsScale = scale
      }
      CATransaction.commit()
    }
    updateFills()
  }

  /// The glyph's colour: the accent on the disc (migrate-window-to-appkit
  /// D9), white on the pill.
  private var glyphColor: NSColor { isConfirming ? .white : .controlAccentColor }

  /// The hover's fills, which change at once.
  private func updateFills() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    hover.opacity = isHovered ? 1 : 0
    let pillOpacity = isHovered ? Self.pillHoverOpacity : 1
    pill.backgroundColor = NSColor.systemRed.withAlphaComponent(pillOpacity).cgColor
    // As faint as the fill: the shadow falls from the translucent fill.
    pill.shadowOpacity = Self.pillShadowOpacity * Float(pillOpacity)
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    settle(movingFrom: nil)
  }

  /// Where the glyph goes to be in the middle of `rect`
  /// (migrate-window-to-appkit D15): across by its alignment rectangle's
  /// width, as `SymbolDrawing` places a symbol, and up and down by its
  /// alignment rectangle too, on whole pixels, half a pixel going down.
  /// Rectangle-split's sits a pixel higher than its image's middle would put
  /// it.
  private func glyphRect(in rect: CGRect) -> CGRect {
    guard let image else { return .zero }
    let scale = window?.backingScaleFactor ?? 2
    var frame = SymbolDrawing.rect(of: image, centredIn: rect, scale: scale)
    let alignment = image.alignmentRect
    // The alignment rectangle's top, from the image's: an image's rectangles
    // are from its bottom.
    let inset = image.size.height - alignment.maxY
    frame.origin.y = ((rect.minY + (rect.height - alignment.height) / 2 - inset) * scale + 0.5).rounded(.down) / scale
    return frame
  }

  /// Puts each shape where the state wants it. With `offset`, from where the
  /// face was to where it is, the shapes start where they showed and move
  /// or fade over 0.1 s.
  func settle(movingFrom offset: CGPoint?) {
    let disc = discFrame
    let glyphFrame: CGRect
    var pillFrame = pill.frame
    if isConfirming {
      // The × 12 pt in from the pill's leading end, "Confirm" 5 pt after it
      // (by its constraints), both in the middle of its height.
      glyphFrame = glyphRect(in: CGRect(x: Self.confirmPadding, y: 0, width: glyphWidth, height: bounds.height))
      pillFrame = bounds
    } else {
      glyphFrame = glyphRect(in: disc)
      if let offset {
        // The pill and "Confirm" fade where they were.
        pillFrame = pillFrame.offsetBy(dx: offset.x, dy: offset.y)
        labelLeading?.constant = labelInset + offset.x
      }
    }
    let oldGlyph = offset.map { (glyph.presentation() ?? glyph).frame.offsetBy(dx: $0.x, dy: $0.y) }
    let oldGlyphColor = (glyph.presentation() ?? glyph).backgroundColor
    let oldPillOpacity = (pill.presentation() ?? pill).opacity
    let oldDiscOpacity = (discGroup.presentation() ?? discGroup).opacity
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    discGroup.frame = disc
    for shape in [self.disc, hover, hairline] {
      shape.frame = discGroup.bounds
      shape.cornerRadius = disc.height / 2
    }
    self.disc.shadowPath = CGPath.continuousRoundedRect(discGroup.bounds, cornerRadius: disc.height / 2)
    discGroup.opacity = isConfirming ? 0 : 1
    pill.frame = pillFrame
    pill.cornerRadius = pillFrame.height / 2
    pill.shadowPath = CGPath.continuousRoundedRect(
      CGRect(origin: .zero, size: pillFrame.size), cornerRadius: pillFrame.height / 2)
    pill.opacity = isConfirming ? 1 : 0
    glyph.frame = glyphFrame
    glyphMask.frame = glyph.bounds
    glyph.backgroundColor = glyphColor.cgColor
    CATransaction.commit()
    guard let confirmLabel else { return }
    let labelAlpha: CGFloat = isConfirming ? 1 : 0
    guard let oldGlyph else {
      if confirmLabel.alphaValue != labelAlpha { confirmLabel.alphaValue = labelAlpha }
      return
    }
    let timing = CAMediaTimingFunction(name: .easeOut)
    func animate(_ layer: CALayer, _ keyPath: String, from: Any?, to: Any?) {
      let animation = CABasicAnimation(keyPath: keyPath)
      animation.fromValue = from
      animation.toValue = to
      animation.duration = Self.confirmDuration
      animation.timingFunction = timing
      layer.add(animation, forKey: "confirm.\(keyPath)")
    }
    animate(pill, "opacity", from: oldPillOpacity, to: pill.opacity)
    animate(discGroup, "opacity", from: oldDiscOpacity, to: discGroup.opacity)
    animate(
      glyph, "position", from: CGPoint(x: oldGlyph.midX, y: oldGlyph.midY),
      to: CGPoint(x: glyphFrame.midX, y: glyphFrame.midY))
    animate(glyph, "backgroundColor", from: oldGlyphColor, to: glyph.backgroundColor)
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.confirmDuration
      context.timingFunction = timing
      confirmLabel.animator().alphaValue = labelAlpha
    }
  }
}

