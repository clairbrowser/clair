// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A folder's row in the pinned section: its icon and name, the hover pill, a
/// click that opens or closes it, and the − button, "Close This Folder",
/// while it's closed and lists a tab. The table takes drops on it.
final class FolderCell: TabListTitleCell {
  struct Content {
    let folder: any ClairFolder
    /// Whether a folder fits in it, not as deep as folders nest.
    var canNest = true
    var moveTargets: [any ClairSpace] = []
    /// The rename in progress on this row, if any.
    var rename: RowRename?
    weak var actions: (any WindowActions)?
    /// The window's, which says whether the folder's popover shows.
    weak var model: BrowserWindowModel?
  }

  private var content: Content?
  private let icon = FolderIconView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    titleLabel.font = Metrics.Folder.nameFont
    // Centred where favicons are, with the name lined up with the tabs'
    // titles.
    let inset = (Metrics.Row.iconSize - FolderIconView.size.width) / 2
    placeLeading(icon, inset: Metrics.Row.horizontalPadding + inset, gap: Metrics.Row.titleGap + inset)
    titleLabel.setAccessibilityIdentifier("clair.folderName")
    box.setAccessibilityIdentifier("clair.folderRow")
    box.elementOrder = { [unowned self] in [icon, field, titleLabel, button] }
    button.show("minus", help: PinsLogic.closeFolderHelp, identifier: "clair.folderClose")
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .folder(let content) = content else { return }
    self.content = content
    let folder = content.folder, folderID = folder.folderID
    let actions = content.actions
    // Only as its own folder opens or closes, not for another row's folder
    // or one that comes into view.
    icon.setState(
      PinsLogic.folderIcon(folder),
      animated: isSameRow && window != nil && !reducesMotion())
    showRename(
      content.rename.map { rename in
        RenameField.Content(
          rename: rename, text: folder.name, placeholder: PinsLogic.folderNamePlaceholder, current: folder.name,
          font: Metrics.Folder.nameFont,
          change: { draft, current in PinsLogic.folderNameChange(draft: draft, current: current ?? "") }
        ) { [weak actions] change in actions?.endRenaming(.folder(folderID), change: change) }
      })
    button.onClick = { [weak actions] in actions?.closeTabs(inFolder: folderID) }
    if box.accessibilityLabel() != folder.name { box.setAccessibilityLabel(folder.name) }
    box.onAccessibilityPress =
      content.rename == nil ? { [weak actions] in actions?.toggleFolder(folderID) } : nil
    showsPopover = content.model?.folderPopoverFolder == folderID
    hoverChanged()
  }

  /// Whether the folder's popover shows, which keeps the row lit as the
  /// pointer goes over to it, as in Arc.
  private var showsPopover = false

  /// Reads whether the folder's popover shows: AppKit lays the box out again
  /// when that changes.
  override func layoutRow() {
    guard let content else { return }
    let showsPopover = content.model?.folderPopoverFolder == content.folder.folderID
    guard showsPopover != self.showsPopover else { return }
    self.showsPopover = showsPopover
    hoverChanged()
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: false, isHovered: box.isHovered || showsPopover, isSelected: isSelected)
    // No tooltip over the folder's popover.
    showTitle(content.folder.name, hint: .rename, hasTooltip: !showsPopover)
    setButtonHidden(!PinsLogic.showsCloseFolder(content.folder, isHovered: box.isHovered) || content.rename != nil)
    reportHover()
  }

  /// The folder whose row the pointer was last reported over, if any.
  private var reportedHover: FolderID?

  /// Tells the window when the pointer comes over the row or leaves it, as
  /// not over it while it's renamed, for the folder's popover. A cell given
  /// another folder's row reports the first left.
  private func reportHover() {
    guard let content else { return }
    let folderID = content.folder.folderID
    let isHovered = box.isHovered && content.rename == nil
    if let reported = reportedHover, reported != folderID || !isHovered {
      reportedHover = nil
      content.actions?.folderRowHoverChanged(reported, isHovered: false, row: box)
    }
    if isHovered, reportedHover == nil {
      reportedHover = folderID
      content.actions?.folderRowHoverChanged(folderID, isHovered: true, row: box)
    }
  }

  // MARK: Clicks

  /// Two quick clicks on the name rename the folder. The first opened or
  /// closed it, and `click(at:)`, which follows, puts it back as it was.
  override func doubleClick(at point: NSPoint, after interval: TimeInterval?) {
    guard let content, content.rename == nil, box.frame.contains(point), let interval,
      interval <= Metrics.Folder.renameInterval, convert(point, to: box).x >= icon.frame.maxX
    else { return }
    content.actions?.beginRenaming(RowRename(row: .folder(content.folder.folderID)))
  }

  override func click(at point: NSPoint) {
    guard let content, content.rename == nil, box.frame.contains(point) else { return }
    content.actions?.toggleFolder(content.folder.folderID)
    content.actions?.folderRowClicked(content.folder.folderID)
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return FolderMenus.items(
      folder: content.folder, canNest: content.canNest, moveTargets: content.moveTargets, actions: content.actions)
  }
}

