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
  /// The row of the tab the window shows, or nil while it shows none.
  var shownRow: TabID? { get }
  /// The cards for `entries`.
  func switcherCards(for entries: [TabID]) -> [SwitcherCard]
  /// Asks for a preview of `tabID`'s page, `size` in points.
  func requestSwitcherPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void)
  /// Shows the tab chosen, as selecting its row or tile does.
  func showFromSwitcher(_ tabID: TabID)
  /// Closes the tab, or both of a split's, as closing its row does: the pin
  /// of a pinned one stays.
  func closeFromSwitcher(_ tabID: TabID)
  /// The switcher is about to open: what holds the window's keyboard, such
  /// as a folder's popover, goes.
  func switcherWillOpen()
}

/// Ctrl+Tab's switcher for one window: a local key monitor, a mouse monitor
/// while the switcher is open, and the panel. The rules are `SwitcherState`'s;
/// this is the glue.
@MainActor
final class TabSwitcher {
  /// The keys the switcher knows by their key codes. ` is the key above Tab,
  /// which has another code on an ISO keyboard.
  private enum Key: UInt16 {
    case tab = 48
    case escape = 53
    case grave = 50
    case isoGrave = 10
    case leftArrow = 123
    case rightArrow = 124
    case returnKey = 36
    case enter = 76
  }

  /// What a key does while the switcher is open.
  private enum Action {
    case step(forward: Bool)
    case choose
    case close
    case cancel
  }

  weak var host: (any TabSwitcherHost)?
  private(set) var state = SwitcherState()
  let panelModel = TabSwitcherPanelModel()
  private(set) lazy var panel: TabSwitcherPanel = {
    let panel = TabSwitcherPanel(model: panelModel)
    panel.content.onPointerMove = { [weak self] in self?.pointerMoved(to: $0) }
    return panel
  }()

