// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What a row of the tab list shows; each kind has its cell
/// (migrate-sidebar-to-appkit D17).
enum TabListContent {
  case tab(TabCell.Content)
  case pin(PinCell.Content)
  case folder(FolderCell.Content)
  case split(SplitCell.Content)
  case boundary(BoundaryCell.Content)

  /// The kind of cell that shows it, and its reuse identifier.
  @MainActor
  var cellType: TabListCell.Type {
    switch self {
    case .tab: TabCell.self
    case .pin: PinCell.self
    case .folder: FolderCell.self
    case .split: SplitCell.self
    case .boundary: BoundaryCell.self
    }
  }
}

/// A row of the tab list: its box, which is inset from the list's edges and
/// further in a folder, with the pill behind the row's content. A subclass per
/// kind of row adds the content and places it.
class TabListCell: NSTableCellView {
  /// What VoiceOver and the runtime suite find, and what hovers.
  let box = TabListRowBox()
  let pill = PillView()
  private var preview: TabListSplitPreview?

  /// The row's ID in the list. Another row's ID means the cell is reused.
  private(set) var rowID: String?

  /// How far the row is indented: a folder's tabs are (add-tab-folders D4).
  var indent: CGFloat = 0 {
    didSet { if indent != oldValue { needsLayout = true } }
  }

  /// Whether a press draws the row smaller (D8).
  var isPressed = false {
    didSet { if isPressed != oldValue { updateScale() } }
  }

  required override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    box.onLayout = { [weak self] in self?.layoutRow() }
    box.onHover = { [weak self] _ in self?.hoverChanged() }
    pill.cornerRadius = Metrics.Row.cornerRadius
    box.addSubview(pill)
    addSubview(box)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows `content` as the row `id`.
  final func show(_ content: TabListContent, id: String, indent: CGFloat) {
    let isSameRow = id == rowID
    rowID = id
    self.indent = indent
    if !isSameRow { setSplitPreview(nil, side: .leading) }
    show(content, isSameRow: isSameRow)
    box.needsLayout = true
  }

  /// Shows `content`, which is another row's than before unless `isSameRow`.
  func show(_ content: TabListContent, isSameRow: Bool) {}

  /// Places the row's content in the box.
  func layoutRow() {
    pill.frame = NSRect(
      x: 0, y: Metrics.Row.pillInset, width: box.bounds.width, height: Metrics.Row.pillHeight)
  }

  func hoverChanged() {}

  /// Looks again at whether the pointer is over the row, as after rows moved
  /// under a pointer that rests.
  func updateHover() { box.hover.update() }

  // MARK: The table's clicks, at points in the cell

  /// A click that ends on the row it began on.
  func click(at point: NSPoint) {}
  func doubleClick(at point: NSPoint) {}
  /// What a middle click pressed at `point` does on release, if anything: to
  /// what's there now, whatever the row shows by then.
  func middleClickAction(at point: NSPoint) -> (() -> Void)? { nil }

  /// The menu a right-click opens, or nil for the sidebar's own.
  func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? { nil }

  // MARK: The split it would make (D9)

  /// Shows the split that a drag on `side` would make of the row with the
  /// dragged tab, in place of the row, or the row again.
  func setSplitPreview(_ page: SplitChipPage?, side: SplitSide) {
    guard let page else {
      preview?.removeFromSuperview()
      preview = nil
      box.isHidden = false
      return
    }
    let preview = self.preview ?? TabListSplitPreview()
    preview.show(page, side: side)
    if preview.superview == nil {
      preview.frame = box.frame
      preview.autoresizingMask = [.width]
      addSubview(preview)
    }
    self.preview = preview
    box.isHidden = true
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let frame = NSRect(
      x: Metrics.Row.inset + indent, y: 0, width: max(0, bounds.width - 2 * Metrics.Row.inset - indent),
      height: bounds.height)
    box.frame = frame
    preview?.frame = frame
    updateScale()
  }