/// A folder's icon, as Arc's: open while the folder is open, closed while it's
/// closed, with "•••" on it while it's closed and lists a tab. SF Symbols has
/// no open folder, so it's drawn: a back with its tab and, over it, a front
/// that leans out as the folder opens, each a panel whose closed and open
/// paths have the same elements, so one tweens into the other. The panels are
/// shaded as they turn from the light. The icon is tinted with the accent
/// colour in Light Mode, where Arc's takes its Space's, and with the
/// sidebar's in Dark Mode.
final class FolderIconView: ElementView {
  /// The box the closed icon's outline is centred on.
  static let size = NSSize(width: 16, height: 16)
  /// The outline's width.
  static let lineWidth: CGFloat = 1.25

  private(set) var state = PinsLogic.FolderIcon.closed

  /// The layers' own box, which counts down from the top as the paths do.
  private let shapes = CALayer()
  let back = FolderPanel(shadeStart: CGPoint(x: 0, y: 0), shadeEnd: CGPoint(x: 0.6, y: 1))
  let front = FolderPanel(shadeStart: CGPoint(x: 0.1, y: 0), shadeEnd: CGPoint(x: 0.9, y: 1))
  let dots = CAShapeLayer()

  static let animationKey = "clair.folderIcon"

  init() {
    super.init(identifier: "clair.folderIcon")
    setAccessibilityLabel(Self.label(state))
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    wantsLayer = true
    layerContentsRedrawPolicy = .onSetNeedsDisplay
    for panel in [back, front] { shapes.addSublayer(panel.layer) }
    dots.path = Self.dotsPath
    shapes.addSublayer(dots)
    layer?.addSublayer(shapes)
    showPaths()
    // A new accent colour tints it without a relaunch.
    NotificationCenter.default.addObserver(
      self, selector: #selector(systemColorsChanged), name: NSColor.systemColorsDidChangeNotification, object: nil)
  }

  /// Drawn in its box, which is its size.
  override var intrinsicContentSize: NSSize { Self.size }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override var wantsUpdateLayer: Bool { true }

  @objc private func systemColorsChanged() { needsDisplay = true }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    shapes.frame = bounds
    for panel in [back, front] { panel.layOut(in: shapes.bounds) }
    dots.frame = shapes.bounds
    CATransaction.commit()
  }

  override func updateLayer() {
    var colors = Colors(tint: .controlAccentColor, isDark: false)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      colors = Colors(tint: .controlAccentColor, isDark: effectiveAppearance.isDark)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    back.outline.strokeColor = colors.outline.cgColor
    back.fill = colors.back
    front.outline.strokeColor = colors.outline.cgColor
    front.fill = colors.front
    dots.fillColor = colors.outline.cgColor
    CATransaction.commit()
  }

  /// How dark the shade on a panel gets, from none at its top: the back's as
  /// it leans away, and a little of it while closed, and the front's only
  /// while it leans out.
  static func shade(isOpen: Bool) -> (back: CGFloat, front: CGFloat) {
    isOpen ? (0.36, 0.15) : (0.36 * 0.2, 0)
  }

  /// The icon's colours. In Light Mode, as measured in Arc
  /// (docs/reference/arc-folders.md), an outline of the tint, a back of it at
  /// 60% over white and a front at 10%; in Dark Mode, whites over the
  /// sidebar's own colour, opaque so that the front hides the back.
  struct Colors: Equatable {
    let outline: NSColor
    let back: NSColor
    let front: NSColor

