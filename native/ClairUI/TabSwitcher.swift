// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the switcher needs from its window.
@MainActor
protocol TabSwitcherHost: AnyObject {
  /// The browser window the switcher sits over.
  var switcherWindow: NSWindow { get }
  /// Whether the switcher may take keys now: the window is key, with no
  /// Clair dialog or sheet up.
  var switcherMayAct: Bool { get }
  /// The window's recent tabs of the profile it shows, most recent first.
  var recentTabIDs: [TabID] { get }
  /// The cards for `entries`.
  func switcherCards(for entries: [TabID]) -> [SwitcherCard]
  /// Asks for a preview of `tabID`'s page, `size` in points.
  func requestSwitcherPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void)
  /// Shows the tab chosen, as selecting its row or tile does.
  func showFromSwitcher(_ tabID: TabID)
  /// The switcher is about to open: what holds the window's keyboard, such
  /// as a folder's popover, goes.
  func switcherWillOpen()
}

/// Ctrl+Tab's switcher for one window: a local key monitor, a mouse monitor
/// while the panel shows, and the panel. The rules are `SwitcherState`'s;
/// this is the glue.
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
      host?.switcherWillOpen()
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
  /// The panel is as big as its cards, centred on the window and kept on its
  /// screen.
  private func render() {
    panelModel.selection = state.selection
    guard state.isPanelShown, let window = host?.switcherWindow else {
      hidePanel()
      return
    }
    let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
    let size = panel.content.panelSize()
    panel.setFrame(SwitcherLayout.panelFrame(size: size, window: window.frame, visible: visible), display: false)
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
  /// Control-click for a secondary click. No other mouse event.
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

  /// A click at `point` in the panel's window: chooses the card under it.
  /// Returns whether one was.
  @discardableResult
  func click(at point: CGPoint) -> Bool {
    guard state.isPanelShown, let index = panel.content.card(at: point) else { return false }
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
/// browser window, showing the cards. It never becomes key, so the window
/// keeps its keys.
final class TabSwitcherPanel: NSPanel {
  let content: TabSwitcherContentView

  init(model: TabSwitcherPanelModel) {
    content = TabSwitcherContentView(model: model)
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    animationBehavior = .none
    hidesOnDeactivate = false
    collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    contentView = content
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

/// The cards in one row, left to right, the selected one highlighted in the
/// accent colour, as in Arc (`tab-switcher` "Switcher panel", "Cards"), on
/// the panel's rounded background: a stack of the cards, each as big as its
/// preview and label, and the panel as big as the stack. It reads
/// `TabSwitcherPanelModel` as it updates its constraints, and stays in the
/// panel, so it keeps following it; the cards are kept from one update to the
/// next. Clicks are the switcher's mouse monitor's, not the cards'.
final class TabSwitcherContentView: ElementView {
  private let model: TabSwitcherPanelModel
  private let background = CALayer()
  private let stack = NSStackView()
  private(set) var cardViews: [TabSwitcherCardView] = []

  init(model: TabSwitcherPanelModel) {
    self.model = model
    super.init(.group, identifier: "clair.tabSwitcher")
    wantsLayer = true
    background.cornerRadius = SwitcherLayout.cornerRadius
    background.cornerCurve = .continuous
    background.borderWidth = 0.5
    layer?.addSublayer(background)
    stack.orientation = .horizontal
    // A horizontal stack aligned at the top doesn't hold its bottom inset,
    // so the panel's height is a constraint of its own.
    stack.alignment = .top
    stack.distribution = .fill
    stack.spacing = 0
    stack.edgeInsets = SwitcherLayout.cardInsets
    addSubview(constrained: stack)
    // The panel is the stack's width and Arc's height. The stack is centred
    // in it rather than pinned to both sides: the cards' widths are half
    // points, which a window on a 1x display rounds.
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: centerXAnchor),
      stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: SwitcherLayout.height),
    ])
    updateColors()
  }

  /// The panel's size for the model's cards: theirs and their insets, which
  /// the window takes.
  func panelSize() -> NSSize {
    layoutSubtreeIfNeeded()
    return fittingSize
  }

  /// The cards as the model has them, each kept from one update to the next,
  /// and each card's content: what the stack holds changes here, not in a
  /// layout pass.
  override func updateConstraints() {
    let cards = model.cards
    let selection = model.selection
    let previews = model.previews
    while cardViews.count < cards.count {
      let view = TabSwitcherCardView()
      stack.addArrangedSubview(view)
      cardViews.append(view)
    }
    while cardViews.count > cards.count {
      cardViews.removeLast().removeFromSuperview()
    }
    for (index, card) in cards.enumerated() {
      cardViews[index].show(card, previews: card.paneIDs.map { previews[$0] }, isSelected: index == selection)
    }
    super.updateConstraints()
  }

  /// The card at `point`, in the panel's window, or nil.
  func card(at point: CGPoint) -> Int? {
    layoutSubtreeIfNeeded()
    return cardViews.firstIndex { $0.frame.contains($0.superview?.convert(point, from: nil) ?? point) }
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

  /// The panel's shape is a layer in the view's bounds, which the window
  /// takes.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    background.frame = bounds
    CATransaction.commit()
    // A transparent window keeps the shadow of the shape it last had.
    window?.invalidateShadow()
  }
}

