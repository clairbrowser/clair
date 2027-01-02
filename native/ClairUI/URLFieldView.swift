// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's URL field, as in Arc: the host or full URL, or a magnifier
/// and the placeholder on a new tab page; the not-secure mark; the permission
/// indicators; and, while the pointer is over the key window's sidebar or the
/// sidebar is revealed, copy and site-controls buttons at its trailing end,
/// which fade in. A click on the text opens the command bar on the current
/// URL. Arc's flat fill darkens under the pointer.
///
/// One row whose text takes the room the rest leave, and fades out at its end
/// where it's longer; it reads the model in `updateConstraints()` and
/// `layout()`. The buttons' fade, and the text's slide as the magnifier comes
/// or goes, are effects of the model and the sidebar's hover.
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
  static let magnifierRoom = magnifierLeading + magnifierSize + magnifierTrailing
  /// How long a text cut short takes to fade out, and how far before the end
  /// of its room it's gone.
  static let fadeOutLength: CGFloat = 16
  static let fadeOutEnd: CGFloat = 2
  /// The text's slide as the magnifier comes or goes, and the magnifier's
  /// fade in and out.
  static let slide: CFTimeInterval = 0.11
  static let magnifierFadeIn: CFTimeInterval = 0.08
  static let magnifierFadeOut: CFTimeInterval = 0.055
  /// The slide's key on the text's and the magnifier's layers.
  static let slideKey = "slide"

  /// The permission indicators, in the order they show, with their symbols
  /// and tooltips: screen sharing alone, since a tab that uses the camera or
  /// the microphone, or is itself shared, shows the recording dot on its row instead, and location
  /// shows nowhere but in page info. The page toolbar and a split's pane
  /// headers show them too.
  static let indicatorSymbols: [(TabIndicators, String, String)] = [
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
  /// The magnifier's room in the row, and its drawing, apart from it, so that
  /// it can fade out once its room has gone.
  private let magnifier = MagnifierElement()
  private let magnifierGlyph = MagnifierGlyph()
  private var magnifierGlyphLeading: NSLayoutConstraint!
  private let text = TextElement(.button, identifier: "clair.urlField")
  private let label = NSTextField.label(font: .systemFont(ofSize: 13), isElement: false)
  private var labelLeading: NSLayoutConstraint!
  private var indicators: [(TabIndicators, IconButton)] = []
  private let copy = CopyURLButton(
    glyphSize: URLFieldView.linkGlyphSize,
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  private let siteControls = IconButton(
    glyph: .symbol("slider.horizontal.2.square", size: URLFieldView.siteControlsGlyphSize, weight: .regular),
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  /// Where the site-controls popover hangs, below the field, where the
  /// site-controls button shows on hover; it holds the popover in the
  /// accessibility tree, after the buttons, where XCUITest finds it. It
  /// shows the popover only when it's this button's, and closes it when
  /// the field goes away: nothing hands it to the toolbar.
  private let anchor: PopoverAnchorView
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  /// Fades the buttons in and out as the sidebar's hover, the window's key
  /// state and the page change.
  private var buttonsEffect: ModelEffect?
  /// Slides the text as the page's address gives way to the placeholder, or
  /// takes its place.
  private var slideEffect: ModelEffect?
  /// Where the text started when `slideEffect` last looked, and whether it was
  /// the placeholder.
  private var shownText: (isPlaceholder: Bool, start: CGFloat)?

  /// What the field last showed.
  private var display: String?
  /// Whether the buttons show, as they last faded.
  private var showsCopy = false
  private var showsSiteControls = false
  /// Whether a press that began on the text may still open the command bar.
  private var isTracking = false
  /// Whether letting go now would open the command bar: the fill and the text
  /// dim meanwhile, as a pinned extension's do.
  private(set) var isPressed = false {
    didSet {
      guard isPressed != oldValue else { return }
      for view in [fill, text, magnifierGlyph] { view.alphaValue = isPressed ? IconButton.pressedOpacity : 1 }
    }
  }
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    anchor = .siteControls(
      model: model, actions: { [weak actions] in actions },
      wants: { [weak model] in model.map(Self.presentsSiteControls) ?? false })
    super.init(frame: .zero)
    wantsLayer = true
    text.onAccessibilityPress = { [weak actions] in actions?.editURL() }
    text.addSubview(label)
    // Cut at the end of its room, where it has faded out, with no ellipsis.
    label.lineBreakMode = .byClipping
    label.cell?.truncatesLastVisibleLine = false
    siteControls.shrinksWhole = true
    copy.help = Self.copyURL
    copy.shortcut = ["⇧", "⌘", "C"]
    copy.cornerRadius = Self.buttonCornerRadius
    copy.onCopy = { [weak actions] in actions?.copyURL() }
    copy.setAccessibilityIdentifier("clair.copyURL")
    siteControls.help = String(
      localized: "Site Control Center", bundle: #bundle,
      comment: "Tooltip of the button at the end of the URL field that opens the site's permissions.")
    siteControls.cornerRadius = Self.buttonCornerRadius
    siteControls.onClick = { [weak self] in
      guard let self else { return }
      self.model.usedSidebarControls = true
      self.model.siteControlsClicked(at: .sidebar)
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
    addSubview(constrained: magnifierGlyph)
    addSubview(constrained: row)
    addSubview(constrained: anchor)
    magnifierGlyphLeading = magnifierGlyph.leadingAnchor.constraint(equalTo: leadingAnchor)
    labelLeading = label.leadingAnchor.constraint(equalTo: text.leadingAnchor, constant: Self.textLeading)
    // Every indicator and both buttons in the narrowest sidebar make the row
    // longer than the field: its end gives way, past the field's edge, before
    // the controls or the sidebar's chosen width, which it would otherwise
    // widen.
    let rowEnd = row.trailingAnchor.constraint(equalTo: trailingAnchor)
    rowEnd.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
      magnifierGlyphLeading, magnifierGlyph.topAnchor.constraint(equalTo: topAnchor),
      magnifierGlyph.bottomAnchor.constraint(equalTo: bottomAnchor),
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
      slideEffect = nil
      shownText = nil
    } else if buttonsEffect == nil {
      buttonsEffect = ModelEffect { [weak self] in self?.followButtons() }
      slideEffect = ModelEffect { [weak self] in self?.followText() }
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
    magnifierGlyph.shows = display == nil
    magnifierGlyphLeading.constant = markRoom(showsNotSecure)
    label.stringValue = display ?? URLDisplay.placeholder
    label.textColor = display == nil ? .secondaryLabelColor : .primary(opacity: 0.85)
    text.setAccessibilityLabel(display ?? URLDisplay.placeholder)
    // Whether it fits can change with no change of its frame.
    text.needsLayout = true
    showIndicators(tab?.indicators ?? [])
    // The text's room starts after the mark, or the magnifier's room, which
    // follows the mark.
    labelLeading.constant = display == nil ? 0 : (showsNotSecure ? Self.notSecureGap : Self.textLeading)
    // A tab with any indicator, also one the field doesn't draw, such as a
    // blocked permission, has the buttons' trailing room. Buttons fading out
    // keep it until they're gone, or they'd move as they fade.
    let showsButtons =
      self.showsButtons || !copy.isHidden || !siteControls.isHidden || tab?.indicators.isEmpty == false
    let insets = NSEdgeInsets(
      top: 0, left: showsNotSecure ? Self.textLeading : 0, bottom: 0,
      right: showsButtons ? Self.trailingWithButtons : Self.trailing)
    if insets.left != row.edgeInsets.left || insets.right != row.edgeInsets.right { row.edgeInsets = insets }
    super.updateConstraints()
  }

  /// The not-secure mark's room at the field's start, while it shows.
  private func markRoom(_ showsNotSecure: Bool) -> CGFloat {
    showsNotSecure ? Self.textLeading + notSecureMark.intrinsicContentSize.width : 0
  }

  /// Slides the text to its place from where the placeholder, or the address,
  /// started before it, with the magnifier, which fades in or out.
  private func followText() {
    let isPlaceholder = model.urlFieldText == nil
    let showsNotSecure = URLDisplay.showsNotSecure(for: model.activeTab)
    let start =
      markRoom(showsNotSecure)
      + (isPlaceholder ? Self.magnifierRoom : showsNotSecure ? Self.notSecureGap : Self.textLeading)
    let shown = shownText
    shownText = (isPlaceholder, start)
    guard let shown, shown.isPlaceholder != isPlaceholder, window?.isVisible == true, !reducesMotion() else { return }
    let distance = shown.start - start
    label.layer?.add(Self.slide(from: distance, to: 0), forKey: Self.slideKey)
    magnifierGlyph.slide(isPlaceholder ? distance : -distance, in: isPlaceholder)
  }

  /// A slide along the row, on top of where the layer is.
  fileprivate static func slide(from start: CGFloat, to end: CGFloat) -> CABasicAnimation {
    let slide = CABasicAnimation(keyPath: "transform.translation.x")
    slide.isAdditive = true
    slide.fromValue = start
    slide.toValue = end
    slide.duration = Self.slide
    slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
    return slide
  }

  override func layout() {
    let isWindowKey = model.isWindowKey
    for button in [copy, siteControls] + indicators.map(\.1) { button.isWindowKey = isWindowKey }
    // A click while the Site Control Center is open only closes it: the
    // transient popover takes the press, and the button must not then open it
    // again.
    siteControls.ignoresClicks = model.siteControlsPopover == .controlCenter
    siteControls.isOpen = Self.presentsSiteControls(model: model)
    super.layout()
  }

  /// Whether the sidebar is hidden and out over the page.
  private var isRevealed: Bool { model.sidebar.isHidden && model.sidebar.isRevealed }

  /// Whether the buttons show, whichever of them applies: under the
  /// pointer in the key window, for as long as a hidden sidebar is out, and
  /// while the site-controls popover hangs from the field.
  private var showsButtons: Bool {
    let presents = Self.presentsSiteControls(model: model)
    return (isSidebarHovered && model.isWindowKey) || isRevealed || presents
  }

  /// Whether the site-controls popover hangs from the field's button.
  private static func presentsSiteControls(model: BrowserWindowModel) -> Bool {
    model.siteControlsPopover != nil && model.siteControlsPopoverPlace == .sidebar
  }

  /// Fades the buttons in or out as they come and go.
  private func followButtons() {
    let showsButtons = showsButtons
    let showsCopy = showsButtons && model.urlFieldText != nil
    let showsSiteControls = showsButtons && model.activeTab != nil
    // A sidebar that comes out has them already.
    let animated = !(showsButtons && isRevealed)
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      // The trailing room follows the hover too.
      self.needsUpdateConstraints = true
      if showsCopy != self.showsCopy {
        self.showsCopy = showsCopy
        self.fade(self.copy, in: showsCopy, animated: animated)
      }
      if showsSiteControls != self.showsSiteControls {
        self.showsSiteControls = showsSiteControls
        self.fade(self.siteControls, in: showsSiteControls, animated: animated)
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
  private func fade(_ button: IconButton, in shows: Bool, animated: Bool) {
    if shows { button.isHidden = false }
    guard animated, window?.isVisible == true, !reducesMotion() else {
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
      if !(button === self.copy ? self.showsCopy : self.showsSiteControls) {
        button.isHidden = true
        // The trailing room goes with the last of them.
        self.needsUpdateConstraints = true
      }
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
    isPressed = isTracking
  }

  override func mouseDragged(with event: NSEvent) {
    isPressed = isTracking && opensCommandBar(event)
  }

  override func mouseUp(with event: NSEvent) {
    let clicked = isTracking && opensCommandBar(event)
    isTracking = false
    isPressed = false
    if clicked { actions?.editURL() }
  }

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

  /// Copy URL, and Show as Toolbar: the field shows only while the toolbar is
  /// off.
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
    private let fade = CAGradientLayer()

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

    /// A label longer than its room fades out at the end.
    override func layout() {
      super.layout()
      guard let label = subviews.first else { return }
      let start = label.alignmentRect(forFrame: label.frame).minX
      let ends = URLFieldView.fadeOut(textWidth: label.intrinsicContentSize.width, room: bounds.width - start)
      guard let ends else {
        layer?.mask = nil
        return
      }
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      // From before the text's room, which it slides in from.
      let before = URLFieldView.magnifierRoom
      fade.frame = CGRect(x: -before, y: 0, width: before + bounds.width, height: bounds.height)
      fade.startPoint = CGPoint(x: 0, y: 0.5)
      fade.endPoint = CGPoint(x: 1, y: 0.5)
      fade.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
      fade.locations = [ends.lowerBound, ends.upperBound].map {
        NSNumber(value: (before + start + $0) / fade.frame.width)
      }
      layer?.mask = fade
      CATransaction.commit()
    }
  }

  /// Where a text `textWidth` wide fades out in its `room`, from its start:
  /// nowhere when it fits.
  static func fadeOut(textWidth: CGFloat, room: CGFloat) -> ClosedRange<CGFloat>? {
    guard textWidth > room else { return nil }
    let end = max(0, room - fadeOutEnd)
    return max(0, end - fadeOutLength)...end
  }

  /// The magnifier on a new tab page, which VoiceOver reads as the symbol's
  /// image: its room, with the system's name for it. `MagnifierGlyph` draws it.
  private final class MagnifierElement: ElementView {
    init() {
      super.init(.image, identifier: "magnifyingglass")
      widthAnchor.constraint(equalToConstant: URLFieldView.magnifierRoom).isActive = true
      let name =
        NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?.accessibilityDescription ?? ""
      setAccessibilityLabel(name.prefix(1).localizedUppercase + name.dropFirst())
    }
  }

  /// The magnifier's drawing, in the middle of its box, cut at the start of its
  /// room as it slides.
  private final class MagnifierGlyph: NSView {
    private let symbol = NSImageView.symbol("magnifyingglass", size: 13, weight: .medium)

    var shows = true {
      didSet { symbol.alphaValue = shows ? 1 : 0 }
    }

    init() {
      super.init(frame: .zero)
      wantsLayer = true
      clipsToBounds = true
      addSubview(constrained: symbol)
      NSLayoutConstraint.activate([
        widthAnchor.constraint(equalToConstant: URLFieldView.magnifierRoom),
        symbol.centerXAnchor.constraint(
          equalTo: leadingAnchor, constant: URLFieldView.magnifierLeading + URLFieldView.magnifierSize / 2),
        symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// `MagnifierElement` is what VoiceOver reads.
    override func accessibilityChildren() -> [Any]? { [] }

    /// Comes in from `distance` away, or goes out to it.
    func slide(_ distance: CGFloat, in comes: Bool) {
      let slide = comes ? URLFieldView.slide(from: distance, to: 0) : URLFieldView.slide(from: 0, to: distance)
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = comes ? 0 : 1
      fade.toValue = comes ? 1 : 0
      fade.duration = comes ? URLFieldView.magnifierFadeIn : URLFieldView.magnifierFadeOut
      symbol.layer?.add(slide, forKey: URLFieldView.slideKey)
      symbol.layer?.add(fade, forKey: "fade")
    }
  }
}
