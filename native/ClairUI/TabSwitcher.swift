// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the switcher needs from its window (add-tab-switcher-and-tabs-menu
/// D1, D2).
@MainActor
protocol TabSwitcherHost: AnyObject {
  /// The browser window the switcher sits over.
  var switcherWindow: NSWindow { get }
  /// Whether the switcher may take keys now: the window is key, with no
  /// Clair dialog or sheet up.
  var switcherMayAct: Bool { get }
  /// The window's recent tabs, most recent first.
  var recentTabIDs: [TabID] { get }
  /// The cards for `entries`.
  func switcherCards(for entries: [TabID]) -> [SwitcherCard]
  /// Asks for a preview of `tabID`'s page, `size` in points.
  func requestSwitcherPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void)
  /// Shows the tab chosen, as selecting its row or tile does.
  func showFromSwitcher(_ tabID: TabID)
}

/// Ctrl+Tab's switcher for one window: a local key monitor, a mouse monitor
/// while the panel shows, and the panel (add-tab-switcher-and-tabs-menu D2,
/// D3). The rules are `SwitcherState`'s; this is the glue.
@MainActor
final class TabSwitcher {
  private static let tabKey: UInt16 = 48
  private static let escapeKey: UInt16 = 53

  weak var host: (any TabSwitcherHost)?
  private(set) var state = SwitcherState()
  let panelModel = TabSwitcherPanelModel()
  private(set) lazy var panel = TabSwitcherPanel(model: panelModel)

  /// The clock and the wait for the panel's delay, injected by tests.
  var now: () -> ContinuousClock.Instant = { .now }
  var wait: (Duration) async -> Void = { duration in try? await Task.sleep(for: duration) }

  private var keyMonitor: Any?
  private var mouseMonitor: Any?
  private var delay: Task<Void, Never>?
  /// Counts the openings, for the previews each one asked for.
  private var opening = 0
  /// The keys whose key-down the switcher took, whose key-up it takes too.
  private var takenKeys: Set<UInt16> = []

  init(host: any TabSwitcherHost) {
    self.host = host
  }

  isolated deinit {
    stop()
  }