/// One card: its page's preview, or a split's two side by side, over its
/// favicons and title, highlighted while selected. VoiceOver reads it as one
/// button, selected or not, whose favicons aren't elements of their own.
///
/// While its page records, the recording dot lies over the preview's
/// top-leading corner, past its edges but inside the card, so nothing moves
/// for it; it's a sibling of the preview, which would clip it, and VoiceOver
/// reads it as the card's value.
///
/// The preview at the top, 12 pt in, over its shadow, and under it the
/// favicons and the title in a row from the preview's leading edge, halfway
/// between the preview and the card's bottom edge and cut short to the
/// preview's width, the title first; the card is as big as that. The favicons
/// are page icons, placed by constraints.
final class TabSwitcherCardView: ElementView {
  /// The title's font, bolder on the selected card, as in Arc: the label
  /// starts at the preview's edge, so the title stays where it starts.
  static let titleFont = NSFont.systemFont(ofSize: 14, weight: .medium)
  static let selectedTitleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
  /// The selected card's title, and the others', as Arc's: black, and black
  /// at 72 %, in Light Mode.
  static let selectedTitleColor = NSColor.textColor
  static let titleColor = NSColor.textColor.faded(by: 0.72)
  /// Between the favicons and the title.
  static let labelSpacing: CGFloat = 8
  /// The favicon in the middle of a page with no preview yet.
  static let placeholderIconSize: CGFloat = 24

  private let highlight = CALayer()
  /// The preview's shadow, a layer of its own under it: the preview clips
  /// its pages to its corners, and would clip its own shadow.
  private let previewShadow = CALayer()
  let preview = SwitcherPreviewView()
  private let border = BorderView()
  /// The favicons and the title.
  private let label = NSStackView()
  private(set) var icons: [PageIconView] = []
  let title = NSTextField.label(
    font: TabSwitcherCardView.titleFont, color: TabSwitcherCardView.titleColor, isElement: false, takesClicks: false)
  let recordingDot = RecordingDotView(style: .card)
  private(set) var isSelected = false

  init() {
    super.init(.button, identifier: "clair.tabSwitcherCard")
    wantsLayer = true
    highlight.cornerRadius = SwitcherLayout.highlightRadius
    highlight.cornerCurve = .continuous
    highlight.isHidden = true
    layer?.addSublayer(highlight)
    previewShadow.shadowColor = NSColor.black.cgColor
    previewShadow.shadowOpacity = SwitcherLayout.previewShadow.opacity
    previewShadow.shadowRadius = SwitcherLayout.previewShadow.radius
    previewShadow.shadowOffset = CGSize(width: 0, height: SwitcherLayout.previewShadow.y)
    layer?.addSublayer(previewShadow)
    label.orientation = .horizontal
    label.alignment = .centerY
    label.distribution = .fill
    label.spacing = Self.labelSpacing
    label.addArrangedSubview(title)
    label.hugsItsViewsAcross()
    label.holds(title)
    recordingDot.isHidden = true
    for view in [preview, border, label, recordingDot] as [NSView] { addSubview(constrained: view) }
    let inset = SwitcherLayout.highlightInset
    let room = SwitcherLayout.labelHeight
    NSLayoutConstraint.activate([
      preview.topAnchor.constraint(equalTo: topAnchor, constant: inset),
      preview.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
      preview.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
      preview.widthAnchor.constraint(equalToConstant: SwitcherLayout.previewSize.width),
      preview.heightAnchor.constraint(equalToConstant: SwitcherLayout.previewSize.height),
      border.leadingAnchor.constraint(equalTo: preview.leadingAnchor),
      border.trailingAnchor.constraint(equalTo: preview.trailingAnchor),
      border.topAnchor.constraint(equalTo: preview.topAnchor),
      border.bottomAnchor.constraint(equalTo: preview.bottomAnchor),
      label.leadingAnchor.constraint(equalTo: preview.leadingAnchor, constant: SwitcherLayout.labelInset),
      label.trailingAnchor.constraint(lessThanOrEqualTo: preview.trailingAnchor),
      label.centerYAnchor.constraint(equalTo: preview.bottomAnchor, constant: room / 2),
      bottomAnchor.constraint(equalTo: preview.bottomAnchor, constant: room),
      recordingDot.centerXAnchor.constraint(
        equalTo: preview.leadingAnchor, constant: SwitcherLayout.recordingDotInset),
      recordingDot.centerYAnchor.constraint(equalTo: preview.topAnchor, constant: SwitcherLayout.recordingDotInset),
    ])
    updateColors()
  }

