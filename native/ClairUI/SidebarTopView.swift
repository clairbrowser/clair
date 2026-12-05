// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// `SidebarTopView` for `SidebarView`, which keeps it until the sidebar's
/// root is AppKit (migrate-sidebar-to-appkit phase 8). It reports the
/// controls' frames for Chromium's bubbles through `AnchorFramesKey`, with
/// the footer's.
struct SidebarTop: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?
  /// Whether the pointer is over the sidebar, which shows the URL field's
  /// buttons.
  var isSidebarHovered = false

  @State private var frames: [AnchorControl: CGRect] = [:]
  @Environment(\.anchorCoordinateSpace) private var space

  var body: some View {
    Representable(
      model: model, actions: actions, isSidebarHovered: isSidebarHovered, shape: SidebarTopView.Shape(model),
      onControlFrames: { new in
        // After SwiftUI's update, which this may be called from.
        DispatchQueue.main.async { if frames != new { frames = new } }
      }
    )
    .background(
      GeometryReader { proxy in
        let origin = proxy.frame(in: .named(space)).origin
        Color.clear.preference(
          key: AnchorFramesKey.self, value: frames.mapValues { $0.offsetBy(dx: origin.x, dy: origin.y) })
      })
  }

  private struct Representable: NSViewRepresentable {
    let model: BrowserWindowModel
    weak var actions: (any SidebarActions)?
    let isSidebarHovered: Bool
    /// What its height depends on, which SwiftUI reads, so that it sizes the
    /// view again when it changes.
    let shape: SidebarTopView.Shape
    let onControlFrames: ([AnchorControl: CGRect]) -> Void

    func makeNSView(context: Context) -> SidebarTopView {
      SidebarTopView(model: model, actions: actions)
    }

    func updateNSView(_ view: SidebarTopView, context: Context) {
      view.isSidebarHovered = isSidebarHovered
      view.onControlFrames = onControlFrames
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SidebarTopView, context: Context) -> CGSize? {
      let width = proposal.width ?? nsView.bounds.width
      return CGSize(width: width, height: shape.height(width: width))
    }
  }
}

/// The top of the sidebar, as in Arc (migrate-sidebar-to-appkit D20): the
/// top row, then the URL field 6 pt below it, the pinned extensions 8 pt
/// below that, and in an incognito window its badge, where a normal window
/// shows its Space. While the toolbar shows, the field and the extensions are
/// in it (add-page-toolbar D5); a split's pane headers leave them here, as in
/// Arc. The New Space form takes the field's place too.
final class SidebarTopView: NSView {
  /// The gaps above the field, the extensions and the badge, and their side
  /// insets.
  static let fieldTop: CGFloat = 6
  static let extensionsTop: CGFloat = 8
  static let badgeTop: CGFloat = 8
  static let inset: CGFloat = 8

  /// What the section's height depends on.
  struct Shape: Equatable {
    var topRowHeight: CGFloat
    var showsField: Bool
    var extensionCount: Int
    var showsBadge: Bool

    @MainActor
    init(_ model: BrowserWindowModel) {
      topRowHeight = TopRowView.height(of: model)
      showsField = model.newSpaceForm == nil && model.sidebarShowsControls
      extensionCount = showsField ? model.pinnedExtensionActions.count : 0
      showsBadge = model.profileKind == .incognito && model.newSpaceForm == nil
    }

    func height(width: CGFloat) -> CGFloat {
      var height = topRowHeight
      if showsField { height += SidebarTopView.fieldTop + URLFieldView.height }
      if extensionCount > 0 {
        height +=
          SidebarTopView.extensionsTop
          + PinnedExtensionsView.height(count: extensionCount, width: width - 2 * SidebarTopView.inset)
      }
      if showsBadge { height += SidebarTopView.badgeTop + IncognitoBadgeView.rowHeight }
      return height
    }
  }

  private let model: BrowserWindowModel
  private weak var actions: (any SidebarActions)?
  private let topRow: TopRowView
  private let field: URLFieldView
  private let extensions = PinnedExtensionsView()
  private let badge = IncognitoBadgeView()
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  private var shape: Shape?

  /// Whether the pointer is over the sidebar, which shows the URL field's
  /// buttons.
  var isSidebarHovered = false {
    didSet { field.isSidebarHovered = isSidebarHovered }
  }
  /// The controls' frames changed, in the section's coordinates.
  var onControlFrames: ([AnchorControl: CGRect]) -> Void = { _ in }
  private var fieldFrames: [AnchorControl: CGRect] = [:]