  /// The clock and the wait for the panel's delay, injected by tests.
  var now: () -> ContinuousClock.Instant = { .now }
  var wait: (Duration) async -> Void = { duration in try? await Task.sleep(for: duration) }
  /// The pointer's place on screen and the system's Reduce Motion, which
  /// tests set.
  var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private var keyMonitor: Any?
  private var mouseMonitor: Any?
  private var delay: Task<Void, Never>?
  /// Counts the openings, for the previews each one asked for.
  private var opening = 0
  /// The keys whose key-down the switcher took, whose key-up it takes too.
  private var takenKeys: Set<UInt16> = []
  /// Where the pointer rested as the panel appeared or its cards moved: it
  /// highlights a card only once it leaves that place.
  private var restingPointer: NSPoint?
  /// The tabs this opening closed. A page may take a while to go, or ask
  /// first, and its card is gone meanwhile.
  private var closing: Set<TabID> = []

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
      // macOS sends no release for a key let go while Cmd is down, as after
      // Cmd+W here: the next press's release isn't the switcher's.
      if !event.isARepeat { takenKeys.remove(event.keyCode) }
      guard event.keyCode == Key.tab.rawValue, flags.contains(.control),
        flags.isDisjoint(with: [.command, .option]), host?.switcherMayAct == true
      else { return false }
      take(event)
      host?.switcherWillOpen()
      open(forward: !flags.contains(.shift))
      return true
    }
    take(event)
    switch Self.action(of: event) {
    case .step(let forward):
      state.step(forward: forward)
      render()
    // A key held down chooses or closes one card, not one for each repeat.
    case .choose where !event.isARepeat:
      commit()
    case .close where !event.isARepeat:
      closeSelectedCard()
    case .cancel:
      cancel()
    case .choose, .close, nil:
      break
    }
    return true
  }

  /// What `event`, a key pressed while the switcher is open, does. W closes
  /// with Ctrl alone or with Cmd too, as Close Tab. It's the key that types W
  /// with Cmd, as for a menu's shortcut, so that a layout with no W has one.
  private static func action(of event: NSEvent) -> Action? {
    let shift = event.modifierFlags.contains(.shift)
    switch Key(rawValue: event.keyCode) {
    case .tab: return .step(forward: !shift)
    case .grave, .isoGrave: return .step(forward: shift)
    case .rightArrow: return .step(forward: true)
    case .leftArrow: return .step(forward: false)
    case .returnKey, .enter: return .choose
    case .escape: return .cancel
    case nil:
      let isClose =
        event.modifierFlags.isDisjoint(with: [.shift, .option])
        && event.characters(byApplyingModifiers: .command) == "w"
      return isClose ? .close : nil
    }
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
    closing = []
    requestPreviews(for: cards, opening: opening)
    startMouseMonitor()
    render()
    let wait = self.wait
    delay = Task { [weak self] in
      await wait(SwitcherState.panelDelay)
      guard !Task.isCancelled, let self else { return }
      self.state.update(at: self.now())
      self.render()
    }
  }

  /// Asks for the cards' previews, but those of the pages `known`. A preview
  /// arriving after its opening ended is dropped, so it can't land in a later
  /// one.
  private func requestPreviews(for cards: [SwitcherCard], known: Set<TabID> = [], opening: Int) {
    for card in cards {
      for (paneID, size) in zip(card.paneIDs, card.pageSizes) where !known.contains(paneID) {
        host?.requestSwitcherPreview(of: paneID, size: size) { [weak self] image in
          guard let self, self.state.isOpen, self.opening == opening, let image else { return }
          // A preview arriving late replaces the placeholder in place.
          self.panelModel.previews[paneID] = image
        }
      }
    }
  }

  // MARK: Choosing and cancelling

  /// Releasing Ctrl, or Return: shows the selected tab, unless it's the shown
  /// one.
  func commit() {
    finish(state.commit(shown: host?.shownRow))
  }

  /// A click on card `index` while the panel shows.
  func choose(card index: Int) {
    guard state.isPanelShown else { return }
    finish(state.commit(card: index, shown: host?.shownRow))
  }

  /// Esc, a click outside the panel, the window resigning key, as when a page
  /// asks before it closes, or the shown tab closing by itself.
  func cancel() {
    guard state.isOpen else { return }
    state.cancel()
    finish(nil)
  }

  /// The first card's tab, the shown one, is gone, and the switcher didn't
  /// close it: the switcher closes.
  func tabsDidChange(open: Set<TabID>) {
    if let shown = state.entries.first, !open.contains(shown), !closing.contains(shown) {
      cancel()
    }
  }

  /// Closes the highlighted card's tab. The cards are then the window's
  /// recent tabs as they are now, the next one filling the row.
  private func closeSelectedCard() {
    guard let host, panelModel.cards.indices.contains(state.selection) else { return }
    let old = panelModel.cards
    let closed = old[state.selection]
    closing.formUnion(closed.paneIDs)
    host.closeFromSwitcher(closed.id)
    // Closing the window's last tab may have closed the window.
    guard state.isOpen else { return }
    let before = state.entries
    state.replaceEntries(with: host.recentTabIDs.filter { !closing.contains($0) })
    let cards = host.switcherCards(for: state.entries)
    guard state.isOpen, cards.count == state.entries.count else {
      state.cancel()
      finish(nil)
      return
    }
    panelModel.cards = cards
    requestPreviews(for: cards, known: Set(old.flatMap(\.paneIDs)), opening: opening)
    // The cards moved under a pointer that didn't.
    restingPointer = pointerLocation()
    render()
    if state.isPanelShown, !reducesMotion() {
      panel.content.slide(from: SwitcherSlide.places(from: before, to: state.entries))
    }
  }

  private func finish(_ chosen: TabID?) {
    delay?.cancel()
    delay = nil
    stopMouseMonitor()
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
      restingPointer = pointerLocation()
      window.addChildWindow(panel, ordered: .above)
    }
    panel.orderFront(nil)
  }

  private func hidePanel() {
    guard panel.parent != nil || panel.isVisible else { return }
    panel.parent?.removeChildWindow(panel)
    panel.orderOut(nil)
  }

  // MARK: The pointer

  /// A click on a card, Ctrl held, chooses it before AppKit can take the
  /// Control-click for a secondary click.
  private func startMouseMonitor() {
    guard mouseMonitor == nil else { return }
    mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
      let taken = MainActor.assumeIsolated {
        self?.press(event.type, at: event.locationInWindow, in: event.window) ?? false
      }
      return taken ? nil : event
    }
  }

  /// A press while the switcher is open, at `point` in `window`: on a card, it
  /// chooses it; outside the panel, it closes the switcher and goes on to
  /// what it's on. Returns whether the switcher takes it.
  @discardableResult
  func press(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow?) -> Bool {
    guard window === panel else {
      cancel()
      return false
    }
    return type == .leftMouseDown && click(at: point)
  }

  /// The pointer moved in the panel, to `point` in its window: highlights the
  /// card under it, if there is one.
  func pointerMoved(to point: CGPoint) {
    guard state.isPanelShown, pointerLocation() != restingPointer else { return }
    restingPointer = nil
    guard let index = panel.content.card(at: point), index != state.selection else { return }
    state.point(at: index)
    panelModel.selection = state.selection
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
/// next. Clicks are the switcher's mouse monitor's, not the cards', and the
/// pointer's moves are the switcher's too.
final class TabSwitcherContentView: ElementView {
  private let model: TabSwitcherPanelModel
  private let background = CALayer()
  private let stack = NSStackView()
  private(set) var cardViews: [TabSwitcherCardView] = []
  /// Hears the pointer's moves over the panel, in its window's coordinates.
  var onPointerMove: ((CGPoint) -> Void)?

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
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: SwitcherLayout.height),
    ])
    updateColors()
    // The panel is never key, and the browser window is while it shows.
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  override func mouseMoved(with event: NSEvent) { onPointerMove?(event.locationInWindow) }
  override func mouseEntered(with event: NSEvent) { onPointerMove?(event.locationInWindow) }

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

  /// Slides what is on each card from `places` places to the right into its
  /// own. The panel's window cuts it off at the panel's edge.
  func slide(from places: [Int]) {
    layoutSubtreeIfNeeded()
    for (card, places) in zip(cardViews, places) where places > 0 {
      card.slideContent(from: CGFloat(places) * card.frame.width)
    }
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

/// One card: its page's preview over its favicon and title, or a split's two
/// thumbnails in a frame, each over its favicon, highlighted while selected.
/// VoiceOver reads it as one button, selected or not, whose favicons aren't
/// elements of their own.
///
/// While its page records, the recording dot lies over the preview's
/// top-leading corner, past its edges but inside the card, so nothing moves
/// for it; it's a sibling of the preview, which would clip it, and VoiceOver
/// reads it as the card's value.
///
/// The preview at the top, 12 pt in, over its shadow, and under it the
/// favicon and the title in a row from the preview's leading edge, halfway
/// between the preview and the card's bottom edge and cut short to the
/// preview's width, the title first; the card is as big as that. A split has
/// no such row: at its height, each favicon is centred under its thumbnail.
final class TabSwitcherCardView: ElementView {
  /// The title's font: one weight for every card, so the selection doesn't
  /// shift the text; only its color marks it.
  static let titleFont = NSFont.systemFont(ofSize: 14, weight: .medium)
  /// The selected card's title, and the others', as Arc's: black, and black
  /// at 72 %, in Light Mode.
  static let selectedTitleColor = NSColor.textColor
  static let titleColor = NSColor.textColor.faded(by: 0.72)
  /// Between the favicon and the title.
  static let labelSpacing: CGFloat = 8

  private let highlight = CALayer()
  /// The preview's shadow, a layer of its own under it: the preview clips
  /// its pages to its corners, and would clip its own shadow.
  private let previewShadow = CALayer()
  let preview = SwitcherPreviewView()
  private let border = BorderView()
  /// A single tab's favicon and title.
  private let label = NSStackView()
  private let tabIcon = PageIconView()
  /// A split's favicons, each under its thumbnail.
  private let paneIcons = [PageIconView(), PageIconView()]
  /// The favicons shown: one, or a split's two.
  var icons: [PageIconView] { label.isHidden ? paneIcons : [tabIcon] }
  let title = NSTextField.label(
    font: TabSwitcherCardView.titleFont, color: TabSwitcherCardView.titleColor, isElement: false, takesClicks: false)
  let recordingDot = RecordingDotView(style: .card)
  private(set) var isSelected = false
  /// Counts the slides, for a key of each one's own.
  private var slides = 0

  init() {
    super.init(.button, identifier: "clair.tabSwitcherCard")
    wantsLayer = true
    highlight.cornerRadius = SwitcherLayout.highlightRadius
    highlight.cornerCurve = .continuous
    highlight.isHidden = true
    layer?.addSublayer(highlight)
    previewShadow.shadowColor = NSColor.black.cgColor
    previewShadow.shadowRadius = SwitcherLayout.previewShadow.radius
    previewShadow.shadowOffset = CGSize(width: 0, height: SwitcherLayout.previewShadow.y)
    layer?.addSublayer(previewShadow)
    label.orientation = .horizontal
    label.alignment = .centerY
    label.distribution = .fill
    label.spacing = Self.labelSpacing
    label.addArrangedSubview(tabIcon)
    label.addArrangedSubview(title)
    label.hugsItsViewsAcross()
    label.holds(tabIcon)
    label.holds(title)
    recordingDot.isHidden = true
    for view in [preview, border, label] + paneIcons + [recordingDot] as [NSView] { addSubview(constrained: view) }
    for icon in [tabIcon] + paneIcons {
      icon.faviconSize = SwitcherLayout.faviconSize
      icon.adaptsFavicon = true
      icon.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        icon.widthAnchor.constraint(equalToConstant: SwitcherLayout.faviconSize),
        icon.heightAnchor.constraint(equalToConstant: SwitcherLayout.faviconSize),
      ])
    }
    for (icon, page) in zip(paneIcons, preview.slots) {
      icon.isHidden = true
      NSLayoutConstraint.activate([
        icon.centerXAnchor.constraint(equalTo: page.centerXAnchor),
        icon.centerYAnchor.constraint(equalTo: label.centerYAnchor),
      ])
    }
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
      updateColors()
    }
    let favicons = card.paneIDs.indices.map { card.favicons.indices.contains($0) ? card.favicons[$0] : nil }
    preview.show(previews, sizes: card.pageSizes)
    let isSplit = card.paneIDs.count > 1
    label.isHidden = isSplit
    for icon in paneIcons { icon.isHidden = !isSplit }
    for (icon, favicon) in zip(icons, favicons) {
      icon.icon = favicon.map { .favicon($0) } ?? .blank(.switcher)
    }
    if title.stringValue != card.title { title.stringValue = card.title }
    title.isHidden = card.title.isEmpty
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
      previewShadow.shadowOpacity = SwitcherLayout.previewShadowOpacity(isDark: effectiveAppearance.isDark)
      CATransaction.commit()
    }
  }

  /// Everything on the card but its highlight comes from `distance` to the
  /// right. A slide that starts during another adds to it.
  func slideContent(from distance: CGFloat) {
    slides += 1
    let views = [preview, border, label] + paneIcons + [recordingDot] as [NSView]
    for layer in [previewShadow] + views.compactMap(\.layer) {
      let slide = CABasicAnimation(keyPath: "position.x")
      slide.isAdditive = true
      slide.fromValue = distance
      slide.toValue = 0
      slide.duration = SwitcherSlide.duration
      slide.timingFunction = SwitcherSlide.timing
      layer.add(slide, forKey: "slide \(slides)")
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
    for icon in icons { drawn = drawn.union(convert(icon.bounds, from: icon)) }
    if !label.isHidden, !title.isHidden {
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

/// A card's preview: one page, or a split's two as thumbnails with rounded
/// corners in a frame, clipped to the preview's own. A page shows from its
/// top and fills its room; one with no preview yet is blank.
final class SwitcherPreviewView: NSView {
  /// The pages shown: one, or a split's two.
  private(set) var pages: [Page] = []
  /// Two pages, the second hidden for a single page, each made once.
  let slots = [Page(), Page()]
  private let widths: [NSLayoutConstraint]
  /// From the preview's edges to the pages: none for a single page.
  private var insets: [NSLayoutConstraint] = []
  private var isSplit: Bool { pages.count > 1 }

  override init(frame: NSRect) {
    widths = slots.map { $0.widthAnchor.constraint(equalToConstant: 0) }
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.cornerRadius = SwitcherLayout.previewRadius
    layer?.cornerCurve = .continuous
    for page in slots { addSubview(constrained: page) }
    insets =
      [
        slots[0].leadingAnchor.constraint(equalTo: leadingAnchor),
        trailingAnchor.constraint(equalTo: slots[1].trailingAnchor),
      ]
      + slots.flatMap {
        [$0.topAnchor.constraint(equalTo: topAnchor), bottomAnchor.constraint(equalTo: $0.bottomAnchor)]
      }
    NSLayoutConstraint.activate(widths + insets)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The pages' previews, nil where none has come, and the size each page is
  /// drawn at.
  func show(_ previews: [NSImage?], sizes: [CGSize]) {
    let wasSplit = isSplit
    pages = Array(slots.prefix(max(1, min(sizes.count, slots.count))))
    if isSplit != wasSplit {
      for inset in insets { inset.constant = isSplit ? SwitcherLayout.thumbnailInset : 0 }
      for page in slots { page.layer?.cornerRadius = isSplit ? SwitcherLayout.thumbnailRadius : 0 }
      updateColors()
    }
    for (index, page) in slots.enumerated() {
      page.isHidden = index >= pages.count
      let width = index < pages.count ? sizes[index].width : 0
      if widths[index].constant != width { widths[index].constant = width }
      guard index < pages.count else { continue }
      page.show(previews.indices.contains(index) ? previews[index] : nil)
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = (isSplit ? SwitcherLayout.splitFrame : .textBackgroundColor).cgColor
    }
  }

  /// Where a preview `aspect` times as wide as it's tall is drawn in `bounds`:
  /// as large as fills it, from its top and centred across it.
  static func imageFrame(aspect: CGFloat, in bounds: CGRect) -> CGRect {
    let width = max(bounds.width, bounds.height * aspect)
    return CGRect(
      x: bounds.midX - width / 2, y: bounds.minY, width: width, height: max(bounds.height, bounds.width / aspect))
  }

  /// One page: its preview, or blank.
  final class Page: NSView {
    private let image = CALayer()
    private(set) var preview: NSImage?

    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      layer?.masksToBounds = true
      layer?.cornerCurve = .continuous
      image.contentsGravity = .resize
      image.magnificationFilter = .linear
      image.minificationFilter = .linear
      image.isHidden = true
      layer?.addSublayer(image)
      updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Shows `preview`, or nothing while it's nil.
    func show(_ preview: NSImage?) {
      guard preview !== self.preview else { return }
      needsLayout = true
      self.preview = preview
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      image.contents = preview
      image.isHidden = preview == nil
      CATransaction.commit()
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

    /// The preview's width over its height, in its pixels, or nil without
    /// one.
    var aspect: CGFloat? {
      guard let preview else { return nil }
      if let pixels = preview.representations.first, pixels.pixelsWide > 0, pixels.pixelsHigh > 0 {
        return CGFloat(pixels.pixelsWide) / CGFloat(pixels.pixelsHigh)
      }
      return preview.size.height > 0 ? preview.size.width / preview.size.height : nil
    }

    /// The preview is a layer in the page's own bounds.
    override func layout() {
      super.layout()
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      image.frame = aspect.map { SwitcherPreviewView.imageFrame(aspect: $0, in: bounds) } ?? bounds
      CATransaction.commit()
    }
  }
}
