// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What a row of the tab list shows; each kind has its cell.
enum TabListContent {
  case tab(TabCell.Content)
  case pin(PinCell.Content)
  case folder(FolderCell.Content)
  case split(SplitCell.Content)
  /// A split the user named (split-view spec, "Naming a split").
  case namedSplit(NamedSplitCell.Content)
  case boundary(BoundaryCell.Content)

  /// The kind of cell that shows it, and its reuse identifier.
  @MainActor
  var cellType: TabListCell.Type {
    switch self {
    case .tab: TabCell.self
    case .pin: PinCell.self
    case .folder: FolderCell.self
    case .split: SplitCell.self
    case .namedSplit: NamedSplitCell.self
    case .boundary: BoundaryCell.self
    }
  }
}

/// A row of the tab list: its box, which is inset from the list's edges and
/// further in a folder, with the pill behind it, all placed by constraints. A
/// subclass per kind of row adds the content to the box.
///
/// The table reuses a cell for another row as the list scrolls and changes:
/// `show(_:id:indent:)` gives it the row it shows now, and a cell keeps
/// nothing of the row it showed before (its press, its preview, its rename,
/// its animations).
class TabListCell: NSTableCellView {
  /// What the row holds: what VoiceOver and the runtime suite find, and what
  /// hovers.
  let box = TabListRowBox()
  /// The row's fill, behind the box, so the row's content fades without it.
  let pill = PillView()
  private var preview: TabListSplitPreview?
  private var boxLeading: NSLayoutConstraint!

  /// The row's ID in the list. Another row's ID means the cell is reused.
  private(set) var rowID: String?

  /// How far the row is indented: a step for each folder it's listed under.
  private(set) var indent: CGFloat = 0

  /// Whether the row is selected with Cmd+click or Shift+click, or as the
  /// active tab's among such rows: it shows the selection's fill, darker than
  /// a row's under the pointer, and the active tab's row keeps its own look.
  var isSelected = false {
    didSet {
      guard isSelected != oldValue else { return }
      hoverChanged()
      updateAccessibilitySelected()
    }
  }

  /// Whether the row is the active tab's, which a subclass says.
  var isActiveRow: Bool { false }

  /// Whether "New Tab" is drawn as the open tab, while the command bar opens
  /// a new one: the active tab's row then gives its look up.
  var yieldsToNewTab = false {
    didSet { if yieldsToNewTab != oldValue && isActiveRow { hoverChanged() } }
  }

  /// Whether the active tab's row was taken out of the selection: it's then
  /// drawn as a row that isn't selected.
  var isLeftOut = false {
    didSet {
      guard isLeftOut != oldValue, isActiveRow else { return }
      hoverChanged()
      updateAccessibilitySelected()
    }
  }

  /// Whether the row is drawn as the open tab.
  final var showsActive: Bool { isActiveRow && !yieldsToNewTab && !isLeftOut }

  /// Whether animations are left out, as under Reduce Motion; tests say.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// VoiceOver reads the active tab's row as selected, unless it was taken
  /// out of the selection, and the rows selected with it.
  func updateAccessibilitySelected() {
    let selected = isActiveRow && !isLeftOut || isSelected
    if box.isAccessibilitySelected() != selected { box.setAccessibilitySelected(selected) }
  }

  /// Whether a press draws the row smaller.
  var isPressed = false {
    didSet { if isPressed != oldValue { updateScale(animated: true) } }
  }

