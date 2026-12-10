// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's URL field, as in Arc (migrate-sidebar-to-appkit D20): the
/// host or full URL, or a magnifier and the placeholder on a new tab page;
/// the not-secure mark; the permission indicators; and, while the pointer is
/// over the key window's sidebar, copy and site-controls buttons at its
/// trailing end, which fade in. A click on the text opens the command bar on
/// the current URL. Arc's flat fill darkens under the pointer (design D18).
///
/// One row (adopt-idiomatic-appkit-window D6) whose text takes the room the
/// rest leave and truncates; it reads the model in `updateConstraints()`
/// and `layout()` (D9), and the buttons' fade, an animation, is an effect of
/// the model and the sidebar's hover.
final class URLFieldView: NSView {
  static let height: CGFloat = 36
  static let cornerRadius: CGFloat = 10
  /// Arc's URL-field buttons: 28 pt, side by side.
  static let buttonSize = Metrics.IconButton.small
  static let buttonCornerRadius: CGFloat = 7
  /// Point sizes that draw the glyphs as large as Arc's, as measured: the
  /// link 14.5 pt across and the square 16 pt. The square draws smaller than
  /// the link at the same size, and heavier at the same weight.
  static let linkGlyphSize: CGFloat = 14
  static let siteControlsGlyphSize: CGFloat = 18
  /// The text's leading room, and what's left of it after the not-secure
  /// mark.
  static let textLeading: CGFloat = 12
  static let notSecureGap: CGFloat = 5
  /// The trailing room, with the buttons or an indicator and without.
  static let trailingWithButtons: CGFloat = 5
  static let trailing: CGFloat = 12
  /// An indicator's button.
  static let indicatorWidth: CGFloat = 22
  /// The magnifier's box and its room each side.
  static let magnifierSize: CGFloat = 24
  static let magnifierLeading: CGFloat = 6
  static let magnifierTrailing: CGFloat = 3

  /// The permission indicators, in the order they show, with their symbols
  /// and tooltips. The page toolbar shows them too.
  static let indicatorSymbols: [(TabIndicators, String, String)] = [
    (
      .camera, "video.fill",
      String(
        localized: "Camera", bundle: #bundle,
        comment: "Tooltip of the red camera icon in the URL field while the page uses the camera.")
    ),
    (
      .microphone, "mic.fill",
      String(
        localized: "Microphone", bundle: #bundle,
        comment: "Tooltip of the red microphone icon in the URL field while the page uses the microphone.")
    ),
    (
      .location, "location.fill",
      String(
        localized: "Location", bundle: #bundle,
        comment: "Tooltip of the red location icon in the URL field while the page uses the user's location.")
    ),
    (
      .screenCapture, "rectangle.inset.filled.on.rectangle",
      String(
        localized: "Screen sharing", bundle: #bundle,
        comment: "Tooltip of the red screen icon in the URL field while the page records or shares the screen.")
    ),
  ]

  static let copyURL = String(
    localized: "Copy URL", bundle: #bundle,
    comment: "Tooltip of the link button at the end of the URL field, and item in its menu. Copies the page's address.")
  static let notSecure = String(
    localized: "Site is not secure", bundle: #bundle,
    comment: "Tooltip of the red crossed-out lock at the start of the URL field, on a page without HTTPS.")

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?

