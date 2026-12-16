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
  }

  private var content: Content?
  private let icon = FolderIconView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    titleLabel.font = Metrics.Folder.nameFont
    // Arc's icon is wider than a favicon, centred where favicons are, so the
    // name lines up with the tabs' titles.
    let overhang = (FolderIconView.size.width - Metrics.Row.iconSize) / 2
    placeLeading(icon, inset: Metrics.Row.horizontalPadding - overhang, gap: Metrics.Row.titleGap - overhang)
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
    icon.state = PinsLogic.folderIcon(folder)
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
    hoverChanged()
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: false, isHovered: box.isHovered, isWindowKey: true)
    setButtonHidden(!PinsLogic.showsCloseFolder(content.folder, isHovered: box.isHovered) || content.rename != nil)
  }

  // MARK: Clicks

  override func click(at point: NSPoint) {
    guard let content, content.rename == nil, box.frame.contains(point) else { return }
    content.actions?.toggleFolder(content.folder.folderID)
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return FolderMenus.items(
      folder: content.folder, canNest: content.canNest, moveTargets: content.moveTargets, actions: content.actions)
  }
}

/// A folder's icon, drawn: open while the folder is open, closed while it's
/// closed, with "•••" inside while it's closed and lists a tab, as Arc's. SF Symbols has no open folder.
final class FolderIconView: ElementView {
  /// The box the paths are drawn in, which is Arc's icon's size in points.
  static let size = NSSize(width: 20, height: 18)
  /// The outline's width.
  static let lineWidth: CGFloat = 1.5

  var state = PinsLogic.FolderIcon.closed {
    didSet {
      guard state != oldValue else { return }
      // The folder's state, which the row can't carry as a value.
      setAccessibilityLabel(Self.label(state))
      needsDisplay = true
    }
  }

  init() {
    super.init(identifier: "clair.folderIcon")
    setAccessibilityLabel(Self.label(state))
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  /// Drawn in its box, which is its size.
  override var intrinsicContentSize: NSSize { Self.size }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    NSColor.labelColor.set()
    context.setLineWidth(Self.lineWidth)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    func stroke(_ path: CGPath) {
      context.addPath(path)
      context.strokePath()
    }
    switch state {
    case .open:
      stroke(Self.openBack)
      stroke(Self.openFront)
    case .closed, .closedWithOpenTabs:
      stroke(Self.closed)
      if state == .closedWithOpenTabs {
        for x in [6.6, 10.0, 13.4] {
          context.fillEllipse(in: CGRect(x: x - 1.1, y: 11.6 - 1.1, width: 2.2, height: 2.2))
        }
      }
    }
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

  /// A closed folder: the body with its tab, and the line under the tab.
  static let closed: CGPath = {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 1.75, y: 7))
    path.addLine(to: CGPoint(x: 1.75, y: 3.6))
    path.addQuadCurve(to: CGPoint(x: 3.35, y: 2), control: CGPoint(x: 1.75, y: 2))
    path.addLine(to: CGPoint(x: 6.9, y: 2))
    path.addLine(to: CGPoint(x: 8.6, y: 4))
    path.addLine(to: CGPoint(x: 16.65, y: 4))
    path.addQuadCurve(to: CGPoint(x: 18.25, y: 5.6), control: CGPoint(x: 18.25, y: 4))
    path.addLine(to: CGPoint(x: 18.25, y: 14.65))
    path.addQuadCurve(to: CGPoint(x: 16.65, y: 16.25), control: CGPoint(x: 18.25, y: 16.25))
    path.addLine(to: CGPoint(x: 3.35, y: 16.25))
    path.addQuadCurve(to: CGPoint(x: 1.75, y: 14.65), control: CGPoint(x: 1.75, y: 16.25))
    path.closeSubpath()
    path.move(to: CGPoint(x: 1.75, y: 7))
    path.addLine(to: CGPoint(x: 18.25, y: 7))
    return path
  }()

  /// An open folder: the back with its tab, and the front flap leaning out.
  static let openBack: CGPath = {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 1.75, y: 16.25))
    path.addLine(to: CGPoint(x: 1.75, y: 3.6))
    path.addQuadCurve(to: CGPoint(x: 3.35, y: 2), control: CGPoint(x: 1.75, y: 2))
    path.addLine(to: CGPoint(x: 6.9, y: 2))
    path.addLine(to: CGPoint(x: 8.6, y: 4))
    path.addLine(to: CGPoint(x: 14.9, y: 4))
    path.addQuadCurve(to: CGPoint(x: 16.5, y: 5.6), control: CGPoint(x: 16.5, y: 4))
    path.addLine(to: CGPoint(x: 16.5, y: 7.25))
    return path
  }()

  static let openFront: CGPath = {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 1.75, y: 16.25))
    path.addLine(to: CGPoint(x: 4.6, y: 8.4))
    path.addQuadCurve(to: CGPoint(x: 6.1, y: 7.25), control: CGPoint(x: 4.95, y: 7.25))
    path.addLine(to: CGPoint(x: 18.6, y: 7.25))
    path.addQuadCurve(to: CGPoint(x: 19.1, y: 8.1), control: CGPoint(x: 19.4, y: 7.25))
    path.addLine(to: CGPoint(x: 16.4, y: 15.4))
    path.addQuadCurve(to: CGPoint(x: 15.2, y: 16.25), control: CGPoint(x: 16.1, y: 16.25))
    path.closeSubpath()
    return path
  }()
}