    init(tint: NSColor, isDark: Bool) {
      let tint = tint.usingColorSpace(.sRGB) ?? .systemBlue
      let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
      if isDark {
        outline = SidebarTint.dark.blended(withFraction: 0.85, of: white) ?? white
        front = SidebarTint.dark.blended(withFraction: 0.14, of: white) ?? SidebarTint.dark
        back = front
      } else {
        outline = tint
        back = white.blended(withFraction: 0.6, of: tint) ?? tint
        front = white.blended(withFraction: 0.1, of: tint) ?? white
      }
    }
  }

  /// Shows `state`. `animated`, the front leans out or swings back and the
  /// dots fade, when the folder opened or closed, as long as its rows slide.
  func setState(_ new: PinsLogic.FolderIcon, animated: Bool) {
    guard new != state else {
      // A cell reused for another folder in the same state mid-animation.
      if !animated { stopAnimating() }
      return
    }
    let wasOpen = state == .open
    state = new
    // The folder's state, which the row can't carry as a value.
    setAccessibilityLabel(Self.label(new))
    let isOpen = new == .open
    let from = (back.shown, front.shown)
    let dotsFrom = dots.presentation()?.opacity ?? dots.opacity
    stopAnimating()
    showPaths()
    guard animated, isOpen != wasOpen else { return }
    let duration = isOpen ? TabListChange.openingDuration : TabListChange.closingDuration
    back.animate(from: from.0, over: duration)
    front.animate(from: from.1, over: duration)
    dots.animate("opacity", from: dotsFrom, to: dots.opacity, over: duration)
  }

  private func stopAnimating() {
    for panel in [back, front] { panel.stopAnimating() }
    dots.removeAnimation(forKey: Self.animationKey)
  }

  /// The state's paths and dots, at once.
  private func showPaths() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let isOpen = state == .open
    let shade = Self.shade(isOpen: isOpen)
    back.show(Self.back(isOpen: isOpen), shade: shade.back)
    front.show(Self.front(isOpen: isOpen), shade: shade.front)
    dots.opacity = state == .closedWithOpenTabs ? 1 : 0
    CATransaction.commit()
  }

  /// What VoiceOver, and the runtime suite, read for each state.
  static func label(_ state: PinsLogic.FolderIcon) -> String {
    switch state {
    case .open:
      String(
        localized: "Open", bundle: #bundle,
        comment: "VoiceOver label of a sidebar folder's icon while the folder is open.")
    case .closed:
      String(
        localized: "Closed", bundle: #bundle,
        comment: "VoiceOver label of a sidebar folder's icon while the folder is closed.")
    case .closedWithOpenTabs:
      String(
        localized: "Closed, with open tabs", bundle: #bundle,
        comment: "VoiceOver label of a sidebar folder's icon while the folder is closed and one of its tabs is open.")
    }
  }

  // MARK: Paths

  // Arc's shapes, measured in its icon (docs/reference/arc-folders.md), in a
  // box of 16 pt. Closed, it's 17.25 pt each way with its outline. Open, the
  // back leans a little towards the leading edge and its tab drops, and the
  // front, shorter, leans out past the box's trailing edge.

  /// A corner of a shape, and how far along each side its curve starts.
  private typealias Corner = (x: CGFloat, y: CGFloat, round: CGFloat)

  /// The closed shape through `corners`, each rounded. Every shape of as
  /// many corners has the same elements, whatever its corners are.
  private static func shape(_ corners: [Corner]) -> CGPath {
    /// The point `distance` from corner `index` towards corner `other`.
    func point(_ index: Int, towards other: Int, _ distance: CGFloat) -> CGPoint {
      let from = corners[index], to = corners[(other + corners.count) % corners.count]
      let length = max(hypot(to.x - from.x, to.y - from.y), 0.001)
      return CGPoint(
        x: from.x + (to.x - from.x) / length * distance, y: from.y + (to.y - from.y) / length * distance)
    }
    // How far a curve's control points lie towards the corner, for a
    // quarter circle.
    let kappa: CGFloat = 0.5523
    let path = CGMutablePath()
    for (index, corner) in corners.enumerated() {
      let start = point(index, towards: index - 1, corner.round)
      let end = point(index, towards: index + 1, corner.round)
      if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
      path.addCurve(
        to: end, control1: point(index, towards: index - 1, corner.round * (1 - kappa)),
        control2: point(index, towards: index + 1, corner.round * (1 - kappa)))
    }
    path.closeSubpath()
    return path
  }

  /// The back with its tab: its corners from the bottom leading one,
  /// clockwise, by way of the tab's end and the foot of its slope.
  static func back(isOpen: Bool) -> CGPath {
    shape(
      isOpen
        ? [
          (1.6, 16, 1.1), (-0.8, 2.1, 1.3), (4.4, 2.1, 0.6), (6.4, 4.1, 0.6), (13.6, 4.1, 1.4), (13.6, 16, 1.4),
        ]
        : [(0, 16, 2.1), (0, 0, 1.9), (7.3, 0, 0.6), (9.2, 1.9, 0.6), (16, 1.9, 1.9), (16, 16, 2.1)])
  }

  /// The front: upright under the tab while closed, leaning out while open.
  /// Its corners from the bottom leading one, clockwise.
  static func front(isOpen: Bool) -> CGPath {
    shape(
      isOpen
        ? [(1.6, 16, 1.3), (5.1, 5.6, 1.9), (19.2, 5.6, 1.3), (15.8, 16, 1.9)]
        : [(0, 16, 2.1), (0, 3.9, 0), (16, 3.9, 0), (16, 16, 2.1)])
  }

  /// "•••", on the closed front: on whole points, so a dot is as sharp on a
  /// display of one pixel a point.
  static let dotsPath: CGPath = {
    let path = CGMutablePath()
    for x in [4, 8, 12] {
      path.addEllipse(in: CGRect(x: x - 1, y: 9, width: 2, height: 2))
    }
    return path
  }()
}