  /// Draws the row smaller while pressed, about its middle.
  private func updateScale() {
    guard let layer else { return }
    layer.sublayerTransform = layer.scaling(
      isPressed ? TabListPress.scale : 1, about: NSPoint(x: bounds.midX, y: bounds.midY))
  }
}

extension CALayer {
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
}

/// A row's box: it hovers, shows the row's tooltip, and is the row's
/// accessibility element, with its content's inside.
final class TabListRowBox: ElementView {
  var onLayout: (() -> Void)?
  var onHover: ((Bool) -> Void)?
  /// The row's full title, once the pointer has rested on it.
  var tooltip: String? {
    didSet { if tooltip != oldValue { updateTooltip() } }
  }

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

  override func layout() {
    super.layout()
    onLayout?()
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

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self, tooltip: tooltip.map { Tooltip(text: $0) }, delay: Metrics.Row.titleTooltipDelay)
  }
}

/// A rounded fill, with the active row's shadow or none.
final class PillView: NSView {
  private let fillLayer = CALayer()

  var cornerRadius: CGFloat = 0 {
    didSet { fillLayer.cornerRadius = cornerRadius }
  }
  var fill: NSColor? {
    didSet { if fill !== oldValue { updateColors() } }
  }
  var hasShadow = false {
    didSet { if hasShadow != oldValue { updateColors() } }
  }
  /// A shadow of its own, in place of the active row's.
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

  /// The active row's pill, the hovered one's, or none.
  func showRow(isActive: Bool, isHovered: Bool, isWindowKey: Bool) {
    if isActive {
      // Lighter while the window isn't key, as in Arc.
      fill = isWindowKey ? Self.activeFill : Self.inactiveWindowFill
    } else {
      fill = isHovered ? SidebarFill.hoverColor : nil
    }
    hasShadow = isActive
  }

  private static let activeFill = SidebarFill.activePillColor(isWindowKey: true)
  private static let inactiveWindowFill = SidebarFill.activePillColor(isWindowKey: false)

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
        let shadow = customShadow ?? (SidebarFill.activeShadowColor, 2, 1)
        let color = shadow.color.usingColorSpace(.sRGB) ?? shadow.color
        fillLayer.shadowColor = color.withAlphaComponent(1).cgColor
        fillLayer.shadowOpacity = hasShadow || customShadow != nil ? Float(color.alphaComponent) : 0
        fillLayer.shadowRadius = shadow.radius
        // Down, as the layer's geometry runs.
        fillLayer.shadowOffset = CGSize(width: 0, height: shadow.y)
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

/// A rounded fill that fades from one colour to the next over
/// `IconButtonView.hoverFade`, as the icon buttons' hover does, for the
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

  /// Shows `color`, fading to it over `IconButtonView.hoverFade` when
  /// `animated`.
  func show(_ color: NSColor, animated: Bool) {
    self.color = color
    CATransaction.begin()
    if animated {
      CATransaction.setAnimationDuration(IconButtonView.hoverFade)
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
  /// `value` on a whole pixel, so an edge or a glyph placed there stays on
  /// the pixel grid.
  func pixel(_ value: CGFloat) -> CGFloat {
    let scale = window?.backingScaleFactor ?? 2
    return (value * scale).rounded() / scale
  }

  /// `rect`, in the view's flipped coordinates, with its edges on the
  /// window's pixels, so they stay sharp (`FavoriteTileView.onPixel`,
  /// migrate-window-to-appkit D5).
  func onPixels(_ rect: CGRect) -> CGRect {
    let scale = window?.backingScaleFactor ?? 2
    let corner = convert(NSPoint.zero, to: nil)
    let top = (window?.frame.height ?? 0) - corner.y
    func x(_ value: CGFloat) -> CGFloat { FavoriteTileView.onPixel(value, offset: corner.x, scale: scale) }
    func y(_ value: CGFloat) -> CGFloat { FavoriteTileView.onPixel(value, offset: top, scale: scale) }
    return CGRect(x: x(rect.minX), y: y(rect.minY), width: x(rect.maxX) - x(rect.minX), height: y(rect.maxY) - y(rect.minY))
  }
}