  /// Installs the key monitor.
  func start() {
    guard keyMonitor == nil else { return }
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
      let taken = MainActor.assumeIsolated { self?.handle(event) ?? false }
      return taken ? nil : event
    }
  }

  func stop() {
    cancel()
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
  }

  // MARK: Keys

  /// Whether the switcher takes `event`, which then goes no further: not to
  /// the page, a field or Chromium. Costs one flag test for any other key
  /// while the switcher is closed.
  @discardableResult
  func handle(_ event: NSEvent) -> Bool {
    switch event.type {
    case .flagsChanged:
      // Releasing Ctrl chooses the selected card. The page keeps hearing the
      // modifiers, so it never thinks Ctrl is still down.
      if state.isOpen, !event.modifierFlags.contains(.control) {
        commit()
      }
      return false
    case .keyUp:
      return takenKeys.remove(event.keyCode) != nil
    case .keyDown:
      break
    default:
      return false
    }
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if !state.isOpen {
      guard event.keyCode == Self.tabKey, flags.contains(.control),
        flags.isDisjoint(with: [.command, .option]), host?.switcherMayAct == true
      else { return false }
      take(event)
      open(forward: !flags.contains(.shift))
      return true
    }
    take(event)
    switch event.keyCode {
    case Self.tabKey:
      state.step(forward: !flags.contains(.shift))
      render()
    case Self.escapeKey:
      cancel()
    default:
      break
    }
    return true
  }

  /// The key's release is the switcher's too, unless the key was down
  /// before: a repeat's release belongs to whoever had its first press.
  private func take(_ event: NSEvent) {
    if !event.isARepeat {
      takenKeys.insert(event.keyCode)
    }
  }

  private func open(forward: Bool) {
    guard let host, state.open(recents: host.recentTabIDs, forward: forward, at: now()) else { return }
    let cards = host.switcherCards(for: state.entries)
    guard cards.count == state.entries.count else {
      // A recent tab the window can't draw: no switcher rather than a wrong
      // one.
      state.cancel()
      return
    }
    panelModel.cards = cards
    panelModel.previews = [:]
    opening += 1
    requestPreviews(for: cards, opening: opening)
    render()
    let wait = self.wait
    delay = Task { [weak self] in
      await wait(SwitcherState.panelDelay)
      guard !Task.isCancelled, let self else { return }
      self.state.update(at: self.now())
      self.render()
    }
  }

  /// A preview arriving after its opening ended is dropped, so it can't land
  /// in a later one.
  private func requestPreviews(for cards: [SwitcherCard], opening: Int) {
    for card in cards {
      let width = SwitcherLayout.previewSize.width / CGFloat(card.paneIDs.count)
      let size = NSSize(width: width, height: SwitcherLayout.previewSize.height)
      for paneID in card.paneIDs {
        host?.requestSwitcherPreview(of: paneID, size: size) { [weak self] image in
          guard let self, self.state.isOpen, self.opening == opening, let image else { return }
          // A preview arriving late replaces the placeholder in place.
          self.panelModel.previews[paneID] = image
        }
      }
    }
  }

  // MARK: Choosing and cancelling

  /// Releasing Ctrl: shows the selected tab, unless it's the shown one.
  func commit() {
    finish(state.commit())
  }

  /// A click on card `index` while the panel shows.
  func choose(card index: Int) {
    guard state.isPanelShown else { return }
    finish(state.commit(card: index))
  }

  /// Esc, the window resigning key, or the shown tab closing.
  func cancel() {
    guard state.isOpen else { return }
    state.cancel()
    finish(nil)
  }

  /// The shown tab, the first card, is gone: the switcher closes.
  func tabsDidChange(open: Set<TabID>) {
    if let shown = state.entries.first, !open.contains(shown) {
      cancel()
    }
  }

  private func finish(_ chosen: TabID?) {
    delay?.cancel()
    delay = nil
    render()
    if let chosen {
      host?.showFromSwitcher(chosen)
    }
  }

  // MARK: The panel

  /// Shows, updates or hides the panel as the state says, with no animation.
  private func render() {
    panelModel.selection = state.selection
    guard state.isPanelShown, let window = host?.switcherWindow else {
      hidePanel()
      return
    }
    let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
    panel.setFrame(
      SwitcherLayout.panelFrame(cards: panelModel.cards.count, window: window.frame, visible: visible), display: false)
    if panel.parent == nil {
      window.addChildWindow(panel, ordered: .above)
    }
    panel.orderFront(nil)
    startMouseMonitor()
  }

  private func hidePanel() {
    stopMouseMonitor()
    guard panel.parent != nil || panel.isVisible else { return }
    panel.parent?.removeChildWindow(panel)
    panel.orderOut(nil)
  }

  /// A click on a card, Ctrl held, chooses it before AppKit can take the
  /// Control-click for a secondary click (D2). No other mouse event.
  private func startMouseMonitor() {
    guard mouseMonitor == nil else { return }
    mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
      let taken = MainActor.assumeIsolated {
        guard let self, event.window === self.panel else { return false }
        return self.click(at: event.locationInWindow)
      }
      return taken ? nil : event
    }
  }

  private func stopMouseMonitor() {
    if let mouseMonitor {
      NSEvent.removeMonitor(mouseMonitor)
      self.mouseMonitor = nil
    }
  }

  /// A click at `point` in the panel, from its bottom left: chooses the card
  /// under it. Returns whether one was.
  @discardableResult
  func click(at point: CGPoint) -> Bool {
    let height = panel.frame.height
    let fromTop = CGPoint(x: point.x, y: height - point.y)
    guard state.isPanelShown, let index = SwitcherLayout.card(at: fromTop, cards: panelModel.cards.count) else {
      return false
    }
    choose(card: index)
    return true
  }
}

/// What the panel draws.
@MainActor
@Observable
final class TabSwitcherPanelModel {
  var cards: [SwitcherCard] = []
  var selection = 0
  /// Each page's preview, by its tab, as it arrives.
  var previews: [TabID: NSImage] = [:]
}