  init(model: BrowserWindowModel, actions: (any SidebarActions)?) {
    self.model = model
    self.actions = actions
    topRow = TopRowView(model: model, actions: actions)
    field = URLFieldView(model: model, actions: actions)
    super.init(frame: .zero)
    field.onControlFrames = { [weak self] frames in
      self?.fieldFrames = frames
      self?.reportFrames()
    }
    extensions.run = { [weak model, weak actions] id in
      model?.usedSidebarControls = true
      actions?.runExtension(id, pinned: true)
    }
    extensions.contextMenu = { [weak actions] id in actions?.contextMenu(forExtension: id) }
    // AppKit lays the row out after the section, so a new tile has its frame
    // only then.
    extensions.onLayout = { [weak self] in self?.reportFrames() }
    for view in [topRow, field, extensions, badge] { addSubview(view) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  private func update() {
    let shape = Shape(model)
    self.shape = shape
    field.isHidden = !shape.showsField
    extensions.isHidden = shape.extensionCount == 0
    extensions.isWindowKey = model.isWindowKey
    if shape.extensionCount > 0 {
      extensions.show(model.pinnedExtensionActions)
    } else {
      extensions.show([])
    }
    badge.isHidden = !shape.showsBadge
    needsLayout = true
  }

  override func layout() {
    super.layout()
    guard let shape else { return }
    let width = bounds.width
    var y = shape.topRowHeight
    topRow.frame = CGRect(x: 0, y: 0, width: width, height: y)
    if shape.showsField {
      y += Self.fieldTop
      field.frame = onPixels(CGRect(x: Self.inset, y: y, width: width - 2 * Self.inset, height: URLFieldView.height))
      y += URLFieldView.height
    }
    if shape.extensionCount > 0 {
      y += Self.extensionsTop
      let height = PinnedExtensionsView.height(count: shape.extensionCount, width: width - 2 * Self.inset)
      extensions.frame = onPixels(CGRect(x: Self.inset, y: y, width: width - 2 * Self.inset, height: height))
      y += height
    }
    if shape.showsBadge {
      y += Self.badgeTop
      badge.frame = CGRect(x: 0, y: y, width: width, height: IncognitoBadgeView.rowHeight)
    }
    reportFrames()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// The controls' frames, as SwiftUI's `anchorFrame` reported them: the
  /// field's while it shows, and each pinned extension's.
  private func reportFrames() {
    var frames: [AnchorControl: CGRect] = [:]
    if !field.isHidden {
      for (control, frame) in fieldFrames { frames[control] = field.convert(frame, to: self) }
    }
    if !extensions.isHidden {
      for tile in extensions.tiles { frames[.extensionAction(tile.extensionID)] = tile.convert(tile.bounds, to: self) }
    }
    onControlFrames(frames)
  }
}

/// Arc's incognito badge, where a normal window shows its Space, as measured:
/// a barely lighter 22 pt capsule 14 pt in, a near-white crossed-out eye
/// 17 pt wide and 6.5 pt in, and "Incognito" in dim grey 3.5 pt after it, in
/// a 37 pt row.
final class IncognitoBadgeView: NSView {
  static let rowHeight: CGFloat = 37
  static let leading: CGFloat = 14
  static let height: CGFloat = 22
  static let eyeLeading: CGFloat = 6.5
  static let eyeWidth: CGFloat = 17
  static let gap: CGFloat = 3.5
  static let trailing: CGFloat = 6

  private let capsule = FadingFillView(cornerRadius: IncognitoBadgeView.height / 2)
  /// The badge, which VoiceOver reads as its text, as SwiftUI's combined
  /// element.
  private let element = ElementView(.staticText, identifier: "")
  private let eye = SymbolView()
  private let label = TextLabel(
    String(
      localized: "Incognito", bundle: #bundle,
      comment: "Badge at the top of an incognito window's sidebar, where a normal window shows its Space."),
    font: .systemFont(ofSize: 11, weight: .medium), color: .primary(opacity: 0.4))

  override init(frame: NSRect) {
    super.init(frame: frame)
    capsule.show(.primary(opacity: 0.03), animated: false)
    eye.show("eye.slash", size: 11.5, weight: .medium)
    eye.color = .primary(opacity: 0.94)
    label.setAccessibilityElement(false)
    element.setAccessibilityValue(label.stringValue)
    for view in [capsule, eye, label] { element.addSubview(view) }
    addSubview(element)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    // The badge in the middle of its row, and what's in it placed from
    // there, as SwiftUI places it.
    let text = label.intrinsicContentSize
    let width = Self.eyeLeading + Self.eyeWidth + Self.gap + text.width + Self.trailing
    let badge = CGRect(
      x: Self.leading, y: (Self.rowHeight - Self.height) / 2, width: width, height: Self.height)
    element.frame = onPixels(badge)
    capsule.frame = element.bounds
    let eyeBox = CGRect(x: badge.minX + Self.eyeLeading, y: badge.minY, width: Self.eyeWidth, height: badge.height)
    eye.place(in: onPixels(eyeBox).offsetBy(dx: -element.frame.minX, dy: -element.frame.minY))
    let textRect = CGRect(
      x: eyeBox.maxX + Self.gap, y: badge.minY + (badge.height - text.height) / 2, width: text.width,
      height: text.height)
    label.frame = onPixels(textRect).offsetBy(dx: -element.frame.minX, dy: -element.frame.minY)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}
