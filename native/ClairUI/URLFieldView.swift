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
final class URLFieldView: NSView, NSPopoverDelegate {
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
  private weak var actions: (any SidebarActions)?

  /// Whether the pointer is over the sidebar, which shows the buttons while
  /// the window is key.
  var isSidebarHovered = false {
    didSet { if isSidebarHovered != oldValue { update() } }
  }
  /// The controls' frames changed, in the field's coordinates: the
  /// indicators' and where the Site Control Center hangs.
  var onControlFrames: ([AnchorControl: CGRect]) -> Void = { _ in }

  private let fill = FadingFillView(cornerRadius: URLFieldView.cornerRadius)
  private let notSecureMark = NotSecureMark()
  private let magnifier = MagnifierElement()
  private let text = ElementView(.button, identifier: "clair.urlField")
  private let label = TextLabel(font: .systemFont(ofSize: 13), color: .labelColor)
  private var indicators: [(TabIndicators, IconButtonView)] = []
  private let copy = IconButtonView(
    glyph: .symbol("link", size: URLFieldView.linkGlyphSize, weight: .medium),
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  private let siteControls = IconButtonView(
    glyph: .symbol("slider.horizontal.2.square", size: URLFieldView.siteControlsGlyphSize, weight: .regular),
    size: NSSize(width: URLFieldView.buttonSize, height: URLFieldView.buttonSize))
  /// Where the Site Control Center hangs; it holds the popover in the
  /// accessibility tree, after the buttons, as SwiftUI's popover was.
  private let anchor = PopoverAnchor()
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  private var popover: NSPopover?

  /// What the field last showed.
  private var display: String?
  private var showsNotSecure = false
  private var shownIndicators: TabIndicators = []
  /// Whether the tab has any indicator, also one the field doesn't draw,
  /// such as a blocked permission: the trailing room is the buttons' then.
  private var hasIndicators = false
  /// Whether the buttons show, whichever of them applies.
  private var showsButtons = false
  private var showsCopy = false
  private var showsSiteControls = false
  /// Whether a press that began on the text may still open the command bar.
  private var isTracking = false

  init(model: BrowserWindowModel, actions: (any SidebarActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    wantsLayer = true
    label.setAccessibilityElement(false)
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
      self.model.isSiteControlCenterOpen = true
    }
    siteControls.setAccessibilityIdentifier("clair.siteControls")
    for button in [copy, siteControls] {
      button.alphaValue = 0
      button.isHidden = true
    }
    // In the order VoiceOver reads them.
    for view in [fill, notSecureMark, magnifier, text, copy, siteControls, anchor] { addSubview(view) }
    fill.show(SidebarFill.fieldColor(hovered: false), animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    observation.viewDidMoveToWindow()
    if window == nil { closePopover(handingOver: false) }
  }

  // MARK: The model

  private func update() {
    let tab = model.activeTab
    let display = model.urlFieldText
    let isWindowKey = model.isWindowKey
    let siteControlCenterShown = model.isSiteControlCenterOpen && model.bubblesInSidebar
    let showsButtons = (isSidebarHovered && isWindowKey) || siteControlCenterShown
    self.display = display
    showsNotSecure = URLDisplay.showsNotSecure(for: tab)
    notSecureMark.isHidden = !showsNotSecure
    magnifier.isHidden = display != nil
    label.stringValue = display ?? URLDisplay.placeholder
    label.textColor = display == nil ? .secondaryLabelColor : .primary(opacity: 0.85)
    text.setAccessibilityLabel(display ?? URLDisplay.placeholder)
    showIndicators(tab?.indicators ?? [])
    hasIndicators = tab?.indicators.isEmpty == false
    self.showsButtons = showsButtons
    for button in [copy, siteControls] + indicators.map(\.1) { button.isWindowKey = isWindowKey }
    let showsCopy = showsButtons && display != nil
    let showsSiteControls = showsButtons && tab != nil
    if showsCopy != self.showsCopy {
      self.showsCopy = showsCopy
      fade(copy, in: showsCopy)
    }
    if showsSiteControls != self.showsSiteControls {
      self.showsSiteControls = showsSiteControls
      fade(siteControls, in: showsSiteControls)
    }
    // A click while the popover is open only closes it: the transient
    // popover takes the press, and the button must not then open it again
    // (arc-site-control-center design D2).
    siteControls.ignoresClicks = model.isSiteControlCenterOpen
    showPopover(siteControlCenterShown)
    needsLayout = true
  }

  /// Shows a button for each indicator the page has, keeping those it shows.
  private func showIndicators(_ shown: TabIndicators) {
    guard shown != shownIndicators else { return }
    shownIndicators = shown
    for (_, button) in indicators { button.removeFromSuperview() }
    indicators = Self.indicatorSymbols.filter { shown.contains($0.0) }.map { indicator, symbol, tooltip in
      let button = IconButtonView(
        glyph: .symbol(symbol, size: 11, weight: .regular),
        size: NSSize(width: Self.indicatorWidth, height: Self.buttonSize))
      button.hasHoverBackground = false
      button.foreground = .systemRed
      button.help = tooltip
      button.onClick = { [weak self] in
        self?.model.usedSidebarControls = true
        self?.actions?.showSiteControls(indicator: indicator)
      }
      addSubview(button, positioned: .below, relativeTo: copy)
      return (indicator, button)
    }
  }

  /// Fades a trailing button in or out with the sidebar's hover, as
  /// SwiftUI's opacity transition did. Once it's out, it's hidden, which also
  /// takes it out of VoiceOver's way, unless it came back meanwhile.
  private func fade(_ button: IconButtonView, in shows: Bool) {
    if shows { button.isHidden = false }
    guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      button.alphaValue = shows ? 1 : 0
      button.isHidden = !shows
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = IconButtonView.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      button.animator().alphaValue = shows ? 1 : 0
    } completionHandler: { [weak self, weak button] in
      MainActor.assumeIsolated {
        guard let self, let button, !shows else { return }
        if !(button === self.copy ? self.showsCopy : self.showsSiteControls) { button.isHidden = true }
      }
    }
  }

  private func hoverChanged() {
    fill.show(SidebarFill.fieldColor(hovered: hover.isHovered), animated: true)
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let width = bounds.width
    let height = Self.height
    fill.frame = bounds
    var x: CGFloat = 0
    if showsNotSecure {
      let size = notSecureMark.size
      x = Self.textLeading
      notSecureMark.frame = onPixels(CGRect(x: x, y: (height - size.height) / 2, width: size.width, height: size.height))
      x += size.width
    }
    if display == nil {
      // The element is the magnifier's room, as SwiftUI's was, and the
      // symbol is in the middle of its box.
      let room = CGRect(
        x: x, y: 0, width: Self.magnifierLeading + Self.magnifierSize + Self.magnifierTrailing, height: height)
      magnifier.frame = onPixels(room)
      let box = CGRect(
        x: x + Self.magnifierLeading, y: (height - Self.magnifierSize) / 2, width: Self.magnifierSize,
        height: Self.magnifierSize)
      magnifier.placeSymbol(in: onPixels(box).offsetBy(dx: -magnifier.frame.minX, dy: -magnifier.frame.minY))
      x = room.maxX
    }
    // From the trailing edge: the buttons, then the indicators.
    let buttonY = (height - Self.buttonSize) / 2
    var end = width - (showsButtons || hasIndicators ? Self.trailingWithButtons : Self.trailing)
    // The anchor stays where the site-controls button shows on hover,
    // whether or not it shows now.
    let anchor = CGRect(
      x: width - Self.trailingWithButtons - Self.buttonSize, y: buttonY, width: Self.buttonSize, height: Self.buttonSize)
    for (shows, button) in [(showsSiteControls, siteControls), (showsCopy, copy)] where shows {
      end -= Self.buttonSize
      button.frame = onPixels(CGRect(x: end, y: buttonY, width: Self.buttonSize, height: Self.buttonSize))
    }
    self.anchor.frame = onPixels(anchor)
    var frames: [AnchorControl: CGRect] = [.siteControls: self.anchor.frame]
    for (indicator, button) in indicators.reversed() {
      end -= Self.indicatorWidth
      button.frame = onPixels(CGRect(x: end, y: buttonY, width: Self.indicatorWidth, height: Self.buttonSize))
      frames[.indicator(indicator.rawValue)] = button.frame
    }
    // The text takes the room between, from its leading room on.
    let leading = display == nil ? 0 : (showsNotSecure ? Self.notSecureGap : Self.textLeading)
    text.frame = onPixels(CGRect(x: x, y: 0, width: max(0, end - x), height: height))
    let size = label.intrinsicContentSize
    label.frame = CGRect(
      x: pixel(x + leading) - text.frame.minX, y: pixel((height - size.height) / 2),
      width: max(0, min(size.width, end - x - leading)), height: size.height)
    onControlFrames(frames)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  /// The field hides for the New Space form, and while the toolbar holds the
  /// controls.
  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
    closePopover(handingOver: false)
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
    update()
  }

  // MARK: The mouse

  /// The text, and the magnifier on a new tab page, open the command bar.
  private func opensCommandBar(_ event: NSEvent) -> Bool {
    let point = convert(event.locationInWindow, from: nil)
    return text.frame.contains(point) || (display == nil && magnifier.frame.contains(point))
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // The buttons take their own clicks; the rest of the field is one view,
    // for a press (`pressBeingHandled(at:)`): VoiceOver and the runtime suite
    // find the field's text.
    let hit = super.hitTest(point)
    guard let hit, !(hit is IconButtonView), pressBeingHandled(at: point) != nil else { return hit }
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

  // MARK: The Site Control Center

  /// Shows the Site Control Center from where the site-controls button shows
  /// on hover, or closes it.
  private func showPopover(_ shows: Bool) {
    let shows = shows && window != nil && !isHiddenOrHasHiddenAncestor
    guard shows != (popover != nil) else { return }
    guard shows else {
      // The model closed it, or the toolbar's button takes it over.
      closePopover(handingOver: true)
      return
    }
    let popover = NSPopover()
    popover.behavior = .transient
    popover.delegate = self
    popover.contentViewController = SiteControlCenter.controller(model: model, actions: actions) { [weak model] in
      model?.isSiteControlCenterOpen = false
    }
    self.popover = popover
    // Once the field is laid out where it shows.
    layoutSubtreeIfNeeded()
    anchor.popover = popover
    popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
  }

  /// Closes the popover. Unless another presenter takes it over, the model
  /// learns it's closed, as SwiftUI's popover told it when its view went:
  /// left open, the flag would keep the site-controls buttons from taking
  /// clicks and a revealed sidebar from hiding.
  private func closePopover(handingOver: Bool) {
    guard let popover else { return }
    self.popover = nil
    anchor.popover = nil
    popover.close()
    if !handingOver { acknowledgeClosed() }
  }

  /// The person closed it: the window learns at once, so that no refresh of
  /// the field shows it again from the same request.
  func popoverDidClose(_ notification: Notification) {
    guard let closed = notification.object as? NSPopover, closed === popover else { return }
    popover = nil
    anchor.popover = nil
    if model.isSiteControlCenterOpen && model.bubblesInSidebar { model.isSiteControlCenterOpen = false }
  }

  /// After the field went away: clears the model's flag on the next turn of
  /// the run loop, outside the layout or teardown that closed the popover,
  /// unless the toolbar holds the Site Control Center by then, or the field,
  /// shown again meanwhile, has shown it again too. A hidden field or one
  /// out of its window shows nothing in between.
  private func acknowledgeClosed() {
    RunLoop.main.perform(inModes: [.common]) { [weak self, weak model] in
      MainActor.assumeIsolated {
        guard self?.popover == nil, let model, model.isSiteControlCenterOpen, model.bubblesInSidebar else { return }
        model.isSiteControlCenterOpen = false
      }
    }
  }

  /// The site-controls button's place, which the popover hangs from. While
  /// the popover shows, the view is an accessibility element, so that AppKit
  /// lists the popover in it, after the field's buttons, where SwiftUI's
  /// popover was; otherwise AppKit lists it at the sidebar's end.
  private final class PopoverAnchor: NSView {
    weak var popover: NSPopover? {
      didSet { NSAccessibility.post(element: self, notification: .layoutChanged) }
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func isAccessibilityElement() -> Bool { popover != nil }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityRoleDescription() -> String? { "" }
    override func isAccessibilityEnabled() -> Bool { true }
  }

  /// The magnifier on a new tab page, which VoiceOver reads as the symbol's
  /// image, as SwiftUI's: its room, with the system's name for it.
  private final class MagnifierElement: ElementView {
    private let symbol = SymbolView()

    init() {
      super.init(.image, identifier: "magnifyingglass")
      symbol.show("magnifyingglass", size: 13, weight: .medium)
      symbol.color = .secondaryLabelColor
      addSubview(symbol)
      let name = symbol.image?.accessibilityDescription ?? ""
      setAccessibilityLabel(name.prefix(1).localizedUppercase + name.dropFirst())
    }

    func placeSymbol(in box: CGRect) {
      symbol.place(in: box)
    }
  }

  /// The red crossed-out lock before the text, on a page without HTTPS, with
  /// its tooltip.
  private final class NotSecureMark: ElementView {
    private let symbol = SymbolView()
    private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] isOver in
      guard let self else { return }
      TooltipCenter.shared.pointer(isOver: isOver, self, tooltip: Tooltip(text: URLFieldView.notSecure))
    }

    init() {
      super.init(.image, identifier: "clair.notSecure")
      setAccessibilityLabel(URLFieldView.notSecure)
      symbol.show("lock.slash.fill", size: 11)
      symbol.color = .systemRed
      addSubview(symbol)
    }

    /// The symbol's box, as SwiftUI lays it out: its alignment rectangle's
    /// width.
    var size: CGSize {
      guard let image = symbol.image else { return .zero }
      return CGSize(width: image.alignmentRect.width, height: image.size.height)
    }

    /// Where the symbol is drawn: its alignment rectangle at the box's
    /// leading edge, as SwiftUI draws an image, which for this symbol is half
    /// a point in from the image's own edge.
    private var drawnFrame: CGRect {
      guard let image = symbol.image else { return .zero }
      return CGRect(
        x: pixel(bounds.minX - image.alignmentRect.minX), y: pixel((bounds.height - image.size.height) / 2),
        width: image.size.width, height: image.size.height)
    }

    override func layout() {
      super.layout()
      symbol.frame = drawnFrame
      hover.update()
    }

    override func setFrameSize(_ newSize: NSSize) {
      super.setFrameSize(newSize)
      needsLayout = true
    }

    /// The frame SwiftUI reported for this symbol, as measured: the image's
    /// box, 1 pt in at its top and bottom and half a point in at its trailing
    /// side. VoiceOver outlines it, and the probe hovers its middle.
    override func accessibilityFrame() -> NSRect {
      guard let window else { return .zero }
      let drawn = drawnFrame
      let reported = CGRect(x: drawn.minX, y: drawn.minY + 1, width: drawn.width - 0.5, height: drawn.height - 2)
      return window.convertToScreen(convert(reported, to: nil))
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

    /// It's hidden until a page isn't secure, and then needs its tracking
    /// area, which it had none of while hidden.
    override func viewDidUnhide() {
      super.viewDidUnhide()
      hover.update()
    }
  }
}