/// The switcher's panel: borderless and non-activating, a child of the
/// browser window, showing the cards (D3). It never becomes key, so the
/// window keeps its keys.
final class TabSwitcherPanel: NSPanel {
  init(model: TabSwitcherPanelModel) {
    super.init(
      contentRect: CGRect(origin: .zero, size: SwitcherLayout.panelSize(cards: 2)),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    animationBehavior = .none
    hidesOnDeactivate = false
    collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    contentView = TabSwitcherContentView(model: model)
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

/// The cards in one row, left to right, the selected one highlighted in the
/// accent colour, as in Arc (`tab-switcher` "Switcher panel", "Cards"), on
/// the panel's rounded background (migrate-window-to-appkit D15). It shows
/// `TabSwitcherPanelModel` as it changes, and stays in the panel, so it keeps
/// following it. Clicks are the switcher's mouse monitor's, not the cards'.
final class TabSwitcherContentView: ElementView {
  private let model: TabSwitcherPanelModel
  private let background = CALayer()
  private(set) var cardViews: [TabSwitcherCardView] = []
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  init(model: TabSwitcherPanelModel) {
    self.model = model
    super.init(.group, identifier: "clair.tabSwitcher")
    wantsLayer = true
    background.cornerRadius = SwitcherLayout.cornerRadius
    background.cornerCurve = .continuous
    background.borderWidth = 0.5
    layer?.addSublayer(background)
    updateColors()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  /// The cards as the model has them, each kept from one update to the next.
  func update() {
    let cards = model.cards
    let selection = model.selection
    let previews = model.previews
    while cardViews.count < cards.count {
      let view = TabSwitcherCardView()
      addSubview(view)
      cardViews.append(view)
    }
    while cardViews.count > cards.count {
      cardViews.removeLast().removeFromSuperview()
    }
    for (index, card) in cards.enumerated() {
      cardViews[index].show(card, previews: card.paneIDs.map { previews[$0] }, isSelected: index == selection)
    }
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      background.backgroundColor = SwitcherLayout.background.cgColor
      background.borderColor = NSColor.primary(opacity: 0.12).cgColor
      CATransaction.commit()
    }
  }

  /// The panel's shape in the view: its size, in the middle of the window,
  /// which is on whole points, as SwiftUI placed it in its hosting view, on
  /// the window's pixels.
  private(set) var contentFrame = CGRect.zero

  override func layout() {
    super.layout()
    // SwiftUI put each view on the window's nearest pixel from where it was
    // laid out, not from where the view around it was drawn
    // (migrate-sidebar-to-appkit D19): the cards and what's in them are laid
    // out from the panel's unrounded corner.
    let size = SwitcherLayout.panelSize(cards: cardViews.count)
    let origin = CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
    contentFrame = onPixels(CGRect(origin: origin, size: size))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    background.frame = contentFrame
    CATransaction.commit()
    for (index, view) in cardViews.enumerated() {
      view.place(at: SwitcherLayout.cardFrame(index).offsetBy(dx: origin.x, dy: origin.y))
    }
    // A transparent window keeps the shadow of the shape it last had.
    window?.invalidateShadow()
  }

  /// The panel's shape, not the window's room around it.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(contentFrame, to: nil))
  }
}

/// One card: its page's preview, or a split's two side by side, over its
/// favicons and title, highlighted while selected. VoiceOver reads it as one
/// button, selected or not, whose favicons aren't elements of their own.
final class TabSwitcherCardView: ElementView {
  /// The title's font: one weight for every card, so the selection doesn't
  /// shift the text; only its colour marks it.
  static let titleFont = NSFont.systemFont(ofSize: 14, weight: .medium)
  /// Between the favicons and the title.
  static let labelSpacing: CGFloat = 6
  /// The favicon in the middle of a page with no preview yet.
  static let placeholderIconSize: CGFloat = 24

  private let highlight = CALayer()
  let preview = SwitcherPreviewView()
  private let border = BorderView()
  private(set) var icons: [PageIconView] = []
  let title = TextLabel(font: TabSwitcherCardView.titleFont, color: .secondaryLabelColor)
  private(set) var isSelected = false

  init() {
    super.init(.button, identifier: "clair.tabSwitcherCard")
    wantsLayer = true
    highlight.cornerRadius = SwitcherLayout.highlightRadius
    highlight.cornerCurve = .continuous
    highlight.isHidden = true
    layer?.addSublayer(highlight)
    addSubview(preview)
    addSubview(border)
    title.setAccessibilityElement(false)
    addSubview(title)
    updateColors()
  }

  /// Shows `card`, with `previews`, one for each of its pages, nil for a page
  /// whose preview hasn't come.
  func show(_ card: SwitcherCard, previews: [NSImage?], isSelected: Bool) {
    setAccessibilityLabel(card.label)
    setAccessibilitySelected(isSelected)
    if isSelected != self.isSelected {
      self.isSelected = isSelected
      updateColors()
    }
    let favicons = card.paneIDs.indices.map { card.favicons.indices.contains($0) ? card.favicons[$0] : nil }
    preview.show(previews, favicons: favicons)
    while icons.count < card.favicons.count {
      let icon = PageIconView()
      icon.faviconSize = SwitcherLayout.faviconSize
      addSubview(icon)
      icons.append(icon)
    }
    while icons.count > card.favicons.count {
      icons.removeLast().removeFromSuperview()
    }
    for (icon, favicon) in zip(icons, card.favicons) {
      icon.icon = Self.icon(favicon, size: SwitcherLayout.faviconSize)
    }
    title.stringValue = card.title
    title.isHidden = card.title.isEmpty
    needsLayout = true
  }

  /// A favicon, or the globe that stands for a page without one, drawn at
  /// `size`.
  static func icon(_ favicon: NSImage?, size: CGFloat) -> PageIconView.Icon {
    favicon.map { .favicon($0) } ?? .globe(size: size * PageIconView.pinGlobeShare)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    title.textColor = isSelected ? .labelColor : .secondaryLabelColor
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      highlight.backgroundColor = NSColor.accent(opacity: 0.18).cgColor
      highlight.isHidden = !isSelected
      CATransaction.commit()
    }
  }

  /// Where the card was laid out, from its frame's corner: SwiftUI put what
  /// it holds on whole pixels from there.
  private var layoutOffset = CGPoint.zero

  /// Gives the card `frame` on the window's pixels, and lays it out from
  /// `frame`.
  func place(at frame: CGRect) {
    self.frame = superview?.onPixels(frame) ?? frame
    layoutOffset = CGPoint(x: frame.minX - self.frame.minX, y: frame.minY - self.frame.minY)
    needsLayout = true
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    highlight.frame = bounds
    CATransaction.commit()
    let inset = SwitcherLayout.highlightInset
    let size = SwitcherLayout.previewSize
    let offset = layoutOffset
    preview.place(at: CGRect(x: inset + offset.x, y: inset + offset.y, width: size.width, height: size.height))
    border.frame = preview.frame
    // The favicons and the title, 6 pt apart, in the middle of the room
    // under the preview, the title truncated to what's left. The title's own
    // width is unrounded, as SwiftUI laid it out.
    let room = CGRect(
      x: inset + offset.x, y: inset + size.height + offset.y, width: size.width,
      height: SwitcherLayout.highlightHeight - size.height - 2 * inset)
    let iconSizes = icons.map(Self.size(of:))
    let iconsWidth = iconSizes.map(\.width).reduce(0, +) + CGFloat(max(icons.count - 1, 0)) * Self.labelSpacing
    let spacing = icons.isEmpty || title.isHidden ? 0 : Self.labelSpacing
    let fullWidth = title.attributedStringValue.size().width
    let titleWidth = title.isHidden ? 0 : min(fullWidth, max(0, room.width - iconsWidth - spacing))
    let titleHeight = title.isHidden ? 0 : title.intrinsicContentSize.height
    let height = max(iconSizes.map(\.height).max() ?? 0, titleHeight)
    let top = room.minY + (room.height - height) / 2
    let start = room.minX + (room.width - iconsWidth - spacing - titleWidth) / 2
    titleBounds =
      title.isHidden
      ? nil
      : CGRect(x: start + iconsWidth + spacing, y: top + (height - titleHeight) / 2, width: titleWidth, height: titleHeight)
    var x = start
    for (icon, iconSize) in zip(icons, iconSizes) {
      icon.frame = onPixels(
        CGRect(x: x, y: top + (height - iconSize.height) / 2, width: iconSize.width, height: iconSize.height))
      x += iconSize.width + Self.labelSpacing
    }
    if !title.isHidden {
      let frame = onPixels(
        CGRect(
          x: start + iconsWidth + spacing, y: top + (height - titleHeight) / 2, width: titleWidth, height: titleHeight))
      // On its pixels, as wide as its whole text, or as the room it's cut
      // to, unrounded: a quarter point less can cut a letter more.
      title.frame = CGRect(
        origin: frame.origin,
        size: CGSize(
          width: titleWidth < fullWidth ? titleWidth : title.intrinsicContentSize.width, height: titleHeight))
    }
  }

  /// What the card draws, as SwiftUI gave it for the card's frame: the
  /// preview and the favicons where they're drawn, the title where it was
  /// laid out, before it's put on whole pixels, and the highlight while
  /// selected. (SwiftUI's reached past a split's card too, by its pages'
  /// previews before they were clipped.)
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    var drawn = preview.frame
    for icon in icons { drawn = drawn.union(icon.frame) }
    if let title = titleBounds { drawn = drawn.union(title) }
    if isSelected { drawn = drawn.union(bounds) }
    return window.convertToScreen(convert(drawn, to: nil))
  }