/// The back or the front of a folder's icon: its outline over a fill that
/// darkens from its top to its bottom, both of one path.
@MainActor
final class FolderPanel {
  /// How far past the icon's box an open panel reaches, at most.
  private static let overhang: CGFloat = 5

  /// Its layer, whose bounds are the icon's box.
  let layer = CALayer()
  let outline = CAShapeLayer()
  private let gradient = CAGradientLayer()
  private let shape = CAShapeLayer()
  private var shade: CGFloat = 0
  var fill = NSColor.clear {
    didSet { gradient.colors = Self.colors(of: fill, shade: shade) }
  }

  /// What the panel shows, partway through an animation too.
  struct Shown {
    fileprivate let path: CGPath?
    fileprivate let colors: [Any]?
  }

  init(shadeStart: CGPoint, shadeEnd: CGPoint) {
    outline.lineWidth = FolderIconView.lineWidth
    outline.lineJoin = .round
    outline.lineCap = .round
    outline.fillColor = nil
    gradient.startPoint = shadeStart
    gradient.endPoint = shadeEnd
    gradient.mask = shape
    layer.addSublayer(gradient)
    layer.addSublayer(outline)
  }

  /// Places it in the icon's box. The gradient is as wide as the panel gets,
  /// and its mask is placed in it so that the paths are in the box.
  func layOut(in box: CGRect) {
    layer.frame = box
    outline.frame = layer.bounds
    gradient.frame = layer.bounds.insetBy(dx: -Self.overhang, dy: 0)
    shape.frame = layer.bounds.offsetBy(dx: Self.overhang, dy: 0)
  }

  var path: CGPath? { outline.path }

  var shown: Shown {
    Shown(
      path: outline.presentation()?.path ?? outline.path, colors: gradient.presentation()?.colors ?? gradient.colors)
  }

  func show(_ path: CGPath, shade: CGFloat) {
    outline.path = path
    shape.path = path
    self.shade = shade
    gradient.colors = Self.colors(of: fill, shade: shade)
  }

  func animate(from shown: Shown, over duration: TimeInterval) {
    outline.animate("path", from: shown.path, to: outline.path, over: duration)
    shape.animate("path", from: shown.path, to: shape.path, over: duration)
    gradient.animate("colors", from: shown.colors, to: gradient.colors, over: duration)
  }

  var isAnimating: Bool { outline.animation(forKey: FolderIconView.animationKey) != nil }

  func stopAnimating() {
    for layer in [outline, shape, gradient] { layer.removeAnimation(forKey: FolderIconView.animationKey) }
  }

  private static func colors(of fill: NSColor, shade: CGFloat) -> [CGColor] {
    let black = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    return [fill.cgColor, (fill.blended(withFraction: shade, of: black) ?? fill).cgColor]
  }
}

extension CALayer {
  /// Takes `keyPath` from one value to another as a folder's rows slide.
  fileprivate func animate(_ keyPath: String, from: Any?, to: Any?, over duration: TimeInterval) {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.fromValue = from
    animation.toValue = to
    animation.duration = duration
    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
    add(animation, forKey: FolderIconView.animationKey)
  }
}