  /// Shows `card`, with `previews`, one for each of its pages, nil for a page
  /// whose preview hasn't come.
  func show(_ card: SwitcherCard, previews: [NSImage?], isSelected: Bool) {
    setAccessibilityLabel(card.label)
    setAccessibilityValue(card.isRecording ? RecordingDotView.label(isShared: card.indicators.contains(.shared)) : nil)
    setAccessibilitySelected(isSelected)
    if recordingDot.isHidden == card.isRecording { recordingDot.isHidden = !card.isRecording }
    if isSelected != self.isSelected {
      self.isSelected = isSelected
      title.font = isSelected ? Self.selectedTitleFont : Self.titleFont
      updateColors()
    }
    let favicons = card.paneIDs.indices.map { card.favicons.indices.contains($0) ? card.favicons[$0] : nil }
    preview.show(previews, favicons: favicons)
    while icons.count < card.favicons.count {
      let icon = PageIconView()
      icon.faviconSize = SwitcherLayout.faviconSize
      icon.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        icon.widthAnchor.constraint(equalToConstant: SwitcherLayout.faviconSize),
        icon.heightAnchor.constraint(equalToConstant: SwitcherLayout.faviconSize),
      ])
      label.insertArrangedSubview(icon, at: icons.count)
      label.holds(icon)
      icons.append(icon)
    }
    while icons.count > card.favicons.count {
      icons.removeLast().removeFromSuperview()
    }
    for (icon, favicon) in zip(icons, card.favicons) {
      icon.icon = Self.icon(favicon, size: SwitcherLayout.faviconSize)
    }
    if title.stringValue != card.title { title.stringValue = card.title }
    title.isHidden = card.title.isEmpty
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
    title.textColor = isSelected ? Self.selectedTitleColor : Self.titleColor
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      highlight.backgroundColor = NSColor.accent(opacity: 0.18).cgColor
      highlight.isHidden = !isSelected
      CATransaction.commit()
    }
  }

  /// The highlight is a layer in the card's bounds, and the shadow one behind
  /// the preview.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    highlight.frame = bounds
    previewShadow.frame = preview.frame
    previewShadow.shadowPath = CGPath.continuousRoundedRect(
      previewShadow.bounds, cornerRadius: SwitcherLayout.previewRadius)
    CATransaction.commit()
  }

  /// What the card draws, for VoiceOver and the runtime tests: the preview,
  /// the recording dot, the favicons and the title's text, and the highlight
  /// while selected.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    var drawn = preview.frame
    if !recordingDot.isHidden { drawn = drawn.union(recordingDot.frame) }
    for icon in icons { drawn = drawn.union(convert(icon.frame, from: label)) }
    if !title.isHidden {
      drawn = drawn.union(convert(title.alignmentRect(forFrame: title.frame), from: label))
    }
    if isSelected { drawn = drawn.union(bounds) }
    return window.convertToScreen(convert(drawn, to: nil))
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
///
/// The pages are a row centred on the preview, which it may overflow, each
/// as wide as `pageFrames`' rule makes it for the previews' shapes: a rule
/// no container has, so `layout()` sets the widths' constants from it before
/// the pages are laid out, as a grid's count is.
final class SwitcherPreviewView: NSView {
  /// Between a split's two pages.
  static let gap: CGFloat = 1

  /// The pages shown: one, or a split's two.
  private(set) var pages: [Page] = []
  /// Two pages, the second hidden for a single page, each made once.
  private let slots: [Page]
  private let widths: [NSLayoutConstraint]
  private let between: NSLayoutConstraint

