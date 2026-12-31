// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A blank window's header, where a regular window shows its Space (blank-window
/// spec, "A blank window's sidebar"): "This Window", and at the row's other end
/// "Move to…" while the window lists a tab and the pointer is over the sidebar.
/// That opens a menu of the Spaces, as right-clicking the header does, and the
/// one chosen takes every tab of the window. VoiceOver reads the title, whose
/// "Move to…" action opens the menu wherever the pointer is.
///
/// It takes the Space header's room, font and inset. The title is cut short
/// before the button while that shows.
final class BlankWindowHeaderView: NSView, NSMenuDelegate {
  static let title = String(
    localized: "This Window", bundle: #bundle,
    comment: """
      Header of a blank window's sidebar, where other windows show their Space's name. The window's tabs are in no \
      Space.
      """)
  static let moveTitle = String(
    localized: "Move to…", bundle: #bundle,
    comment: """
      Button in the header of a blank window's sidebar. Opens a menu of the Spaces, and the one chosen takes all the \
      window's tabs.
      """)
  /// Between the title and the button, at least.
  static let gap: CGFloat = 4

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let element = ElementView(.staticText, identifier: "clair.blankWindowHeader")
  let button = MoveAllTabsButton(title: BlankWindowHeaderView.moveTitle)
  private var effect: ModelEffect?
  /// The title's end: the row's, or before the button while it shows.
  private var titleToEdge: NSLayoutConstraint!
  private var titleToButton: NSLayoutConstraint!
  private var hasTabs = false
  private var isMenuOpen = false {
    didSet { if isMenuOpen != oldValue { updateButton() } }
  }
  private(set) var showsButton = false

  /// Whether the pointer is over the sidebar.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue { updateButton() } }
  }

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    let label = NSTextField.label(
      Self.title, font: Metrics.SpaceHeader.nameFont, color: .secondaryLabelColor, isElement: false)
    element.setAccessibilityValue(Self.title)
    element.addSubview(constrained: label)
    addSubview(constrained: element)
    addSubview(constrained: button)
    button.makeMenu = { [weak self] in self?.makeMenu() }
    button.setShown(false, animated: false)
    titleToEdge = element.trailingAnchor.constraint(
      lessThanOrEqualTo: trailingAnchor, constant: -Metrics.SpaceHeader.trailing)
    titleToButton = element.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -Self.gap)
    // A row not laid out yet, narrower than its margins, cuts them short.
    for end in [titleToEdge, titleToButton] { end?.priority = .init(999) }
    let middle = Metrics.SpaceHeader.height / 2
    NSLayoutConstraint.activate([
      element.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.SpaceHeader.leading),
      element.centerYAnchor.constraint(equalTo: topAnchor, constant: middle), titleToEdge,
      label.leadingAnchor.constraint(equalTo: element.leadingAnchor),
      label.trailingAnchor.constraint(equalTo: element.trailingAnchor),
      label.topAnchor.constraint(equalTo: element.topAnchor), label.bottomAnchor.constraint(equalTo: element.bottomAnchor),
      button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.SpaceHeader.moreTrailing),
      button.centerYAnchor.constraint(equalTo: element.centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// As tall as the Space header, with the room under it before the list.
  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: Metrics.SpaceHeader.height + Metrics.SpaceHeader.bottomGap)
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      effect = nil
    } else if effect == nil {
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  /// Shows what the model has now, rather than a turn after it changed.
  func showModel() { effect?.start() }

  private func followModel() {
    hasTabs = !model.tabs.isEmpty
    // Not while there's nothing to move.
    element.setAccessibilityCustomActions(
      hasTabs
        ? [
          NSAccessibilityCustomAction(name: Self.moveTitle) { [weak self] in
            // After the accessibility call returns: the menu runs its own loop.
            DispatchQueue.main.async { self?.openMenu() }
            return true
          }
        ] : nil)
    ModelEffect.untracked { [weak self] in self?.updateButton() }
  }

  /// The button fades with the pointer, and stays while its menu is open.
  private func updateButton() {
    let shows = hasTabs && (isSidebarHovered || isMenuOpen)
    guard shows != showsButton else { return }
    showsButton = shows
    button.setShown(shows, animated: window?.isVisible == true) { [self] isAnimated in
      titleToEdge.isActive = !shows
      titleToButton.isActive = shows
      if isAnimated { layoutSubtreeIfNeeded() }
    }
  }

  // MARK: The menu

  /// Every Space, in the switcher's order, each with its icon.
  static func menuItems(_ spaces: [any ClairSpace], move: @escaping (SpaceID) -> Void) -> [MenuBuilder.Entry] {
    spaces.map { space in
      let spaceID = space.spaceID
      return .action(SpacesLogic.label(of: space)) { move(spaceID) }
    }
  }

  /// The menu, or nil with no tab to move.
  private func makeMenu() -> NSMenu? {
    guard hasTabs, let actions else { return nil }
    let menu = MenuBuilder.menu(
      Self.menuItems(model.spaces.spaces) { [weak actions] in actions?.moveAllTabs(toSpace: $0) })
    menu.delegate = self
    return menu
  }

  private func openMenu() {
    guard let menu = makeMenu(), window != nil else { return }
    menu.update()
    button.popUp(menu, at: button.menuPlace(menu))
  }

  func menuWillOpen(_ menu: NSMenu) { isMenuOpen = true }
  func menuDidClose(_ menu: NSMenu) { isMenuOpen = false }

  override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }

  // MARK: The mouse

  /// The title is the header's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit.isDescendant(of: button) ? hit : self
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// It moves the window, as the rest of the sidebar's empty room does.
  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    } else {
      window?.performDrag(with: event)
    }
  }
}

/// "Move to…", looking as Clear does beside an incognito window's badge, which
/// opens a menu.
final class MoveAllTabsButton: FadingIconButton {
  /// The label, in the middle of the button and in its colour.
  private final class Content: NSView, TintedGlyph {
    let label: NSTextField

    var tint: NSColor {
      get { label.textColor ?? .labelColor }
      set { label.textColor = newValue }
    }

    init(title: String) {
      label = NSTextField.label(
        title, font: .systemFont(ofSize: 11, weight: .semibold), color: MoveAllTabsButton.rest, isElement: false)
      super.init(frame: .zero)
      addSubview(constrained: label)
      NSLayoutConstraint.activate([
        label.centerXAnchor.constraint(equalTo: centerXAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
  }

  private static let rest = NSColor.primary(opacity: 0.4)
  private static let hovered = NSColor.primary(opacity: 0.8)

  init(title: String) {
    let content = Content(title: title)
    super.init(
      glyph: .view(content),
      size: NSSize(
        width: content.label.intrinsicContentSize.width.rounded(.up) + 2 * ClearButtonView.badgePadding,
        height: ClearButtonView.badgeHeight))
    foreground = Self.rest
    cornerRadius = ClearButtonView.badgeCornerRadius
    fadesHoverBackground = false
    help = title
    showsTooltip = false
    setAccessibilityIdentifier("clair.moveAllTabs")
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    updateColor()
  }

  override func pressChanged() { updateColor() }

  private func updateColor() {
    foreground = isPressed ? .primary(opacity: 1) : hover.isHovered ? Self.hovered : Self.rest
  }
}
