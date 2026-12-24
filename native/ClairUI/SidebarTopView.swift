// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The top of the sidebar, as in Arc: the top row, then the URL field 6 pt
/// below it, the pinned extensions 8 pt below that, and in an incognito
/// window its badge, where a normal window shows its Space, with Clear at
/// the row's other end while the pointer is over the sidebar. While the toolbar
/// shows, the field and the extensions are in it; a split's pane headers
/// leave them here, as in Arc. The New Space form takes the field's place
/// too.
///
/// One column, which leaves out what doesn't show; it reads the model in
/// `updateConstraints()` and `layout()`.
final class SidebarTopView: NSView {
  /// The gaps above the field, the extensions and the badge, and their side
  /// insets.
  static let fieldTop: CGFloat = 6
  static let extensionsTop: CGFloat = 8
  static let badgeTop: CGFloat = 8
  static let inset: CGFloat = 8

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let column = NSStackView()
  let topRow: TopRowView
  private let field: URLFieldView
  private let extensions = PinnedExtensionsView()
  /// The field and the extensions with their side insets.
  private let fieldRow = NSView()
  private let extensionsRow = NSView()
  private let badge = IncognitoBadgeView()

  /// Whether the pointer is over the sidebar, which shows the URL field's
  /// buttons.
  var isSidebarHovered = false {
    didSet {
      field.isSidebarHovered = isSidebarHovered
      if isSidebarHovered != oldValue { clearEffect?.start() }
    }
  }
  /// Fades the badge's Clear in and out as the sidebar's hover and the
  /// window's tabs change.
  private var clearEffect: ModelEffect?

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    topRow = TopRowView(model: model, actions: actions)
    field = URLFieldView(model: model, actions: actions)
    super.init(frame: .zero)
    extensions.run = { [weak model, weak actions] id in
      model?.usedSidebarControls = true
      actions?.runExtension(id, pinned: true)
    }
    extensions.contextMenu = { [weak actions] id in actions?.contextMenu(forExtension: id) }
    badge.onClear = { [weak actions] in actions?.clearToday() }
    for (row, view) in [(fieldRow, field), (extensionsRow, extensions)] as [(NSView, NSView)] {
      row.addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.inset),
        view.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.inset),
        view.topAnchor.constraint(equalTo: row.topAnchor), view.bottomAnchor.constraint(equalTo: row.bottomAnchor),
      ])
    }
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = 0
    // What doesn't show leaves the column, keeping its constraints.
    column.detachesHiddenViews = true
    for view in [topRow, fieldRow, extensionsRow, badge] {
      column.addArrangedSubview(view)
      view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    }
    column.setCustomSpacing(Self.extensionsTop, after: fieldRow)
    column.setCustomSpacing(Self.badgeTop, after: extensionsRow)
    addSubview(constrained: column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
      column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      clearEffect = nil
    } else if clearEffect == nil, model.profileKind == .incognito {
      clearEffect = ModelEffect { [weak self] in self?.followClear() }
    }
  }

  private func followClear() {
    let shows = PinsLogic.showsIncognitoClear(
      todayRowCount: TabListLogic.rowCount(model.tabs), profileKind: model.profileKind,
      isSidebarHovered: isSidebarHovered)
    badge.setShowsClear(shows, animated: window?.isVisible == true)
  }

  /// The empty room between the sections is the sidebar's, which moves the
  /// window.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return [self, column, fieldRow, extensionsRow].contains { $0 === hit } ? nil : hit
  }

  /// Whether the field shows: not while the toolbar or the New Space form
  /// holds its place.
  private var showsField: Bool { model.newSpaceForm == nil && model.sidebarShowsControls }

  override func updateConstraints() {
    let showsField = showsField
    fieldRow.isHidden = !showsField
    extensionsRow.isHidden = !showsField || model.pinnedExtensionActions.isEmpty
    badge.isHidden = !(model.profileKind == .incognito && model.newSpaceForm == nil)
    let spacing = showsField ? Self.fieldTop : Self.badgeTop
    if column.customSpacing(after: topRow) != spacing { column.setCustomSpacing(spacing, after: topRow) }
    super.updateConstraints()
  }

  override func layout() {
    extensions.isWindowKey = model.isWindowKey
    extensions.show(showsField ? model.pinnedExtensionActions : [])
    super.layout()
  }

  /// The controls' frames, in the section's coordinates, for Chromium's
  /// bubbles to hang from: the field's while it shows, and each pinned
  /// extension's.
  func controlFrames() -> [AnchorControl: CGRect] {
    var frames: [AnchorControl: CGRect] = [:]
    if !fieldRow.isHidden {
      for (control, frame) in field.controlFrames() { frames[control] = field.convert(frame, to: self) }
    }
    if !extensionsRow.isHidden {
      for tile in extensions.tiles { frames[.extensionAction(tile.extensionID)] = tile.convert(tile.bounds, to: self) }
    }
    return frames
  }
}