  /// The title's room in the label, as laid out.
  private var titleBounds: CGRect?

  /// An icon's size in the label: a favicon's, or the globe's own, as SwiftUI
  /// laid the symbol out at its size.
  private static func size(of icon: PageIconView) -> CGSize {
    switch icon.icon {
    case .globe: icon.contentSize
    case .favicon, .spinner, .incognito, nil:
      CGSize(width: SwitcherLayout.faviconSize, height: SwitcherLayout.faviconSize)
    }
  }

  /// The preview's 0.5 pt edge, over the pages.
  private final class BorderView: NSView {
    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      layer?.cornerRadius = SwitcherLayout.previewRadius
      layer?.cornerCurve = .continuous
      layer?.borderWidth = 0.5
      updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      updateColors()
    }

    private func updateColors() {
      effectiveAppearance.performAsCurrentDrawingAppearance {
        layer?.borderColor = NSColor.primary(opacity: 0.08).cgColor
      }
    }
  }
}

/// A card's preview: one page, or a split's two side by side, 1 pt apart,
/// clipped to the preview's rounded corners. A page shows from its top,
/// filling its width; one with no preview yet shows its favicon in the
/// middle.
final class SwitcherPreviewView: NSView {
  /// Between a split's two pages.
  static let gap: CGFloat = 1