  required override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    box.onLayout = { [weak self] in self?.layoutRow() }
    box.onHover = { [weak self] _ in self?.hoverChanged() }
    pill.cornerRadius = Metrics.Row.cornerRadius
    addSubview(constrained: pill)
    addSubview(constrained: box)
    boxLeading = box.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.Row.inset)
    // A cell the table hasn't sized yet has no room: the box spills past it
    // rather than squeeze what it holds.
    let boxTrailing = box.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.Row.inset)
    boxTrailing.priority = .init(999)
    NSLayoutConstraint.activate([
      boxLeading, boxTrailing, box.topAnchor.constraint(equalTo: topAnchor),
      box.bottomAnchor.constraint(equalTo: bottomAnchor),
      pill.leadingAnchor.constraint(equalTo: box.leadingAnchor),
      pill.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      pill.topAnchor.constraint(equalTo: box.topAnchor, constant: Metrics.Row.pillInset),
      pill.heightAnchor.constraint(equalToConstant: Metrics.Row.pillHeight),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows `content` as the row `id`. A cell given another row's content
  /// shows it at once, without the animations a row's own changes get.
  /// Its own indent changes over `slide`, with a folder that opens or closes
  /// around it.
  final func show(_ content: TabListContent, id: String, indent: CGFloat, slide: TimeInterval? = nil) {
    let isSameRow = id == rowID
    rowID = id
    if indent != self.indent {
      self.indent = indent
      setBoxLeading(Metrics.Row.inset + indent, over: isSameRow ? slide : nil)
    }
    if !isSameRow {
      setSplitPreview(nil, side: .leading)
      isPressed = false
      layer?.removeAnimation(forKey: CALayer.scaleKey)
      isSelected = false
      isLeftOut = false
      setDimmed(false, animated: false)
    }
    show(content, isSameRow: isSameRow)
  }

  private func setBoxLeading(_ leading: CGFloat, over duration: TimeInterval?) {
    guard let duration else {
      boxLeading.constant = leading
      return
    }
    WindowMotion.run({ context in
      context.duration = duration
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      boxLeading.animator().constant = leading
    }) {}
  }

  /// Shows `content`, which is another row's than before unless `isSameRow`.
  /// What the row's tab shows, it reads itself as it lays out; what this
  /// changes, it changes only when it differs, so the list's update lays out
  /// only the rows it changed.
  func show(_ content: TabListContent, isSameRow: Bool) {}

  /// Reads what the row's tabs show, before the box lays out its views:
  /// AppKit lays the box out again when that changes.
  func layoutRow() {}

  func hoverChanged() {}

  /// Looks again at whether the pointer is over the row, as after rows moved
  /// under a pointer that rests.
  func updateHover() { box.hover.update() }

  /// Ends the hover, as the row is lifted, until the pointer comes over it
  /// again once the button is up.
  final func endHover() { box.hover.end() }

  // MARK: The table's clicks, at points in the cell

  /// A click that ends on the row it began on.
  func click(at point: NSPoint) {}
  /// A double-click's second release, `interval` after the row's click
  /// before it, or nil where that wasn't one.
  func doubleClick(at point: NSPoint, after interval: TimeInterval?) {}
  /// What a middle click pressed at `point` does on release, if anything: to
  /// what's there now, whatever the row shows by then.
  func middleClickAction(at point: NSPoint) -> (() -> Void)? { nil }

  /// The menu a right-click opens, or nil for the sidebar's own.
  func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? { nil }

  // MARK: The split it would make

  /// Shows the split that a drag on `side` would make of the row with the
  /// dragged tab, in place of the row, or the row again.
  func setSplitPreview(_ page: SplitChipPage?, side: SplitSide) {
    guard let page else {
      if let preview, !preview.isHidden {
        preview.isHidden = true
        box.isHidden = false
        pill.isHidden = false
      }
      return
    }
    let isNew = preview?.isHidden ?? true
    let preview = self.preview ?? makePreview()
    preview.isHidden = false
    box.isHidden = true
    pill.isHidden = true
    preview.show(page, side: side, isNew: isNew, animated: window != nil && !reducesMotion())
  }

  /// The preview, over the box, made once.
  private func makePreview() -> TabListSplitPreview {
    let preview = TabListSplitPreview()
    addSubview(constrained: preview)
    NSLayoutConstraint.activate([
      preview.leadingAnchor.constraint(equalTo: box.leadingAnchor),
      preview.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      preview.topAnchor.constraint(equalTo: box.topAnchor),
      preview.bottomAnchor.constraint(equalTo: box.bottomAnchor),
    ])
    self.preview = preview
    return preview
  }

  // MARK: A row being dragged

  static let dimmedOpacity: CGFloat = 0.4
  static let dimDuration: TimeInterval = 0.25
  private(set) var isDimmed = false

  /// Fades what the row holds, not its fill, while a drag of it is over the
  /// list.
  final func setDimmed(_ dimmed: Bool, animated: Bool) {
    guard dimmed != isDimmed else { return }
    isDimmed = dimmed
    NSAnimationContext.runAnimationGroup { context in
      context.duration = animated && window != nil && !reducesMotion() ? Self.dimDuration : 0
      box.animator().alphaValue = dimmed ? Self.dimmedOpacity : 1
    }
  }

  /// Whether the row shows the split's preview.
  var showsSplitPreview: Bool { preview.map { !$0.isHidden } ?? false }

  // MARK: Layout

  /// The press's scale is a transform of the cell's layer about its middle,
  /// in its own bounds.
  override func layout() {
    super.layout()
    updateScale(animated: false)
  }

  /// Draws the row smaller while pressed, about its middle, springing there
  /// and back when `animated`. A cell that holds more than the pressed row
  /// scales only the row.
  func updateScale(animated: Bool) {
    layer?.scale(
      to: isPressed ? TabListPress.rowScale : 1, about: NSPoint(x: bounds.midX, y: bounds.midY),
      spring: animated && window != nil && !reducesMotion() ? TabListPress.spring : nil)
  }

  /// Jumps smaller and springs back, for a − that closes the row's page and
  /// keeps the row.
  final func kick() {
    guard let layer, window != nil, !reducesMotion() else { return }
    let middle = NSPoint(x: bounds.midX, y: bounds.midY)
    layer.spring(from: layer.scaling(TabListPress.kickScale, about: middle), TabListPress.kickSpring)
  }
}

extension CALayer {
  /// The key of the spring that `spring(from:_:)` adds.
  static let scaleKey = "clair.scale"

  /// Draws the layer's sublayers at `scale` about `point` of its bounds:
  /// springing there from the size they're drawn at now, or at once, leaving
  /// a spring under way to end there, without `spring`.
  func scale(to scale: CGFloat, about point: CGPoint, spring: SpringCurve?) {
    let from = animation(forKey: Self.scaleKey) == nil ? sublayerTransform : presentation()?.sublayerTransform
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    sublayerTransform = scaling(scale, about: point)
    CATransaction.commit()
    if let spring { self.spring(from: from ?? sublayerTransform, spring) }
  }

  /// Springs the layer's sublayers from `transform` to the one it has.
  fileprivate func spring(from transform: CATransform3D, _ curve: SpringCurve) {
    let animation = CASpringAnimation(keyPath: "sublayerTransform", curve: curve)
    animation.fromValue = NSValue(caTransform3D: transform)
    animation.toValue = NSValue(caTransform3D: sublayerTransform)
    add(animation, forKey: Self.scaleKey)
  }

  /// The `sublayerTransform` that draws the layer's sublayers at `scale` about
  /// `point` of its bounds. On its own it would scale about the anchor point.
  func scaling(_ scale: CGFloat, about point: CGPoint) -> CATransform3D {
    guard scale != 1 else { return CATransform3DIdentity }
    let anchor = CGPoint(
      x: bounds.minX + anchorPoint.x * bounds.width, y: bounds.minY + anchorPoint.y * bounds.height)
    var transform = CATransform3DMakeTranslation(
      (1 - scale) * (point.x - anchor.x), (1 - scale) * (point.y - anchor.y), 0)
    transform = CATransform3DScale(transform, scale, scale, 1)
    return transform
  }

  /// The `sublayerTransform` that draws the layer's sublayers turned by
  /// `angle` about `point` of its bounds.
  func turning(_ angle: CGFloat, about point: CGPoint) -> CATransform3D {
    let x = point.x - bounds.minX - anchorPoint.x * bounds.width
    let y = point.y - bounds.minY - anchorPoint.y * bounds.height
    let turn = CATransform3DRotate(CATransform3DMakeTranslation(x, y, 0), angle, 0, 0, 1)
    return CATransform3DTranslate(turn, -x, -y, 0)
  }
}

/// A row's box: it hovers, shows the row's tooltip, and is the row's
/// accessibility element, with its content's inside, in the order the cell
/// gives (its views' stacking order puts the buttons that cover others in
/// front).
final class TabListRowBox: ElementView {
  var onLayout: (() -> Void)?
  /// Runs once the box has laid out its views.
  var onLaidOut: (() -> Void)?
  var onHover: ((Bool) -> Void)?
  /// The row's full title, once the pointer has rested on it.
  var tooltip: String? { makeTooltip?() }
  /// Words the tooltip, which happens only as the pointer comes over the
  /// row: a lookup in the catalog costs more than the rest of a row's
  /// layout, and a list that scrolls shows many rows the pointer never rests
  /// on.
  private var makeTooltip: (() -> String?)?

  /// Gives the row its tooltip's wording.
  func setTooltip(_ make: (() -> String?)?) {
    makeTooltip = make
    if hover.isHovered { updateTooltip() }
  }
  /// The elements VoiceOver reads inside the row, in order, as the row
  /// holds them now; those hidden, or in a hidden view, are left out.
  var elementOrder: (() -> [NSView?])?

  private(set) lazy var hover = HoverTracker(self) { [weak self] isHovered in
    self?.onHover?(isHovered)
    self?.updateTooltip()
  }
  var isHovered: Bool { hover.isHovered }

  init() {
    super.init(.group, identifier: "")
    wantsLayer = true
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The cell reads what the row's tabs show first, so its views are laid
  /// out with it.
  override func layout() {
    onLayout?()
    super.layout()
    onLaidOut?()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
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

  override func accessibilityChildren() -> [Any]? {
    guard let elementOrder else { return super.accessibilityChildren() }
    return elementOrder().compactMap { view -> Any? in
      guard let view else { return nil }
      var current: NSView? = view
      while let shown = current, shown !== self {
        if shown.isHidden { return nil }
        current = shown.superview
      }
      // A control whose cell stands for it gives its cell.
      return current === self ? NSAccessibility.unignoredDescendant(of: view) : nil
    }
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self, tooltip: hover.isHovered ? tooltip.map { Tooltip(text: $0) } : nil,
      delay: Metrics.Row.titleTooltipDelay)
  }
}

/// A rounded fill, with the active row's shadow or none.
final class PillView: NSView {
  private let fillLayer = CALayer()
  /// The active row's shadow, for a pill that has been one.
  private var rowShadow: SurroundingShadowView?

  var cornerRadius: CGFloat = 0 {
    didSet {
      fillLayer.cornerRadius = cornerRadius
      rowShadow?.cornerRadius = cornerRadius
    }
  }
  var fill: NSColor? {
    didSet { if fill !== oldValue { updateColors() } }
  }
  /// The corners that are rounded: all of them, unless set.
  var maskedCorners: CACornerMask = PillView.allCorners {
    didSet { if maskedCorners != oldValue { fillLayer.maskedCorners = maskedCorners } }
  }
  static let allCorners: CACornerMask = [
    .layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner,
  ]
  static let leadingCorners: CACornerMask = [.layerMinXMinYCorner, .layerMinXMaxYCorner]
  /// Whether it casts the active row's shadow, which only Light Mode has.
  var hasShadow = false {
    didSet {
      guard hasShadow != oldValue else { return }
      let shadow = rowShadow ?? addRowShadow()
      shadow.isHidden = !hasShadow
    }
  }
  /// A shadow of its own, cast by the fill, whatever the row.
  private var customShadow: (color: NSColor, radius: CGFloat, y: CGFloat)?

  /// Casts a shadow `radius` across and `y` down.
  func shadow(color: NSColor, radius: CGFloat, y: CGFloat) {
    customShadow = (color, radius, y)
    updateColors()
  }

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    fillLayer.cornerCurve = .continuous
    layer?.addSublayer(fillLayer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The active row's pill, a selected row's, the hovered one's, or none.
  func showRow(isActive: Bool, isHovered: Bool, isSelected: Bool = false) {
    if isActive {
      fill = SidebarFill.activePillColor
    } else if isSelected {
      // Under the pointer or not, as in Arc.
      fill = SidebarFill.selectedColor
    } else {
      fill = isHovered ? SidebarFill.hoverColor : nil
    }
    hasShadow = isActive
  }

  private func addRowShadow() -> SurroundingShadowView {
    let shadow = SurroundingShadowView(color: SidebarFill.activeShadowColor, radius: 0.8)
    shadow.cornerRadius = cornerRadius
    addSubview(constrained: shadow)
    NSLayoutConstraint.activate([
      shadow.leadingAnchor.constraint(equalTo: leadingAnchor), shadow.trailingAnchor.constraint(equalTo: trailingAnchor),
      shadow.topAnchor.constraint(equalTo: topAnchor), shadow.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    rowShadow = shadow
    return shadow
  }

  /// The fill is a layer in the view's own bounds.
  override func layout() {
    super.layout()
    withoutActions { fillLayer.frame = bounds }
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
    effectiveAppearance.performAsCurrentDrawingAppearance {
      withoutActions {
        fillLayer.backgroundColor = fill?.cgColor
        guard let customShadow else { return }
        fillLayer.setShadowColor(customShadow.color)
        fillLayer.shadowRadius = customShadow.radius
        fillLayer.shadowOffset = CGSize(width: 0, height: customShadow.y)
      }
    }
  }

  private func withoutActions(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }
}

/// The shadow of a rounded shape as large as the view, 1 pt down: the active
/// row's, and the shown favorite's tile's. It shows only around the shape:
/// under its translucent fill, it would tint it grey.
final class SurroundingShadowView: NSView {
  /// Room around the shape for all of the shadow.
  private static let margin: CGFloat = 8

  private let color: NSColor
  private let around = CAShapeLayer()
  var cornerRadius: CGFloat = 0 {
    didSet { if cornerRadius != oldValue { needsLayout = true } }
  }

  init(color: NSColor, radius: CGFloat) {
    self.color = color
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = false
    around.fillRule = .evenOdd
    layer?.mask = around
    layer?.shadowRadius = radius
    // Down, as the view's coordinates run.
    layer?.shadowOffset = CGSize(width: 0, height: 1)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var wantsUpdateLayer: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// AppKit runs it again when the appearance changes.
  override func updateLayer() {
    layer?.setShadowColor(color)
  }

  /// The shadow's shape, with a hole in its mask where the shape is.
  override func layout() {
    super.layout()
    let shape = CGPath.continuousRoundedRect(bounds, cornerRadius: cornerRadius)
    let withHole = CGMutablePath()
    withHole.addRect(bounds.insetBy(dx: -Self.margin, dy: -Self.margin))
    withHole.addPath(shape)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer?.shadowPath = shape
    around.path = withHole
    CATransaction.commit()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}

extension CALayer {
  /// Gives the layer's shadow `color` as the current appearance has it, its
  /// alpha as the shadow's opacity.
  fileprivate func setShadowColor(_ color: NSColor) {
    let color = color.usingColorSpace(.sRGB) ?? color
    shadowColor = color.withAlphaComponent(1).cgColor
    shadowOpacity = Float(color.alphaComponent)
  }
}

/// A rounded fill that fades from one colour to the next over
/// `IconButton.hoverFade`, as the icon buttons' hover does, for the
/// window's other hover fills.
final class FadingFillView: NSView {
  private let fill = CALayer()
  private var color: NSColor?

  init(cornerRadius: CGFloat) {
    super.init(frame: .zero)
    wantsLayer = true
    fill.cornerRadius = cornerRadius
    fill.cornerCurve = .continuous
    layer?.addSublayer(fill)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows `color`, fading to it over `IconButton.hoverFade` when
  /// `animated`.
  func show(_ color: NSColor, animated: Bool) {
    self.color = color
    CATransaction.begin()
    if animated {
      CATransaction.setAnimationDuration(IconButton.hoverFade)
      CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
    } else {
      CATransaction.setDisableActions(true)
    }
    effectiveAppearance.performAsCurrentDrawingAppearance { fill.backgroundColor = color.cgColor }
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    if let color { show(color, animated: false) }
  }
}

extension NSView {
  /// Sets `isHidden` only when it changes: a stack view lays out again on
  /// every set of an arranged view's hidden state, the same or not.
  func setHidden(_ hidden: Bool) {
    if isHidden != hidden { isHidden = hidden }
  }

  /// Casts a black shadow from the view's own layer, or none at an opacity
  /// of 0. Through the view's `shadow`, not the layer's properties: at each
  /// change of appearance, as between Light and Dark Mode, AppKit sets the
  /// layer's shadow from the view's again, so one set on the layer alone is
  /// lost. The layer's `shadowPath` stays the caller's.
  func castShadow(opacity: CGFloat, radius: CGFloat, offset: CGSize = .zero) {
    guard opacity > 0 else {
      shadow = nil
      return
    }
    let cast = NSShadow()
    cast.shadowColor = NSColor.black.withAlphaComponent(opacity)
    cast.shadowBlurRadius = radius
    cast.shadowOffset = offset
    shadow = cast
  }
}