/// Arc's incognito badge, where a normal window shows its Space, as measured:
/// a barely lighter 22 pt capsule 14 pt in, a near-white crossed-out eye
/// 17 pt wide and 6.5 pt in, and "Incognito" in dim grey 3.5 pt after it, in
/// a 37 pt row. At the row's other end, as far in, Clear, which closes the
/// window's tabs, while the pointer is over the sidebar. Laid out by
/// constraints; the badge's label truncates in a row too narrow for both.
final class IncognitoBadgeView: NSView {
  static let rowHeight: CGFloat = 37
  static let leading: CGFloat = 14
  static let height: CGFloat = 22
  static let eyeLeading: CGFloat = 6.5
  static let eyeWidth: CGFloat = 17
  static let gap: CGFloat = 3.5
  static let trailing: CGFloat = 6
  /// Between the badge and Clear, at least.
  static let clearGap: CGFloat = 4

  private let clear = ClearButtonView(place: .incognitoBadge)
  private(set) var showsClear = false
  var onClear: () -> Void {
    get { clear.onClick }
    set { clear.onClick = newValue }
  }

  private let capsule = FadingFillView(cornerRadius: IncognitoBadgeView.height / 2)
  /// The badge, which VoiceOver reads as one element with its text.
  private let element = ElementView(.staticText, identifier: "")
  private let eye = NSImageView.symbol("eye.slash", size: 11.5, weight: .medium, color: .primary(opacity: 0.94))
  private let label = NSTextField.label(
    String(
      localized: "Incognito", bundle: #bundle,
      comment: "Badge at the top of an incognito window's sidebar, where a normal window shows its Space."),
    font: .systemFont(ofSize: 11, weight: .medium), color: .primary(opacity: 0.4), isElement: false)

  override init(frame: NSRect) {
    super.init(frame: frame)
    capsule.show(.primary(opacity: 0.03), animated: false)
    element.setAccessibilityValue(label.stringValue)
    for view in [capsule, eye, label] { element.addSubview(constrained: view) }
    addSubview(constrained: element)
    addSubview(constrained: clear)
    clear.setShown(false, animated: false)
    // The badge's label is cut short before it reaches Clear; a row too
    // narrow for the eye and Clear leaves them one over the other.
    let clearOfBadge = element.trailingAnchor.constraint(
      lessThanOrEqualTo: clear.leadingAnchor, constant: -Self.clearGap)
    clearOfBadge.priority = .init(999)
    NSLayoutConstraint.activate([
      element.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.leading),
      element.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.leading),
      clearOfBadge,
      clear.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.leading),
      clear.centerYAnchor.constraint(equalTo: centerYAnchor),
      element.centerYAnchor.constraint(equalTo: centerYAnchor),
      element.heightAnchor.constraint(equalToConstant: Self.height),
      capsule.leadingAnchor.constraint(equalTo: element.leadingAnchor),
      capsule.trailingAnchor.constraint(equalTo: element.trailingAnchor),
      capsule.topAnchor.constraint(equalTo: element.topAnchor),
      capsule.bottomAnchor.constraint(equalTo: element.bottomAnchor),
      // The eye in the middle of its box.
      eye.centerXAnchor.constraint(equalTo: element.leadingAnchor, constant: Self.eyeLeading + Self.eyeWidth / 2),
      eye.centerYAnchor.constraint(equalTo: element.centerYAnchor),
      label.leadingAnchor.constraint(
        equalTo: element.leadingAnchor, constant: Self.eyeLeading + Self.eyeWidth + Self.gap),
      label.trailingAnchor.constraint(equalTo: element.trailingAnchor, constant: -Self.trailing),
      label.centerYAnchor.constraint(equalTo: element.centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows Clear, fading; at once when not `animated`.
  func setShowsClear(_ shows: Bool, animated: Bool) {
    guard shows != showsClear else { return }
    showsClear = shows
    clear.setShown(shows, animated: animated)
  }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.rowHeight) }
}
