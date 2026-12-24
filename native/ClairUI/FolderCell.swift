// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A folder's row in the pinned section (add-tab-folders design D4, D5): its
/// icon and name, the hover pill, a click that opens or closes it, and the −
/// button, "Close This Folder", while it's closed and lists a tab. The table takes
/// drops on it (migrate-sidebar-to-appkit D6).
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
    // Arc's icon is wider than a favicon, about centred where favicons are,
    // and the name lines up with the tabs' titles. The icon sits a point
    // further towards the leading edge, so its ink ends 9.5 pt before the
    // name while closed and 6.5 pt while open, as Arc's (match-arc-plus-menu
    // D7).
    let overhang = (FolderIconView.size.width - Metrics.Row.iconSize) / 2
    let lead = Metrics.Folder.iconLead
    placeLeading(
      icon, inset: Metrics.Row.horizontalPadding - overhang - lead, gap: Metrics.Row.titleGap - overhang + lead)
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
    // or one that comes into view (animate-folder-open-and-close D4).
    icon.setState(
      PinsLogic.folderIcon(folder),
      animated: isSameRow && window != nil && !reducesMotion())
    showTitle(folder.name)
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
  /// pointer goes over to it, as in Arc (match-arc-folder-popover-motion D8).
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
    pill.showRow(
      isActive: false, isHovered: box.isHovered || showsPopover, isWindowKey: true, isSelected: isSelected)
    setButtonHidden(!PinsLogic.showsCloseFolder(content.folder, isHovered: box.isHovered) || content.rename != nil)
    reportHover()
  }

  /// The folder whose row the pointer was last reported over, if any.
  private var reportedHover: FolderID?

  /// Tells the window when the pointer comes over the row or leaves it, as
  /// not over it while it's renamed, for the folder's popover
  /// (add-folder-hover-list D2). A cell given another folder's row reports
  /// the first left.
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
/// no open folder, so it's drawn (animate-folder-open-and-close D4): a back
/// with its tab and, over it, a front that leans out as the folder opens,
/// each a shape layer whose closed and open paths have the same elements, so
/// one tweens into the other. Both are filled and tinted with the accent
/// colour, where Arc's takes its Space's.
final class FolderIconView: ElementView {
  /// The box the paths are drawn in, which is Arc's icon's size in points.
  static let size = NSSize(width: 20, height: 18)
  /// The outline's width.
  static let lineWidth: CGFloat = 1.5

  private(set) var state = PinsLogic.FolderIcon.closed

  /// The layers' own box, which counts down from the top as the paths do.
  private let shapes = CALayer()
  let back = CAShapeLayer()
  let front = CAShapeLayer()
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
    for shape in [back, front] {
      shape.lineWidth = Self.lineWidth
      shape.lineJoin = .round
      shape.lineCap = .round
      shapes.addSublayer(shape)
    }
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
    for shape in [back, front, dots] { shape.frame = shapes.bounds }
    CATransaction.commit()
  }

  override func updateLayer() {
    var colors = Colors(tint: .controlAccentColor, isDark: false)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      colors = Colors(
        tint: .controlAccentColor,
        isDark: effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    back.strokeColor = colors.outline.cgColor
    back.fillColor = colors.back.cgColor
    front.strokeColor = colors.outline.cgColor
    front.fillColor = colors.front.cgColor
    dots.fillColor = colors.outline.cgColor
    CATransaction.commit()
  }

  /// The icon's colours for a tint, as measured in Arc
  /// (docs/reference/arc-folders.md): in Light Mode an outline of the tint, a
  /// back of it at 60% over white and a front at 10%; in Dark Mode the outline
  /// and the front trade places.
  struct Colors: Equatable {
    let outline: NSColor
    let back: NSColor
    let front: NSColor

    init(tint: NSColor, isDark: Bool) {
      let tint = tint.usingColorSpace(.sRGB) ?? .systemBlue
      let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
      let pale = white.blended(withFraction: 0.1, of: tint) ?? white
      outline = isDark ? pale : tint
      back = white.blended(withFraction: 0.6, of: tint) ?? tint
      front = isDark ? tint : pale
    }
  }

  /// Shows `state`. `animated`, the front leans out or swings back and the
  /// dots fade, when the folder opened or closed, as long as its rows slide.
  func setState(_ new: PinsLogic.FolderIcon, animated: Bool) {
    guard new != state else {
      // A cell reused for another folder in the same state mid-animation.
      if !animated { for shape in [back, front, dots] { shape.removeAnimation(forKey: Self.animationKey) } }
      return
    }
    let wasOpen = state == .open
    state = new
    // The folder's state, which the row can't carry as a value.
    setAccessibilityLabel(Self.label(new))
    let isOpen = new == .open
    let from = (back.presentation()?.path ?? back.path, front.presentation()?.path ?? front.path)
    let dotsFrom = dots.presentation()?.opacity ?? dots.opacity
    for shape in [back, front, dots] { shape.removeAnimation(forKey: Self.animationKey) }
    showPaths()
    guard animated, isOpen != wasOpen else { return }
    let duration = isOpen ? TabListChange.openingDuration : TabListChange.closingDuration
    func animate(_ shape: CAShapeLayer, _ keyPath: String, from: Any?, to: Any?) {
      let animation = CABasicAnimation(keyPath: keyPath)
      animation.fromValue = from
      animation.toValue = to
      animation.duration = duration
      animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
      shape.add(animation, forKey: Self.animationKey)
    }
    animate(back, "path", from: from.0, to: back.path)
    animate(front, "path", from: from.1, to: front.path)
    animate(dots, "opacity", from: dotsFrom, to: dots.opacity)
  }

  /// The state's paths and dots, at once.
  private func showPaths() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    back.path = Self.back(isOpen: state == .open)
    front.path = Self.front(isOpen: state == .open)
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

  // Arc's shapes, measured in its icon (docs/reference/arc-folders.md). Closed,
  // it's about 18.6 pt wide and 18.8 pt high with its outline, a little past
  // the box. Open, the back leans a little towards the leading edge and its
  // tab drops, and the front, shorter, leans out past the box's trailing
  // edge.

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
          (3.2, 17.65, 1.2), (0.55, 2.6, 1.4), (6.2, 2.6, 0.6), (8.25, 4.8, 0.6), (16, 4.8, 1.5), (16, 17.65, 1.5),
        ]
        : [
          (1.45, 17.65, 2.25), (1.45, 0.35, 2), (9.3, 0.35, 0.6), (11.3, 2.4, 0.6), (18.55, 2.4, 2),
          (18.55, 17.65, 2.25),
        ])
  }

  /// The front: upright under the tab while closed, leaning out while open.
  /// Its corners from the bottom leading one, clockwise.
  static func front(isOpen: Bool) -> CGPath {
    shape(
      isOpen
        ? [(3.2, 17.65, 1.4), (6.9, 6.4, 2), (22, 6.4, 1.4), (18.3, 17.65, 2)]
        : [(1.45, 17.65, 2.25), (1.45, 4.5, 0), (18.55, 4.5, 0), (18.55, 17.65, 2.25)])
  }

  /// "•••", on the closed front.
  static let dotsPath: CGPath = {
    let path = CGMutablePath()
    for x in [6.2, 10.0, 13.8] {
      path.addEllipse(in: CGRect(x: x - 1.45, y: 11.1 - 1.45, width: 2.9, height: 2.9))
    }
    return path
  }()
}