  private(set) var pages: [Page] = []

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.cornerRadius = SwitcherLayout.previewRadius
    layer?.cornerCurve = .continuous
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The pages' previews, nil where none has come, and their favicons.
  func show(_ previews: [NSImage?], favicons: [NSImage?]) {
    while pages.count < previews.count {
      let page = Page()
      addSubview(page)
      pages.append(page)
    }
    while pages.count > previews.count {
      pages.removeLast().removeFromSuperview()
    }
    for (index, page) in pages.enumerated() {
      page.show(previews[index], favicon: favicons.indices.contains(index) ? favicons[index] : nil)
    }
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
    }
  }

  /// Where the preview was laid out, from its frame's corner.
  private var layoutOffset = CGPoint.zero

  /// Gives the preview `frame` on the window's pixels, and lays its pages out
  /// from `frame`, as SwiftUI did.
  func place(at frame: CGRect) {
    self.frame = superview?.onPixels(frame) ?? frame
    layoutOffset = CGPoint(x: frame.minX - self.frame.minX, y: frame.minY - self.frame.minY)
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let laidOut = CGRect(origin: layoutOffset, size: bounds.size)
    for (page, frame) in zip(pages, Self.pageFrames(aspects: pages.map(\.aspect), in: laidOut)) {
      page.frame = onPixels(frame)
    }
  }

  /// The pages' frames, as SwiftUI's row laid them out: the page that needs
  /// the most room first, each in turn is offered an even share of the room
  /// left, none if there's none; a page with a preview takes the width its
  /// preview has at the room's height if that's more. The row, `gap` apart,
  /// sits in the middle of `bounds`, which it can overflow. A split's two
  /// previews, each wider than half the card, so show their inner halves, and
  /// a page with no preview beside one that takes all the room gets none, as
  /// on `main`. `aspects` are the previews' widths over their heights, nil
  /// for a page with none.
  static func pageFrames(aspects: [CGFloat?], in bounds: CGRect) -> [CGRect] {
    guard !aspects.isEmpty else { return [] }
    let needs = aspects.map { aspect in aspect.map { bounds.height * $0 } ?? 0 }
    // Measured with SwiftUI: a preview's page took its room before a blank
    // one's, whichever came first.
    let order = needs.indices.sorted { needs[$0] > needs[$1] || (needs[$0] == needs[$1] && $0 < $1) }
    var room = bounds.width - CGFloat(aspects.count - 1) * gap
    var widths = [CGFloat](repeating: 0, count: aspects.count)
    for (done, index) in order.enumerated() {
      let offered = max(0, room / CGFloat(aspects.count - done))
      widths[index] = max(offered, needs[index])
      room -= widths[index]
    }
    var x = bounds.minX + (bounds.width - widths.reduce(0, +) - CGFloat(aspects.count - 1) * gap) / 2
    return widths.map { width in
      defer { x += width + gap }
      return CGRect(x: x, y: bounds.minY, width: width, height: bounds.height)
    }
  }

  /// One page: its preview, or a blank page with the favicon.
  final class Page: NSView {
    private let image = CALayer()
    /// The favicon while there's no preview: a layer scales it as SwiftUI did,
    /// where drawing it smooths its edges differently
    /// (migrate-sidebar-to-appkit D20).
    private let favicon = CALayer()
    /// The globe, for a page without a favicon.
    let icon = PageIconView()
    private(set) var preview: NSImage?

    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      layer?.masksToBounds = true
      for shape in [image, favicon] {
        shape.contentsGravity = .resize
        shape.magnificationFilter = .linear
        shape.minificationFilter = .linear
        shape.isHidden = true
        layer?.addSublayer(shape)
      }
      icon.faviconSize = TabSwitcherCardView.placeholderIconSize
      addSubview(icon)
      updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Shows `preview`, or, while it's nil, `favicon` in the middle, or the
    /// globe without one.
    func show(_ preview: NSImage?, favicon: NSImage?) {
      self.preview = preview
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      image.contents = preview
      image.isHidden = preview == nil
      self.favicon.contents = favicon
      self.favicon.isHidden = preview != nil || favicon == nil
      CATransaction.commit()
      icon.isHidden = preview != nil || favicon != nil
      icon.icon = .globe(size: TabSwitcherCardView.placeholderIconSize * PageIconView.pinGlobeShare)
      needsLayout = true
    }

    /// Whether the favicon shows in the middle, for a page with no preview.
    var showsFavicon: Bool { !favicon.isHidden }

    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      updateColors()
    }

    private func updateColors() {
      effectiveAppearance.performAsCurrentDrawingAppearance {
        layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
      }
    }

    /// The preview's width over its height, in its pixels, as SwiftUI read
    /// it, or nil without one.
    var aspect: CGFloat? {
      guard let preview else { return nil }
      if let pixels = preview.representations.first, pixels.pixelsWide > 0, pixels.pixelsHigh > 0 {
        return CGFloat(pixels.pixelsWide) / CGFloat(pixels.pixelsHigh)
      }
      return preview.size.height > 0 ? preview.size.width / preview.size.height : nil
    }

    override func layout() {
      super.layout()
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      // As wide as the page and from its top, as tall as that makes it.
      let height = aspect.map { max(bounds.height, bounds.width / $0) } ?? bounds.height
      image.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
      let size = TabSwitcherCardView.placeholderIconSize
      favicon.frame = onPixels(
        CGRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size))
      CATransaction.commit()
      icon.frame = bounds
    }
  }
}