  override init(frame: NSRect) {
    let row = NSLayoutGuide()
    let slots = [Page(), Page()]
    self.slots = slots
    widths = slots.map { $0.widthAnchor.constraint(equalToConstant: 0) }
    between = slots[1].leadingAnchor.constraint(equalTo: slots[0].trailingAnchor)
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.cornerRadius = SwitcherLayout.previewRadius
    layer?.cornerCurve = .continuous
    addLayoutGuide(row)
    for page in slots {
      addSubview(constrained: page)
      NSLayoutConstraint.activate([
        page.topAnchor.constraint(equalTo: topAnchor), page.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
    NSLayoutConstraint.activate(
      widths + [
        row.centerXAnchor.constraint(equalTo: centerXAnchor),
        slots[0].leadingAnchor.constraint(equalTo: row.leadingAnchor), between,
        slots[1].trailingAnchor.constraint(equalTo: row.trailingAnchor),
      ])
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The pages' previews, nil where none has come, and their favicons.
  func show(_ previews: [NSImage?], favicons: [NSImage?]) {
    pages = Array(slots.prefix(max(1, min(previews.count, slots.count))))
    for (index, page) in slots.enumerated() {
      page.isHidden = index >= pages.count
      guard index < pages.count else { continue }
      page.show(
        previews.indices.contains(index) ? previews[index] : nil,
        favicon: favicons.indices.contains(index) ? favicons[index] : nil)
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

  /// The pages' widths for the previews they show, and the gap between two,
  /// before the pages are laid out.
  override func layout() {
    let frames = Self.pageFrames(aspects: pages.map(\.aspect), in: bounds)
    for (index, width) in widths.enumerated() {
      let wanted = frames.indices.contains(index) ? frames[index].width : 0
      if width.constant != wanted { width.constant = wanted }
    }
    let gap = pages.count > 1 ? Self.gap : 0
    if between.constant != gap { between.constant = gap }
    super.layout()
  }

  /// The pages' frames: the page that needs the most room first, each in turn
  /// is offered an even share of the room left, none if there's none; a page
  /// with a preview takes the width its preview has at the room's height if
  /// that's more. The row, `gap` apart, sits in the middle of `bounds`, which
  /// it can overflow. A split's two previews, each wider than half the card,
  /// so show their inner halves, and a page with no preview beside one that
  /// takes all the room gets none. `aspects` are the previews' widths over
  /// their heights, nil for a page with none.
  static func pageFrames(aspects: [CGFloat?], in bounds: CGRect) -> [CGRect] {
    guard !aspects.isEmpty else { return [] }
    let needs = aspects.map { aspect in aspect.map { bounds.height * $0 } ?? 0 }
    // A preview's page takes its room before a blank one's, whichever comes
    // first.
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
    /// The favicon while there's no preview: a layer scales it, which keeps
    /// its edges sharper than drawing it would.
    private let favicon = CALayer()
    /// The globe, for a page without a favicon.
    let icon = PageIconView()
    private(set) var preview: NSImage?
    private var shownFavicon: NSImage?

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
      // Placed by constraints over the page.
      addSubview(constrained: icon)
      NSLayoutConstraint.activate([
        icon.leadingAnchor.constraint(equalTo: leadingAnchor), icon.trailingAnchor.constraint(equalTo: trailingAnchor),
        icon.topAnchor.constraint(equalTo: topAnchor), icon.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
      updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Shows `preview`, or, while it's nil, `favicon` in the middle, or the
    /// globe without one.
    func show(_ preview: NSImage?, favicon: NSImage?) {
      if preview !== self.preview || favicon !== shownFavicon { needsLayout = true }
      self.preview = preview
      shownFavicon = favicon
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      image.contents = preview
      image.isHidden = preview == nil
      self.favicon.contents = favicon
      self.favicon.isHidden = preview != nil || favicon == nil
      CATransaction.commit()
      icon.isHidden = preview != nil || favicon != nil
      icon.icon = .globe(size: TabSwitcherCardView.placeholderIconSize * PageIconView.pinGlobeShare)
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

    /// The preview's width over its height, in its pixels, or nil without
    /// one.
    var aspect: CGFloat? {
      guard let preview else { return nil }
      if let pixels = preview.representations.first, pixels.pixelsWide > 0, pixels.pixelsHigh > 0 {
        return CGFloat(pixels.pixelsWide) / CGFloat(pixels.pixelsHigh)
      }
      return preview.size.height > 0 ? preview.size.width / preview.size.height : nil
    }

    /// The preview and the favicon are layers in the page's own bounds.
    override func layout() {
      super.layout()
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      // As wide as the page and from its top, as tall as that makes it.
      let height = aspect.map { max(bounds.height, bounds.width / $0) } ?? bounds.height
      image.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
      let size = TabSwitcherCardView.placeholderIconSize
      favicon.frame = backingAlignedRect(
        CGRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size),
        options: .alignAllEdgesNearest)
      CATransaction.commit()
    }
  }
}