  /// Whether the pointer is over the sidebar, which shows the buttons while
  /// the window is key.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue { buttonsEffect?.start() } }
  }

  private let fill = FadingFillView(cornerRadius: URLFieldView.cornerRadius)
  private let row = NSStackView()
  private let notSecureMark = NotSecureMark(text: URLFieldView.notSecure)
  private let magnifier = MagnifierElement()
  private let text = TextElement(.button, identifier: "clair.urlField")
  private let label = NSTextField.label(font: .systemFont(ofSize: 13), isElement: false)
  private var labelLeading: NSLayoutConstraint!
  private var indicators: [(TabIndicators, IconButton)] = []
  private let copy = IconButton(
    glyph: .symbol("link", size: URLFieldView.linkGlyphSize, weight: .medium),
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  private let siteControls = IconButton(
    glyph: .symbol("slider.horizontal.2.square", size: URLFieldView.siteControlsGlyphSize, weight: .regular),
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  /// Where the Site Control Center hangs, below the field, where the
  /// site-controls button shows on hover; it holds the popover in the
  /// accessibility tree, after the buttons, where XCUITest finds it. It
  /// shows the popover only when this button opened it, and closes it when
  /// the field goes away: nothing hands it to the toolbar
  /// (migrate-window-to-appkit D12).
  private let anchor: PopoverAnchorView
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  /// Fades the buttons in and out as the sidebar's hover, the window's key
  /// state and the page change.
  private var buttonsEffect: ModelEffect?

  /// What the field last showed.
  private var display: String?
  /// Whether the buttons show, as they last faded.
  private var showsCopy = false
  private var showsSiteControls = false
  /// Whether a press that began on the text may still open the command bar.
  private var isTracking = false
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    anchor = PopoverAnchorView(
      edge: .maxY,
      wants: { [weak model] in model.map { $0.isSiteControlCenterOpen && $0.siteControlCenterPlace == .sidebar } ?? false },
      content: { [model, weak actions] in
        SiteControlCenterViewController(model: model, actions: actions) { [weak model] in
          model?.isSiteControlCenterOpen = false
        }
      },
      closed: { [weak model] in model?.isSiteControlCenterOpen = false })
    super.init(frame: .zero)
    wantsLayer = true
    text.onAccessibilityPress = { [weak actions] in actions?.editURL() }
    text.addSubview(label)
    copy.help = Self.copyURL
    copy.shortcut = ["⇧", "⌘", "C"]
    copy.cornerRadius = Self.buttonCornerRadius
    copy.onClick = { [weak actions] in actions?.copyURL() }
    copy.setAccessibilityIdentifier("clair.copyURL")
    siteControls.help = String(
      localized: "Site Control Center", bundle: #bundle,
      comment: "Tooltip of the button at the end of the URL field that opens the site's permissions.")
    siteControls.cornerRadius = Self.buttonCornerRadius
    siteControls.onClick = { [weak self] in
      guard let self else { return }
      self.model.usedSidebarControls = true
      self.model.siteControlCenterPlace = .sidebar
      self.model.isSiteControlCenterOpen = true
    }
    siteControls.setAccessibilityIdentifier("clair.siteControls")
    for button in [copy, siteControls] {
      button.alphaValue = 0
      button.isHidden = true
    }
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 0
    row.detachesHiddenViews = true
    // The text takes the room the rest leave, and is cut short first.
    text.setContentHuggingPriority(.init(1), for: .horizontal)
    text.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    // In the order VoiceOver reads them.
    for view in [notSecureMark, magnifier, text, copy, siteControls] { row.addArrangedSubview(view) }
    addSubview(constrained: fill)
    addSubview(constrained: row)
    addSubview(constrained: anchor)
    labelLeading = label.leadingAnchor.constraint(equalTo: text.leadingAnchor, constant: Self.textLeading)
    // Every indicator and both buttons in the narrowest sidebar make the row
    // longer than the field: its end gives way, past the field's edge, before
    // the controls or the sidebar's chosen width, which it would otherwise
    // widen (adopt-idiomatic-appkit-window D3).
    let rowEnd = row.trailingAnchor.constraint(equalTo: trailingAnchor)
    rowEnd.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor), rowEnd,
      row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
      // The text and the magnifier's room are the field's height, which the
      // command bar opens from.
      text.heightAnchor.constraint(equalTo: heightAnchor), magnifier.heightAnchor.constraint(equalTo: heightAnchor),
      labelLeading, label.trailingAnchor.constraint(lessThanOrEqualTo: text.trailingAnchor),
      label.centerYAnchor.constraint(equalTo: text.centerYAnchor),
      // The anchor stays where the site-controls button shows on hover,
      // whether or not it shows now.
      anchor.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.trailingWithButtons),
      anchor.centerYAnchor.constraint(equalTo: centerYAnchor),
      anchor.widthAnchor.constraint(equalToConstant: Self.buttonSize),
      anchor.heightAnchor.constraint(equalToConstant: Self.buttonSize),
    ])
    fill.show(SidebarFill.fieldColor(hovered: false), animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    if window == nil {
      buttonsEffect = nil
    } else if buttonsEffect == nil {
      buttonsEffect = ModelEffect { [weak self] in self?.followButtons() }
    }
  }

  // MARK: The model

  /// Shows the page's address, its marks and its indicators.
  override func updateConstraints() {
    let tab = model.activeTab
    let display = model.urlFieldText
    self.display = display
    let showsNotSecure = URLDisplay.showsNotSecure(for: tab)
    notSecureMark.isHidden = !showsNotSecure
    magnifier.isHidden = display != nil
    label.stringValue = display ?? URLDisplay.placeholder
    label.textColor = display == nil ? .secondaryLabelColor : .primary(opacity: 0.85)
    text.setAccessibilityLabel(display ?? URLDisplay.placeholder)
    showIndicators(tab?.indicators ?? [])
    // The text's room starts after the mark, or the magnifier's room, which
    // follows the mark.
    labelLeading.constant = display == nil ? 0 : (showsNotSecure ? Self.notSecureGap : Self.textLeading)
    // A tab with any indicator, also one the field doesn't draw, such as a
    // blocked permission, has the buttons' trailing room.
    let showsButtons = self.showsButtons || tab?.indicators.isEmpty == false
    let insets = NSEdgeInsets(
      top: 0, left: showsNotSecure ? Self.textLeading : 0, bottom: 0,
      right: showsButtons ? Self.trailingWithButtons : Self.trailing)
    if insets.left != row.edgeInsets.left || insets.right != row.edgeInsets.right { row.edgeInsets = insets }
    super.updateConstraints()
  }

  override func layout() {
    let isWindowKey = model.isWindowKey
    for button in [copy, siteControls] + indicators.map(\.1) { button.isWindowKey = isWindowKey }
    // A click while the popover is open only closes it: the transient
    // popover takes the press, and the button must not then open it again
    // (arc-site-control-center design D2).
    siteControls.ignoresClicks = model.isSiteControlCenterOpen
    super.layout()
  }

  /// Whether the buttons show, whichever of them applies: under the
  /// pointer in the key window, and while the Site Control Center hangs
  /// from the field.
  private var showsButtons: Bool {
    let siteControlCenterShown = model.isSiteControlCenterOpen && model.siteControlCenterPlace == .sidebar
    return (isSidebarHovered && model.isWindowKey) || siteControlCenterShown
  }

  /// Fades the buttons in or out as they come and go.
  private func followButtons() {
    let showsButtons = showsButtons
    let showsCopy = showsButtons && model.urlFieldText != nil
    let showsSiteControls = showsButtons && model.activeTab != nil
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      // The trailing room follows the hover too.
      self.needsUpdateConstraints = true
      if showsCopy != self.showsCopy {
        self.showsCopy = showsCopy
        self.fade(self.copy, in: showsCopy)
      }
      if showsSiteControls != self.showsSiteControls {
        self.showsSiteControls = showsSiteControls
        self.fade(self.siteControls, in: showsSiteControls)
      }
    }
  }

  /// Shows a button for each indicator the page has, keeping those it shows.
  private func showIndicators(_ shown: TabIndicators) {
    let kinds = Self.indicatorSymbols.map(\.0).filter { shown.contains($0) }
    guard kinds != indicators.map(\.0) else { return }
    for (_, button) in indicators { row.removeView(button) }
    indicators = Self.indicatorSymbols.filter { shown.contains($0.0) }.map { indicator, symbol, tooltip in
      let button = IconButton(
        glyph: .symbol(symbol, size: 11, weight: .regular),
        size: NSSize(width: Self.indicatorWidth, height: Self.buttonSize))
      button.hasHoverBackground = false
      button.foreground = .systemRed
      button.help = tooltip
      button.isWindowKey = model.isWindowKey
      button.onClick = { [weak self] in
        self?.model.usedSidebarControls = true
        self?.actions?.showSiteControls(indicator: indicator)
      }
      return (indicator, button)
    }
    // In order, after the text and before the buttons.
    for (_, button) in indicators {
      row.insertArrangedSubview(button, at: row.arrangedSubviews.firstIndex(of: copy) ?? row.arrangedSubviews.count)
    }
  }

  /// Fades a trailing button in or out with the sidebar's hover, over
  /// `IconButton.hoverFade`. Once it's out, it's hidden, which also takes it
  /// out of the row and of VoiceOver's way, unless it came back meanwhile.
  /// Out of sight, or under Reduce Motion, it shows or goes at once.
  private func fade(_ button: IconButton, in shows: Bool) {
    if shows { button.isHidden = false }
    guard window?.isVisible == true, !reducesMotion() else {
      button.alphaValue = shows ? 1 : 0
      button.isHidden = !shows
      return
    }
    WindowMotion.run({ context in
      context.duration = IconButton.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      button.animator().alphaValue = shows ? 1 : 0
    }) { [weak self, weak button] in
      guard let self, let button, !shows else { return }
      if !(button === self.copy ? self.showsCopy : self.showsSiteControls) { button.isHidden = true }
    }
  }

  private func hoverChanged() {
    fill.show(SidebarFill.fieldColor(hovered: hover.isHovered), animated: true)
  }

  // MARK: The controls' frames

  /// The controls' frames, in the field's coordinates: where the Site
  /// Control Center hangs, and each indicator's.
  func controlFrames() -> [AnchorControl: CGRect] {
    var frames: [AnchorControl: CGRect] = [.siteControls: anchor.frame]
    for (indicator, button) in indicators where !button.isHidden {
      frames[.indicator(indicator.rawValue)] = button.convert(button.bounds, to: self)
    }
    return frames
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  /// The field hides for the New Space form, and while the toolbar holds the
  /// controls. The Site Control Center's anchor closes it then.
  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  // MARK: The mouse

  /// The text, and the magnifier on a new tab page, open the command bar.
  private func opensCommandBar(_ event: NSEvent) -> Bool {
    let point = convert(event.locationInWindow, from: nil)
    func contains(_ view: NSView) -> Bool { !view.isHidden && convert(view.bounds, from: view).contains(point) }
    return contains(text) || (display == nil && contains(magnifier))
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // The buttons take their own clicks; the rest of the field is one view,
    // for a press (`pressBeingHandled(at:)`): VoiceOver and the runtime suite
    // find the field's text.
    let hit = super.hitTest(point)
    guard let hit, !(hit is IconButton), pressBeingHandled(at: point) != nil else { return hit }
    return self
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      NSMenu.popUpContextMenu(contextMenu(), with: event, for: self)
      return
    }
    isTracking = opensCommandBar(event)
  }

  override func mouseUp(with event: NSEvent) {
    let clicked = isTracking && opensCommandBar(event)
    isTracking = false
    if clicked { actions?.editURL() }
  }

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

  /// Copy URL, and Show as Toolbar: the field shows only while the toolbar is
  /// off (add-page-toolbar D8).
  private func contextMenu() -> NSMenu {
    var entries: [MenuBuilder.Entry] = []
    if display != nil {
      entries += [.action(Self.copyURL) { [weak actions] in actions?.copyURL() }, .separator]
    }
    entries.append(
      .action(
        String(
          localized: "Show as Toolbar", bundle: #bundle,
          comment: "Item in the URL field's context menu. Moves the URL and buttons to a toolbar above the page.")
      ) { [weak actions] in actions?.setToolbarShown(true) })
    return MenuBuilder.menu(entries)
  }

  /// The text, which VoiceOver and XCUITest find under its middle, and a
  /// press finds, rather than the label it holds.
  private final class TextElement: ElementView {
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }
  }

  /// The magnifier on a new tab page, which VoiceOver reads as the symbol's
  /// image: its room, with the system's name for it, and the symbol in the
  /// middle of its box.
  private final class MagnifierElement: ElementView {
    private let symbol = NSImageView.symbol("magnifyingglass", size: 13, weight: .medium)

    init() {
      super.init(.image, identifier: "magnifyingglass")
      addSubview(constrained: symbol)
      NSLayoutConstraint.activate([
        widthAnchor.constraint(
          equalToConstant: URLFieldView.magnifierLeading + URLFieldView.magnifierSize + URLFieldView.magnifierTrailing),
        symbol.centerXAnchor.constraint(
          equalTo: leadingAnchor, constant: URLFieldView.magnifierLeading + URLFieldView.magnifierSize / 2),
        symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
      let name =
        NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?.accessibilityDescription ?? ""
      setAccessibilityLabel(name.prefix(1).localizedUppercase + name.dropFirst())
    }
  }
}
