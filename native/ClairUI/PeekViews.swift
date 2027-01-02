// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Where a Peek and its parent sit in the page card, as measured in Arc at a
/// 1723×1030 pt card.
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
  static let buttonSize = CGSize(width: 34, height: 33)
  /// From the Peek's trailing edge to the buttons.
  static let buttonGap: CGFloat = 13
  /// From the Peek's top to the first button's.
  static let buttonTop: CGFloat = 7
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

  /// The Peek's width in an area `width` wide: `widthFraction` of it, and no
  /// wider than leaves its buttons room.
  static func peekWidth(inWidth width: CGFloat) -> CGFloat {
    max(0, min(width * widthFraction, width - 2 * (buttonGap + buttonSize.width)))
  }

  /// Whether Confirm grows over the Peek in an area `width` wide: whether
  /// the room after the buttons' gap, beside a centred Peek as wide as its
  /// constraints make it, is less than Confirm needs, `confirm` points
  /// (Arc's room for it, or the pill's width where a longer language makes
  /// it wider).
  static func confirmGrowsTowardPeek(inWidth width: CGFloat, confirm: CGFloat = confirmWidth) -> Bool {
    let peek = peekWidth(inWidth: width)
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

  // The animations, from 60 fps recordings of Arc.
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
  /// The page of an expanded Peek is full size at once, and its card swells
  /// around it, to `swellScale` at `swellPeak`, and settles.
  static let swellDuration: TimeInterval = 0.24
  static let swellPeak: TimeInterval = 0.11
  static let swellScale: CGFloat = 1.014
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

/// The Peek's card and its buttons, over the page area: the page area pins it
/// to the panes' edges, above both, so a Peek covers a split's whole page
/// area and a single page's card. Only the card and the buttons take clicks;
/// a press anywhere else goes to the panes below.
///
/// The card is centred, `PeekLayout.widthFraction` of the area wide and 2
/// points from its top and bottom, and narrower where that would leave its
/// buttons no room in the area, so they never leave the window
/// (`browser-window`, "Window contents follow the window's size"). `layout()`
/// gives it that width from the area's, so nothing in the card or beside it
/// has a say. The buttons sit 13 points after its trailing edge, or, with too
/// little room there for Confirm, Confirm grows over the Peek instead.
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
  /// The card's width, which `layout()` works out. Required: as a constraint
  /// that could give way, AppKit could leave it unmet after the buttons'
  /// constraints changed sides during a layout pass, and the card shrank to
  /// its toolbar's insets or grew up to its buttons.
  private var cardWidth: NSLayoutConstraint!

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
  /// border around its card; false in page full screen, which has none.
  var isShared = false {
    didSet {
      guard isShared != oldValue else { return }
      SharedTabBorderView.show(
        isShared, &sharedBorder, over: container, in: card, cornerRadius: PeekLayout.cornerRadius)
    }
  }
  private(set) var sharedBorder: SharedTabBorderView?

  /// The Peek's toolbar, across the top of its card, as tall as its controls
  /// make it.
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
        (toolbar as? PageHeaderView)?.line = toolbarLine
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
      let end = controls.trailingAnchor.constraint(equalTo: trailingAnchor)
      end.priority = Self.roomPriority
      beside = [controls.leadingAnchor.constraint(equalTo: card.trailingAnchor, constant: gap), end]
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

  /// The buttons' hold on their room in the area: below the sidebar's
  /// width, so that a page too narrow for the buttons alone doesn't push the
  /// sidebar.
  private static let roomPriority = NSLayoutConstraint.Priority.pageContent + 10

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
    cardWidth = card.widthAnchor.constraint(equalToConstant: 0)
    NSLayoutConstraint.activate(
      PageCardView.pin(container, to: card) + [
        card.centerXAnchor.constraint(equalTo: centerXAnchor),
        card.topAnchor.constraint(equalTo: topAnchor, constant: inset),
        card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        cardWidth,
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

  /// The card's width is the view's share. Confirm grows over the Peek once
  /// the room beside the buttons is less than it needs, which the view's
  /// width decides too: the card and the buttons take their place in the
  /// same pass.
  override func layout() {
    let width = PeekLayout.peekWidth(inWidth: bounds.width)
    if cardWidth.constant != width { cardWidth.constant = width }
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

  /// The card's inside as it shows now, `page` standing for its page, for the
  /// card to shrink away with once the page and what the toolbar shows are
  /// gone: the engine's views can't be drawn into a picture, so the engine
  /// gives the page's.
  func picture(page: NSImage?) -> CALayer {
    let picture = CALayer()
    picture.frame = container.bounds
    picture.masksToBounds = true
    picture.cornerRadius = PeekLayout.cornerRadius
    picture.cornerCurve = .continuous
    func add(_ contents: Any?, over view: NSView) {
      let part = CALayer()
      part.contents = contents
      part.frame = container.convert(view.bounds, from: view)
      picture.addSublayer(part)
    }
    if let page, let view = surface.page { add(page, over: view) }
    for view in [surface.infobarView, surface.crashedView, toolbar, toolbarLine] {
      guard let view, !view.isHidden, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
      view.cacheDisplay(in: view.bounds, to: bitmap)
      add(bitmap.cgImage, over: view)
    }
    return picture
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

/// The Peek's card: a tight, even shadow around its rounded corners.
final class PeekCardView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    castShadow(opacity: CGFloat(PeekLayout.shadowOpacity), radius: PeekLayout.shadowRadius)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    layer?.shadowPath = CGPath(
      roundedRect: bounds, cornerWidth: PeekLayout.cornerRadius, cornerHeight: PeekLayout.cornerRadius, transform: nil)
  }
}

/// What the Peek's buttons do.
@MainActor
protocol PeekActions: AnyObject {
  func closePeek()
  func expandPeek()
  /// The Peek as a tab in a split with its parent.
  func openPeekInSplit()
}

/// The column of round buttons beside the Peek: Close, which turns into a red
/// Confirm pill while an Esc the page kept arms the next one, Expand, and,
/// outside a split, Open in Split View. A vertical stack of the buttons, one
/// pitch apart, at its leading edge, or at its trailing one while Confirm
/// grows toward the Peek, which the Peek's view places by constraints; the
/// card animates its layer as the Peek opens. It reads the window's split as
/// it updates its constraints, and follows Confirm from a `ModelEffect`,
/// since Close's shapes spring to their new place.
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
  /// and its shapes spring there.
  private func followConfirm() {
    let confirming = confirm.isShowing
    let towardPeek = confirm.growsTowardPeek
    ModelEffect.untracked { [weak self] in self?.show(confirming: confirming, towardPeek: towardPeek) }
  }

  private func show(confirming: Bool, towardPeek: Bool) {
    guard confirming != close.isConfirming || towardPeek != growsTowardPeek else { return }
    let before = close.convert(close.bounds, to: self)
    let animated = confirming != close.isConfirming
    growsTowardPeek = towardPeek
    close.show(confirming: confirming)
    column.alignment = towardPeek ? .trailing : .leading
    layoutSubtreeIfNeeded()
    let after = close.convert(close.bounds, to: self)
    close.settle(movingBy: animated ? before.minX - after.minX : nil)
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

  /// A group, which the runtime tests and `compare.sh` read here, holding its
  /// buttons.
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .group }
  override func accessibilityChildren() -> [Any]? { buttons.filter { !$0.isHidden } }
}

/// A round button beside the Peek: a disc with a soft shadow and a hairline,
/// and its glyph in the accent colour. Under the pointer it rises a little and
/// its shadow deepens, and it shrinks while pressed. Only the disc takes
/// clicks. It shows its own tooltip, and VoiceOver reads a longer label.
class PeekButtonView: IconButton {
  let face: PeekButtonFace

  init(symbol: String, size: CGFloat, identifier: String, confirm: String? = nil) {
    face = PeekButtonFace(symbol: symbol, size: size, confirm: confirm)
    super.init(glyph: .view(face), size: PeekLayout.buttonSize)
    hasHoverBackground = false
    dimsWhenInactive = false
    showsPress = false
    // The disc's shadow falls outside it.
    clipsToBounds = false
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

  override func pressChanged() {
    face.isPressed = isPressed
  }
}

/// Close, which widens into a red pill reading "× Confirm" while another Esc
/// closes the Peek: to the trailing side or, with too little room there, over
/// the Peek.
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

  /// Shows Confirm or the ×, and takes the pill's width or the disc's. The
  /// owner then lays it out and lets it `settle`.
  func show(confirming: Bool) {
    face.isConfirming = confirming
    accessibilityText = confirming ? Self.confirmHelp : Self.help
    buttonSize = NSSize(width: confirming ? confirmWidth : PeekLayout.buttonSize.width, height: PeekLayout.buttonSize.height)
  }

  /// Puts the face where the button's place and state want it, on a spring
  /// from where it showed, `offset` from where the button is now, if given.
  func settle(movingBy offset: CGFloat?) {
    face.settle(movingFrom: offset)
  }
}

/// What a Peek button draws, under the pointer's clicks. One shape is the disc
/// and Close's pill: it widens and reddens as "Confirm" slides out from behind
/// the glyph, which stays at the shape's leading end. The shapes are layers of
/// its own, so that they move together.
final class PeekButtonFace: NSView {
  /// "Confirm" in the pill.
  static let confirmFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
  /// Between the × and "Confirm".
  static let confirmSpacing: CGFloat = 5
  /// From "Confirm" to the pill's end.
  static let confirmPadding: CGFloat = 12
  /// The pill coming and going.
  static let confirmSpring = SpringCurve(response: 0.25, dampingRatio: 0.8)
  /// How far the button rises under the pointer, and its shadow then and at
  /// rest, always `shadowDrop` below it.
  static let hoverLift: CGFloat = 1
  static let hoverSpring = SpringCurve(response: 0.15, dampingRatio: 0.95)
  static let shadow: (opacity: Float, radius: CGFloat) = (0.16, 3)
  static let hoverShadow: (opacity: Float, radius: CGFloat) = (0.3, 6)
  static let shadowDrop: CGFloat = 1
  /// The button's size while pressed.
  static let pressedScale: CGFloat = 0.95
  static let pressSpring = SpringCurve(response: 0.28, dampingRatio: 0.63)

  /// Everything, which shrinks about its middle while pressed.
  private let whole = CALayer()
  /// The disc or the pill, its shadow and its hairline, which rises under the
  /// pointer.
  private let plate = CALayer()
  /// Cuts "Confirm" to the plate on its way in and out.
  private let clip = CALayer()
  /// The glyph, in its colour, through a mask of its shape.
  private let glyph = CALayer()
  private let glyphMask = CALayer()
  /// "Confirm", for Close: under the glyph, and past the plate's leading end
  /// while it's hidden.
  private let label = CALayer()
  private let image: NSImage?
  private let confirm: NSAttributedString?

  /// Whether changes happen at once.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  var isHovered = false {
    didSet { if isHovered != oldValue { updateLift(on: spring(Self.hoverSpring)) } }
  }
  var isPressed = false {
    didSet { if isPressed != oldValue { updatePress(on: spring(Self.pressSpring)) } }
  }
  /// Whether the pill shows. Set by Close, which then lets the face
  /// `settle`.
  fileprivate(set) var isConfirming = false

  init(symbol: String, size: CGFloat, confirm: String? = nil) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: .semibold))
    self.confirm = confirm.map {
      NSAttributedString(string: $0, attributes: [.font: Self.confirmFont, .foregroundColor: NSColor.white])
    }
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [plate, clip] {
      shape.anchorPoint = .zero
      shape.cornerCurve = .continuous
    }
    plate.borderWidth = 0.5
    plate.shadowColor = NSColor.black.cgColor
    plate.shadowOffset = CGSize(width: 0, height: Self.shadowDrop)
    clip.masksToBounds = true
    glyph.mask = glyphMask
    label.opacity = 0
    clip.addSublayer(label)
    clip.addSublayer(glyph)
    plate.addSublayer(clip)
    whole.addSublayer(plate)
    layer?.addSublayer(whole)
    updateLift(on: nil)
    updateImages()
    updateColors(on: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The shape that takes clicks: the pill while it shows, the disc
  /// otherwise.
  var shape: CGPath { Self.capsule(bounds.size) }

  private static func capsule(_ size: CGSize) -> CGPath {
    CGPath.continuousRoundedRect(CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
  }

  /// The pill's width: the glyph where the disc has it, "Confirm" 5 pt after
  /// it and 12 pt from the pill's end, and at least the disc's.
  var confirmWidth: CGFloat {
    max(labelInset + labelSize.width + Self.confirmPadding, PeekLayout.buttonSize.width)
  }

  /// The glyph's width in a row: its alignment rectangle's, by which
  /// `SymbolDrawing` centres a symbol too.
  private var glyphWidth: CGFloat { image?.alignmentRect.width ?? 0 }

  /// Where "Confirm" starts in the pill: after the × and the spacing.
  private var labelInset: CGFloat { (PeekLayout.buttonSize.width + glyphWidth) / 2 + Self.confirmSpacing }

  private var labelSize: CGSize {
    guard let size = confirm?.size() else { return .zero }
    return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateImages()
    updateColors(on: nil)
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    updateImages()
    needsLayout = true
  }

  /// `curve`, or none where a change happens at once.
  private func spring(_ curve: SpringCurve) -> SpringCurve? {
    window == nil || reducesMotion() ? nil : curve
  }

  /// The glyph's mask and "Confirm", for the screen's pixels.
  private func updateImages() {
    let scale = window?.backingScaleFactor ?? 2
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if let image {
      glyphMask.contents = SymbolDrawing.image(of: image, color: .white, scale: scale, appearance: effectiveAppearance)
      glyphMask.contentsScale = scale
    }
    label.contents = confirmImage(scale: scale)
    label.contentsScale = scale
    CATransaction.commit()
  }

  /// "Confirm", drawn now: Core Animation can ask for an image that draws
  /// itself off the main thread.
  private func confirmImage(scale: CGFloat) -> CGImage? {
    let size = labelSize
    guard let confirm, let context = CGContext(
      data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    confirm.draw(in: CGRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()
  }

  /// The disc's fill, hairline and glyph, or the pill's: red, with a white
  /// glyph and no line.
  private func updateColors(on spring: SpringCurve?) {
    let line = NSColor.primary(opacity: effectiveAppearance.isDark ? 0.12 : 0.06)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      plate.move("backgroundColor", to: (isConfirming ? NSColor.systemRed : PeekFill.buttonColor).cgColor, on: spring)
      plate.move("borderColor", to: (isConfirming ? line.withAlphaComponent(0) : line).cgColor, on: spring)
      glyph.move("backgroundColor", to: (isConfirming ? NSColor.white : .controlAccentColor).cgColor, on: spring)
    }
  }

  private func updateLift(on spring: SpringCurve?) {
    let shadow = isHovered ? Self.hoverShadow : Self.shadow
    plate.move(
      "transform", to: CATransform3DMakeTranslation(0, isHovered ? -Self.hoverLift : 0, 0), on: spring)
    plate.move("shadowOpacity", to: shadow.opacity, on: spring)
    plate.move("shadowRadius", to: shadow.radius, on: spring)
  }

  private func updatePress(on spring: SpringCurve?) {
    let scale = isPressed ? Self.pressedScale : 1
    whole.move("transform", to: CATransform3DMakeScale(scale, scale, 1), on: spring)
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    whole.bounds = bounds
    whole.position = CGPoint(x: bounds.midX, y: bounds.midY)
    for shape in [plate, clip] {
      shape.position = .zero
      shape.bounds.size = bounds.size
      shape.cornerRadius = bounds.height / 2
    }
    plate.shadowPath = shape
    glyph.frame = glyphRect(in: CGRect(origin: .zero, size: PeekLayout.buttonSize))
    glyphMask.frame = glyph.bounds
    let size = labelSize
    let scale = window?.backingScaleFactor ?? 2
    label.frame = CGRect(
      x: isConfirming ? labelInset : -size.width,
      y: ((bounds.height - size.height) / 2 * scale).rounded(.down) / scale, width: size.width, height: size.height)
    CATransaction.commit()
  }

  /// Where the glyph goes to be in the middle of `rect`: across by its
  /// alignment rectangle's width, as `SymbolDrawing` places a symbol, and up
  /// and down by its alignment rectangle too, on whole pixels, half a pixel
  /// going down. Rectangle-split's sits a pixel higher than its image's
  /// middle would put it.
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

  /// Shows the disc or the pill, which `layout()` has placed: with `offset`,
  /// from where the face was to where it is, on a spring from where the
  /// shapes showed.
  func settle(movingFrom offset: CGFloat?) {
    let spring = offset.flatMap { _ in spring(Self.confirmSpring) }
    updateColors(on: spring)
    label.move("opacity", to: Float(isConfirming ? 1 : 0), on: spring)
    guard let offset, let spring else { return }
    let shown = plate.presentation() ?? plate
    plate.move("position.x", from: shown.position.x + offset, to: plate.position.x, on: spring)
    for shape in [plate, clip] {
      shape.move("bounds.size.width", from: shown.bounds.width, to: bounds.width, on: spring)
    }
    if let path = shown.shadowPath { plate.move("shadowPath", from: path, to: shape, on: spring) }
    label.move("position.x", from: (label.presentation() ?? label).position.x, to: label.position.x, on: spring)
  }
}
