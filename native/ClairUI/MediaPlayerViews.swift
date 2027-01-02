// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The media player's wording. The mute tooltips are the row's speaker's
/// (`SpeakerButtonView.help(muted:)`).
@MainActor
enum MediaPlayerText {
  static var backToTab: String {
    String(
      localized: "Back to Tab", bundle: #bundle,
      comment: """
        Tooltip of the site's icon on a media player card at the bottom of the sidebar, shown for a tab that plays \
        music or a video in the background. Clicking it goes back to that tab.
        """)
  }
  static var previousTrack: String {
    String(
      localized: "Previous Track", bundle: #bundle,
      comment: "Tooltip of the previous-track button on a media player card at the bottom of the sidebar.")
  }
  static var nextTrack: String {
    String(
      localized: "Next Track", bundle: #bundle,
      comment: "Tooltip of the next-track button on a media player card at the bottom of the sidebar.")
  }
  static var play: String {
    String(
      localized: "Play", bundle: #bundle,
      comment: """
        Tooltip of the play button on a media player card at the bottom of the sidebar, while the tab's music or \
        video is paused. A verb.
        """)
  }
  static var pause: String {
    String(
      localized: "Pause", bundle: #bundle,
      comment: """
        Tooltip of the pause button on a media player card at the bottom of the sidebar, while the tab's music or \
        video plays. A verb.
        """)
  }
  static var close: String {
    String(
      localized: "Close Mini Player", bundle: #bundle,
      comment: """
        Tooltip of the close button on a media player card at the bottom of the sidebar. It takes the card away \
        without pausing what plays.
        """)
  }
}

/// One tab's player card: a row of five controls spread evenly, the tab's
/// favicon, previous track, play or pause, next track and mute, and above it,
/// while the card is expanded, the tab's title, which goes back to the tab as
/// the favicon does, and a close button.
///
/// It reads its tab in `layout()`, which AppKit runs again when the tab
/// changes. Its height is its `intrinsicContentSize`: the controls' row, with
/// the title row while expanded; the stack gives it its width and its place.
/// The title row is always there for VoiceOver, clear while the card isn't
/// expanded.
///
/// The controls' centres are a ratio of the card's width, which a stack view
/// can't say: one that spreads its views evenly refuses a width less than
/// theirs, and the sidebar has none while it's hidden.
final class MediaPlayerCardView: ElementView {
  let tabID: TabID
  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?

  private let background = CALayer()
  /// The controls and the title row, each in a view of its own that fades as
  /// a whole: an icon button sets its own opacity as it dims.
  private let controlsRow = PassthroughView()
  private let titleRow = PassthroughView()
  private let icon = PageIconView()
  let tabButton: IconButton
  let previousButton = MediaPlayerCardView.button("backward.end.fill", identifier: "clair.mediaPlayer.previous")
  let playButton = MediaPlayerCardView.button("pause.fill", identifier: "clair.mediaPlayer.playPause")
  let nextButton = MediaPlayerCardView.button("forward.end.fill", identifier: "clair.mediaPlayer.next")
  let muteButton = MediaPlayerCardView.button("speaker.wave.2.fill", identifier: "clair.mediaPlayer.mute")
  let titleLabel = NSTextField.label(
    font: .systemFont(ofSize: Metrics.MediaPlayer.titleFontSize), color: .labelColor, takesClicks: false)
  let closeButton: IconButton

  /// The five controls, in order.
  var controls: [IconButton] { [tabButton, previousButton, playButton, nextButton, muteButton] }

  /// Whether the title row shows, as under the pointer.
  var isExpanded = false {
    didSet {
      guard isExpanded != oldValue else { return }
      invalidateIntrinsicContentSize()
      updateParts()
    }
  }

  /// Whether only its edge shows, behind the front card of a stack at rest:
  /// it shows no controls and takes no clicks.
  var isBehind = false {
    didSet { if isBehind != oldValue { updateParts() } }
  }

  /// Whether it's fading out, its tab no longer among the window's cards: it
  /// takes no clicks, and VoiceOver doesn't read it.
  var isLeaving = false {
    didSet { setAccessibilityHidden(isLeaving) }
  }

  /// Whether the pointer is over a music site's card that plays, for the
  /// stack, which shows the notes: read from the tab in `layout()`.
  private(set) var playsMusic = false

  init(tabID: TabID, model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.tabID = tabID
    self.model = model
    self.actions = actions
    typealias M = Metrics.MediaPlayer
    let size = NSSize(width: M.buttonSize, height: M.buttonSize)
    tabButton = IconButton(glyph: .view(icon), size: size)
    closeButton = IconButton(glyph: .symbol("xmark", size: M.closeGlyphSize, weight: .medium), size: size)
    super.init(.group, identifier: "clair.mediaPlayer")
    wantsLayer = true
    layer?.masksToBounds = false
    background.cornerRadius = M.cornerRadius
    background.cornerCurve = .continuous
    background.borderWidth = 1
    // Arc's: faint and even all round.
    background.shadowRadius = 4
    background.shadowOffset = .zero
    layer?.addSublayer(background)

    icon.faviconSize = M.faviconSize
    tabButton.setAccessibilityIdentifier("clair.mediaPlayer.tab")
    tabButton.help = MediaPlayerText.backToTab
    previousButton.help = MediaPlayerText.previousTrack
    nextButton.help = MediaPlayerText.nextTrack
    closeButton.help = MediaPlayerText.close
    closeButton.setAccessibilityIdentifier("clair.mediaPlayer.close")
    titleLabel.setAccessibilityIdentifier("clair.mediaPlayer.title")
    for button in controls + [closeButton] {
      button.cornerRadius = M.buttonCornerRadius
      // Arc's dimmed glyphs are fainter, not half clear as well.
      button.opacityWhenDisabled = 1
    }

    tabButton.onClick = { [weak self] in self?.act { $0.showMediaTab($1.tabID) } }
    previousButton.onClick = { [weak self] in self?.act { $0.changeMediaTrack(toNext: false, tab: $1.tabID) } }
    playButton.onClick = { [weak self] in
      self?.act { $0.setMediaPlaying($1.mediaPlayback != .playing, tab: $1.tabID) }
    }
    nextButton.onClick = { [weak self] in self?.act { $0.changeMediaTrack(toNext: true, tab: $1.tabID) } }
    muteButton.onClick = { [weak self] in self?.act { $0.setMediaMuted(!$1.isMuted, tab: $1.tabID) } }
    closeButton.onClick = { [weak self] in self?.act { $0.dismissMediaPlayer(of: $1.tabID) } }

    // In the order VoiceOver reads them. The rows are the card's size; the
    // title row's views lie above it while the card isn't expanded.
    let controls = self.controls
    for row in [controlsRow, titleRow] {
      addSubview(constrained: row)
      NSLayoutConstraint.activate([
        row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
        row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
    for view in controls { controlsRow.addSubview(constrained: view) }
    for view in [titleLabel, closeButton] as [NSView] { titleRow.addSubview(constrained: view) }
    let rowCentre = -M.rowHeight / 2
    // The title row rides the card's top edge as the card grows, as in Arc:
    // at rest it lies over the controls, clear.
    let titleCentre = M.titleRowHeight / 2
    var constraints = controls.map { $0.centerYAnchor.constraint(equalTo: bottomAnchor, constant: rowCentre) }
    // The first and the last a fixed way in, the middle one in the middle,
    // and the two others halfway between: a quarter and three quarters of
    // the width, less what the insets take there. In a wide card they stop
    // `widestGap` from the middle one, as in Arc, so the three stay
    // together: the halfway places give way to that.
    let halfway = [
      leadingAnchor.anchorWithOffset(to: controls[1].centerXAnchor)
        .constraint(equalTo: widthAnchor, multiplier: 0.25, constant: M.controlInset / 2),
      leadingAnchor.anchorWithOffset(to: controls[3].centerXAnchor)
        .constraint(equalTo: widthAnchor, multiplier: 0.75, constant: -M.controlInset / 2),
    ]
    // Below what stretches the card across the sidebar (`.sidebarWidth - 10`
    // in the stack), or the card would rather stay narrow than give them up.
    for constraint in halfway { constraint.priority = .sidebarWidth - 30 }
    constraints += halfway
    constraints += [
      controls[0].centerXAnchor.constraint(equalTo: leadingAnchor, constant: M.controlInset),
      controls[1].centerXAnchor.constraint(greaterThanOrEqualTo: centerXAnchor, constant: -M.widestGap),
      controls[2].centerXAnchor.constraint(equalTo: centerXAnchor),
      controls[3].centerXAnchor.constraint(lessThanOrEqualTo: centerXAnchor, constant: M.widestGap),
      controls[4].centerXAnchor.constraint(equalTo: trailingAnchor, constant: -M.controlInset),
    ]
    // The title starts at the favicon's leading edge and is cut short
    // before the close button, which sits over the mute button. The cut
    // gives way in a card with no room, below the sidebar's chosen width.
    let titleEnd = titleLabel.trailingAnchor.constraint(
      lessThanOrEqualTo: closeButton.leadingAnchor, constant: -M.titleGap)
    titleEnd.priority = .sidebarWidth - 20
    constraints += [
      titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.controlInset - M.faviconSize / 2),
      titleLabel.centerYAnchor.constraint(equalTo: topAnchor, constant: titleCentre), titleEnd,
      closeButton.centerXAnchor.constraint(equalTo: muteButton.centerXAnchor),
      closeButton.centerYAnchor.constraint(equalTo: topAnchor, constant: titleCentre),
    ]
    NSLayoutConstraint.activate(constraints)
    setContentHuggingPriority(.required, for: .vertical)
    setContentCompressionResistancePriority(.required, for: .vertical)
    updateColors()
    updateParts()
  }

  private static func button(_ symbol: String, identifier: String) -> IconButton {
    typealias M = Metrics.MediaPlayer
    let button = IconButton(
      glyph: .symbol(symbol, size: M.glyphSize, weight: M.glyphWeight),
      size: NSSize(width: M.buttonSize, height: M.buttonSize))
    button.setAccessibilityIdentifier(identifier)
    return button
  }

  /// Acts on the card's tab as it is now.
  private func act(_ action: (any WindowActions, any ClairTab) -> Void) {
    guard let actions, let tab = model.mediaPlayers.tab(tabID) else { return }
    action(actions, tab)
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: Metrics.MediaPlayer.cardHeight(expanded: isExpanded))
  }

  // MARK: The tab

  override func layout() {
    if let tab = model.mediaPlayers.state(of: tabID)?.tab { show(tab) }
    let isWindowKey = model.isWindowKey
    for button in controls + [closeButton] { button.isWindowKey = isWindowKey }
    super.layout()
    // Inside the animation that opens or closes the card, the background
    // grows with it; resized at once, it would hang below the card's bottom
    // edge and slide up as a block.
    CATransaction.begin()
    CATransaction.setDisableActions(!NSAnimationContext.current.allowsImplicitAnimation)
    // No shadow path: the shadow is the background's own shape, so it
    // follows it frame by frame; a path of its own animated apart from it.
    background.frame = bounds
    CATransaction.commit()
  }

  private func show(_ tab: any ClairTab) {
    typealias M = Metrics.MediaPlayer
    // A spinner while it loads without a favicon, as its row, then a blank
    // square.
    icon.icon =
      if let tabIcon = PinsLogic.icon(of: tab) {
        PageIconView.Icon(tabIcon)
      } else if tab.isLoading {
        .spinner
      } else {
        .blank(.mediaPlayer)
      }
    let isPlaying = tab.mediaPlayback == .playing
    playButton.glyph = .symbol(isPlaying ? "pause.fill" : "play.fill", size: M.glyphSize, weight: M.glyphWeight)
    playButton.help = isPlaying ? MediaPlayerText.pause : MediaPlayerText.play
    previousButton.isEnabled = tab.mediaActions.contains(.previousTrack)
    nextButton.isEnabled = tab.mediaActions.contains(.nextTrack)
    muteButton.glyph = .symbol(
      tab.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: M.glyphSize, weight: M.glyphWeight)
    muteButton.help = SpeakerButtonView.help(muted: tab.isMuted)
    let title = TabCell.Content.shownTitle(of: tab)
    if titleLabel.stringValue != title { titleLabel.stringValue = title }
    let playsMusic = isPlaying && MusicSites.contains(tab.url)
    if playsMusic != self.playsMusic {
      self.playsMusic = playsMusic
      // The stack shows the notes.
      superview?.needsLayout = true
    }
  }

  // MARK: Its parts

  /// Shows the controls unless only the card's edge shows, and the title row
  /// while expanded; what doesn't show takes no clicks and has no tooltip.
  private func updateParts() {
    for button in controls { show(button, !isBehind) }
    show(closeButton, isExpanded && !isBehind)
    controlsRow.alphaValue = isBehind ? 0 : 1
    titleRow.alphaValue = isExpanded && !isBehind ? 1 : 0
    background.opacity = Float(isBehind ? Metrics.MediaPlayer.behindOpacity : 1)
  }

  /// Fades the title row in or out on its own time and curve, from as clear
  /// as it's drawn now. Called after the animation that resizes the card is
  /// set up; it replaces that animation's own fade.
  func fadeTitleRow() {
    typealias M = Metrics.MediaPlayer
    guard let layer = titleRow.layer else { return }
    let shows = titleRow.alphaValue == 1
    let curve = shows ? M.titleFadeInCurve : M.titleFadeOutCurve
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = layer.presentation()?.opacity ?? (shows ? 0 : 1)
    fade.toValue = shows ? 1 : 0
    fade.duration = shows ? M.titleFadeInDuration : M.titleFadeOutDuration
    fade.timingFunction = CAMediaTimingFunction(controlPoints: curve.0, curve.1, curve.2, curve.3)
    layer.add(fade, forKey: "opacity")
  }

  /// Whether the title and the close button show.
  var showsTitleRow: Bool { titleRow.alphaValue == 1 }
  /// Whether the controls show.
  var showsControls: Bool { controlsRow.alphaValue == 1 }

  private func show(_ button: IconButton, _ shows: Bool) {
    button.ignoresClicks = !shows
    button.showsTooltip = shows
    button.hasHoverBackground = shows
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      // White, or in Dark Mode as a favorite's tile, with a light edge.
      let isDark = effectiveAppearance.isDark
      background.backgroundColor = (isDark ? SidebarFill.darkCardColor : NSColor.white).cgColor
      background.borderColor = NSColor.primary(opacity: isDark ? 0.12 : 0).cgColor
      background.shadowColor = NSColor.black.cgColor
      background.shadowOpacity = isDark ? 0.3 : 0.06
    }
    CATransaction.commit()
  }

  // MARK: The mouse

  /// Whether the button was pressed on the title.
  private var isTitlePressed = false

  /// A press on the card itself, as on a dimmed control, does nothing but on
  /// the title, and doesn't move the window. What's outside the card, as its
  /// title row while it isn't expanded, isn't the card's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isBehind, !isLeaving, frame.contains(point) else { return nil }
    return super.hitTest(point) ?? self
  }

  /// A view that holds others and takes no clicks itself.
  private final class PassthroughView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
      let hit = super.hitTest(point)
      return hit === self ? nil : hit
    }
    override func isAccessibilityElement() -> Bool { false }
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTitlePressed = isOnTitle(event)
  }

  /// A click on the title goes back to the tab, once it's released there.
  override func mouseUp(with event: NSEvent) {
    if isTitlePressed, isOnTitle(event) { act { $0.showMediaTab($1.tabID) } }
    isTitlePressed = false
  }

  /// Whether the pointer is in the title row, up to the close button.
  private func isOnTitle(_ event: NSEvent) -> Bool {
    let point = convert(event.locationInWindow, from: nil)
    let end = closeButton.frame.minX - Metrics.MediaPlayer.titleGap
    return isExpanded && NSRect(x: 0, y: 0, width: end, height: Metrics.MediaPlayer.titleRowHeight).contains(point)
  }
}

/// The player cards at the bottom of the sidebar, in their own slot between
/// the tab list and the update banner's.
///
/// At rest it shows the card of the tab whose media started last, with the
/// edges of up to two more behind its top. Under the pointer it fans out
/// upward, one expanded card per tab, the newest at the bottom, as many as
/// its height has room for. Its height is its `intrinsicContentSize`, which
/// gives way before the list's least height and the favorites', so the list
/// ends above it; it includes 8 pt above the topmost card.
///
/// It follows the window's cards in an effect, as a card fades in and out and
/// the others move to make room, and reads its cards' tabs, for the notes, in
/// `layout()`. The fan's opening starts from the pointer's events. With Reduce
/// Motion on, or out of sight, each is in place at once.
final class MediaPlayerStackView: NSView {
  /// How hard it holds its height: below the window's own size, which AppKit
  /// holds at 500, the list's least height (998) and the favorites' (900), so
  /// a fan too tall for the sidebar shows the cards that fit, and above the
  /// list's own wish for room.
  static let heightPriority = NSLayoutConstraint.Priority(450)

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  /// The cards that show, the front one first.
  private(set) var cards: [MediaPlayerCardView] = []
  private var placements: [ObjectIdentifier: Placement] = [:]
  /// The cards fading out, each over or under the others.
  private var leaving: [(card: MediaPlayerCardView, isOver: Bool)] = []
  private var cardsEffect: ModelEffect?
  let notes = MusicNotesView()
  private var notesConstraints: [NSLayoutConstraint] = []
  /// Where the pointer fans the stack out: the cards and what's between them.
  let area = HoverArea()
  private var areaTop: NSLayoutConstraint?

  /// Whether the pointer fanned it out.
  private(set) var isFanned = false
  /// The most cards the fan has had room for since it opened.
  private var fanLimit: Int?
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion } {
    didSet { notes.reducesMotion = reducesMotion }
  }
  /// Lays the sidebar out, inside an animation, so the list follows the
  /// stack's height.
  var layoutSidebar: () -> Void = {}
  /// Called before the stack grows, so a list that shows its last tab goes
  /// on showing it.
  var willGrow: () -> Void = {}

  /// Where a card is: its edges in the stack.
  private struct Placement {
    let leading: NSLayoutConstraint
    let trailing: NSLayoutConstraint
    let bottom: NSLayoutConstraint
  }

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    setAccessibilityElement(false)
    setContentHuggingPriority(Self.heightPriority, for: .vertical)
    setContentCompressionResistancePriority(Self.heightPriority, for: .vertical)
    addSubview(constrained: area)
    addSubview(constrained: notes)
    let areaTop = area.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.MediaPlayer.topRoom)
    // It gives way in a stack with no height, before the height does.
    areaTop.priority = Self.heightPriority - 10
    NSLayoutConstraint.activate([
      area.leadingAnchor.constraint(equalTo: leadingAnchor), area.trailingAnchor.constraint(equalTo: trailingAnchor),
      area.bottomAnchor.constraint(equalTo: bottomAnchor), areaTop,
      area.heightAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ])
    self.areaTop = areaTop
    area.onHover = { [weak self] in self?.hoverChanged($0) }
    notes.isHidden = true
    cardsEffect = ModelEffect { [weak self] in
      guard let tabIDs = self?.model.mediaPlayers.cards else { return }
      ModelEffect.untracked { self?.show(tabIDs) }
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: Its size

  /// The cards the fan shows: all of them, or as many as it had room for.
  private var fannedCount: Int { min(cards.count, fanLimit ?? cards.count) }

  /// The height of `count` fanned cards, with the room above them.
  static func fannedHeight(of count: Int) -> CGFloat {
    typealias M = Metrics.MediaPlayer
    guard count > 0 else { return 0 }
    return M.topRoom + CGFloat(count) * M.cardHeight(expanded: true) + CGFloat(count - 1) * M.fanGap
  }

  /// The height at rest: the front card, the edges of those behind it, and
  /// the room above.
  static func restHeight(of count: Int) -> CGFloat {
    typealias M = Metrics.MediaPlayer
    guard count > 0 else { return 0 }
    return M.topRoom + M.cardHeight(expanded: false) + CGFloat(min(count - 1, M.mostBehind)) * M.behindEdge
  }

  override var intrinsicContentSize: NSSize {
    let height = isFanned ? Self.fannedHeight(of: fannedCount) : Self.restHeight(of: cards.count)
    return NSSize(width: NSView.noIntrinsicMetric, height: height)
  }

  // MARK: The model

  /// Makes the cards those of `tabIDs`, in order.
  private func show(_ tabIDs: [TabID]) {
    guard tabIDs != cards.map(\.tabID) else { return }
    let animated = window?.isVisible == true && !reducesMotion()
    let old = Dictionary(uniqueKeysWithValues: cards.map { ($0.tabID, $0) })
    let front = cards.first
    let before = intrinsicContentSize.height
    var arrived: [MediaPlayerCardView] = []
    cards = tabIDs.map { tabID in
      if let card = old[tabID] { return card }
      let card = MediaPlayerCardView(tabID: tabID, model: model, actions: actions)
      add(card)
      arrived.append(card)
      return card
    }
    let gone = old.values.filter { !tabIDs.contains($0.tabID) }
    if cards.isEmpty {
      isFanned = false
      fanLimit = nil
    } else if let fanLimit, fanLimit < cards.count {
      // Another card may fit now.
      self.fanLimit = nil
    }
    let changes = { [self] in
      arrange()
      if intrinsicContentSize.height > before { willGrow() }
      invalidateIntrinsicContentSize()
    }
    guard animated else {
      gone.forEach(remove)
      changes()
      area.hover.update()
      return
    }
    // The front card fades over the one that takes its place; one behind
    // fades where it is.
    for card in gone {
      card.isLeaving = true
      leaving.append((card, isOver: card === front))
    }
    // A new card fades in where it will be, and doesn't move there.
    for (index, card) in cards.enumerated() where arrived.contains(card) {
      place(card, at: index)
      card.alphaValue = 0
    }
    layoutSubtreeIfNeeded()
    animate(changes)
    if !gone.isEmpty { fadeOut(gone) }
    area.hover.update()
  }

  private func fadeOut(_ gone: [MediaPlayerCardView]) {
    WindowMotion.run({ context in
      context.duration = Metrics.MediaPlayer.leaveDuration
      for card in gone { card.animator().alphaValue = 0 }
    }) { [weak self] in
      guard let self else { return }
      leaving.removeAll { gone.contains($0.card) }
      gone.forEach(remove)
    }
  }

  private func add(_ card: MediaPlayerCardView) {
    // Under the cards there are, which are newer or the same; `arrange`
    // orders them.
    addSubview(constrained: card)
    let inset = Metrics.MediaPlayer.inset
    let trailing = card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset)
    // The trailing inset gives way below the sidebar's chosen width, so a
    // sidebar with no width leaves its card none, as the update banner's.
    trailing.priority = .sidebarWidth - 10
    let placement = Placement(
      leading: card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset), trailing: trailing,
      bottom: card.bottomAnchor.constraint(equalTo: bottomAnchor))
    NSLayoutConstraint.activate([
      placement.leading, placement.trailing, placement.bottom, card.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ])
    placements[ObjectIdentifier(card)] = placement
  }

  private func remove(_ card: MediaPlayerCardView) {
    placements[ObjectIdentifier(card)] = nil
    card.removeFromSuperview()
  }

  /// Puts each card in its place.
  private func arrange() {
    for (index, card) in cards.enumerated() { place(card, at: index) }
    placeNotes()
  }

  /// At rest the front card is at the bottom, the next ones behind it, each
  /// with its edge above the one before, and the others out of sight behind
  /// those; fanned, they're one above the other, the newest at the bottom.
  private func place(_ card: MediaPlayerCardView, at index: Int) {
    typealias M = Metrics.MediaPlayer
    guard let placement = placements[ObjectIdentifier(card)] else { return }
    let isFannedOut = isFanned && index < fannedCount
    let isBehind = !isFannedOut && index > 0
    card.isExpanded = isFannedOut
    card.isBehind = isBehind
    // How many cards it's behind, as far as shows.
    let depth = isBehind ? CGFloat(min(index, M.mostBehind)) : 0
    let inset = M.inset + depth * M.behindInset
    placement.leading.constant = inset
    placement.trailing.constant = -inset
    placement.bottom.constant =
      isFannedOut ? -CGFloat(index) * (M.cardHeight(expanded: true) + M.fanGap) : -depth * M.behindEdge
    // Nothing shows of a card past those behind the front one, nor of one
    // the fan has no room for.
    let isClear = isFanned ? index >= fannedCount : index > M.mostBehind
    card.alphaValue = isClear ? 0 : 1
  }

  /// The card the notes rise from, at rest: the first that plays on a music
  /// site, of the front card and those whose edge shows behind it.
  private var notesCard: MediaPlayerCardView? {
    isFanned ? nil : cards.prefix(1 + Metrics.MediaPlayer.mostBehind).first { $0.playsMusic }
  }
  private weak var placedNotesCard: MediaPlayerCardView?

  /// The notes rise from behind their card's top edge, above its favicon,
  /// under that card and over the cards behind it.
  private func placeNotes() {
    let card = notesCard ?? cards.first
    var order: [NSView] = [area] + leaving.filter { !$0.isOver }.map(\.card)
    for other in cards.reversed() {
      if other === card { order.append(notes) }
      order.append(other)
    }
    orderSubviews(order + leaving.filter(\.isOver).map(\.card))
    guard card !== placedNotesCard || notesConstraints.isEmpty else { return }
    placedNotesCard = card
    NSLayoutConstraint.deactivate(notesConstraints)
    notesConstraints = []
    guard let card else { return }
    notesConstraints = [
      notes.centerXAnchor.constraint(equalTo: card.tabButton.centerXAnchor),
      notes.bottomAnchor.constraint(equalTo: card.topAnchor, constant: MusicNotesView.hiddenBelow),
    ]
    NSLayoutConstraint.activate(notesConstraints)
  }

  override func layout() {
    // The fan shows the cards it has room for: with fewer than it wanted,
    // it asks for their height, so the list ends 8 pt above the topmost.
    if isFanned, bounds.height + 0.5 < Self.fannedHeight(of: fannedCount) {
      var count = fannedCount
      while count > 1, Self.fannedHeight(of: count) > bounds.height + 0.5 { count -= 1 }
      if count != fannedCount {
        fanLimit = count
        arrange()
        invalidateIntrinsicContentSize()
      }
    }
    // A music site's card shows the notes while it plays, at rest.
    let showsNotes = notesCard != nil
    if notesCard !== placedNotesCard, showsNotes { placeNotes() }
    if notes.isHidden == showsNotes { notes.isHidden = !showsNotes }
    notes.isPlaying = showsNotes
    super.layout()
  }

  // MARK: Motion

  /// How fast the cards open, close and make room; tests set it.
  static var openDuration = Metrics.MediaPlayer.openDuration

  /// The pointer came over the cards or left them: the stack fans out, each
  /// card with its title row, or closes back. The list follows its height.
  private func hoverChanged(_ isHovered: Bool) {
    setFanned(isHovered && !cards.isEmpty, animated: window?.isVisible == true && !reducesMotion())
  }

  func setFanned(_ fanned: Bool, animated: Bool) {
    guard fanned != isFanned else { return }
    let changes = { [self] in
      isFanned = fanned
      fanLimit = nil
      if fanned { willGrow() }
      arrange()
      invalidateIntrinsicContentSize()
      needsLayout = true
    }
    guard animated else {
      changes()
      return
    }
    let wasExpanded = cards.map(\.isExpanded)
    // What the sidebar still has to lay out isn't the fan's to animate: the
    // pointer that came over the cards has just shown the URL field's buttons
    // too, which would slide to their places.
    layoutSidebar()
    animate(changes)
    for (card, was) in zip(cards, wasExpanded) where card.isExpanded != was { card.fadeTitleRow() }
  }

  /// Makes `changes` as an animation, in which the list follows the stack's
  /// height.
  private func animate(_ changes: () -> Void) {
    let curve = Metrics.MediaPlayer.openCurve
    WindowMotion.run({ context in
      context.duration = Self.openDuration
      context.timingFunction = CAMediaTimingFunction(controlPoints: curve.0, curve.1, curve.2, curve.3)
      context.allowsImplicitAnimation = true
      changes()
      layoutSidebar()
    }) {}
  }

  // MARK: The mouse

  /// Only the cards take the mouse: the room above and between them moves
  /// the window, as the sidebar's empty space.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }

  /// The pointer over the cards and between them, though not over the room
  /// above them, in a window that isn't key too. It takes no clicks.
  final class HoverArea: NSView {
    var onHover: (Bool) -> Void = { _ in }
    private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover($0) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      hover.update()
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      hover.update()
    }

    override func setFrameSize(_ newSize: NSSize) {
      super.setFrameSize(newSize)
      hover.update()
    }

    override func isAccessibilityElement() -> Bool { false }
  }
}

/// The notes that rise from a music site's card and from its favorite's tile
/// while it plays, as in Arc: a single note and a beamed pair in turn, each
/// rising about 10 pt, drifting and fading, one a second. Its two glyphs are
/// layers with one repeating animation each, in phase with every other notes
/// view; nothing shows while it doesn't play, or with Reduce Motion on.
///
/// VoiceOver doesn't read it and it takes no clicks. Its bottom
/// `hiddenBelow` points are where the notes start, behind what it rises
/// from.
final class MusicNotesView: NSView {
  /// What the two glyphs do, in a period: the single note in its first
  /// half, the pair in its second.
  struct Motion: Equatable {
    /// Both notes' turn, one after the other: a note every 0.8 s, the
    /// average of Arc's, which come 0.6 to 0.9 s apart.
    var period: CFTimeInterval = 1.6
    /// How far a note rises and drifts sideways, in points, at each of
    /// `keyTimes`, from where it starts.
    var rise: [CGFloat] = [0, 1, 9]
    var drift: [CGFloat] = [0, 0, 1.5]
    /// How much of it shows at each of `keyTimes`: there almost at once,
    /// then fading as it rises, and gone a little past half its turn.
    var opacity: [Float] = [0, 0.85, 0]
    /// The parts of a note's turn, from 0 to 1.
    var keyTimes: [Double] = [0, 0.06, 0.56]
    /// Where each note starts, from the favicon's middle: the single note
    /// before it and the pair after it.
    var starts: [CGFloat] = [-4, 4]
  }

  static let motion = Motion()
  /// The glyphs: SF Symbols' nearest to Arc's notes, small and grey.
  static let symbols = ["music.note", "music.quarternote.3"]
  static let symbolSize: CGFloat = 9
  static let size = NSSize(width: 22, height: 22)
  /// How much of the view's bottom lies behind what the notes rise from.
  static let hiddenBelow: CGFloat = 8
  static let animationKey = "clair.musicNotes"

  /// One layer per glyph.
  let glyphs: [CALayer]
  /// Whether animations are left out, as under Reduce Motion; tests say.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion } {
    didSet { update() }
  }
  /// The clock the notes' phase is taken from, in media time; tests say.
  var now: () -> CFTimeInterval = CACurrentMediaTime
  private var displayOptions: NSObjectProtocol?

  /// Whether the notes rise: while what it's on plays.
  var isPlaying = false {
    didSet { if isPlaying != oldValue { update() } }
  }

  /// Whether the notes drift towards the leading side as they rise, as on a
  /// favorite's tile, rather than the trailing one, as on a card.
  let driftsToLeading: Bool

  init(driftsToLeading: Bool = false) {
    self.driftsToLeading = driftsToLeading
    glyphs = Self.symbols.map { _ in CALayer() }
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    setAccessibilityElement(false)
    for (glyph, symbol) in zip(glyphs, Self.symbols) {
      // The symbol as the layer's mask, so the layer's colour is the note's.
      let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: Self.symbolSize, weight: .semibold))
      let mask = CALayer()
      mask.contents = image
      mask.contentsGravity = .resizeAspect
      let size = image?.size ?? NSSize(width: Self.symbolSize, height: Self.symbolSize)
      glyph.bounds = CGRect(origin: .zero, size: size)
      mask.frame = glyph.bounds
      glyph.mask = mask
      glyph.opacity = 0
      layer?.addSublayer(glyph)
    }
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    displayOptions = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.update() }
    }
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    if let displayOptions { NSWorkspace.shared.notificationCenter.removeObserver(displayOptions) }
  }

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize { Self.size }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The glyphs start at the view's bottom, in its middle: layers in the
  /// view's own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for glyph in glyphs {
      glyph.position = CGPoint(
        x: bounds.midX + (Self.motion.starts[safe: glyphs.firstIndex(of: glyph) ?? 0] ?? 0),
        y: bounds.maxY - glyph.bounds.height / 2)
    }
    CATransaction.commit()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    update()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      for glyph in glyphs { glyph.backgroundColor = NSColor.tertiaryLabelColor.cgColor }
    }
    CATransaction.commit()
  }

  /// Whether the notes rise now.
  var isAnimating: Bool { glyphs.contains { $0.animation(forKey: Self.animationKey) != nil } }

  /// Rises while it plays in a window and Reduce Motion is off; otherwise
  /// nothing shows.
  private func update() {
    guard isPlaying, window != nil, !reducesMotion() else {
      for glyph in glyphs { glyph.removeAnimation(forKey: Self.animationKey) }
      return
    }
    guard !isAnimating else { return }
    let start = Self.phaseStart(at: now())
    for (index, glyph) in glyphs.enumerated() {
      glyph.add(
        Self.animation(
          forNote: index, driftsToLeading: driftsToLeading, beginningAt: glyph.convertTime(start, from: nil)),
        forKey: Self.animationKey)
    }
  }

  /// The last start of a period at or before `time`, on a clock every notes
  /// view shares, so a card's and a tile's rise together.
  static func phaseStart(at time: CFTimeInterval) -> CFTimeInterval {
    (time / motion.period).rounded(.down) * motion.period
  }

  /// One glyph's animation: its turn takes its half of the period, in which
  /// it rises, drifts and fades, and it's clear for the other half. `y` runs
  /// downward, so a rise is negative.
  static func animation(
    forNote index: Int, driftsToLeading: Bool = false, beginningAt beginTime: CFTimeInterval
  ) -> CAAnimationGroup {
    let motion = Self.motion
    let count = Double(symbols.count)
    // The turn's key times, within the whole period.
    let turn = motion.keyTimes.map { NSNumber(value: (Double(index) + $0) / count) }
    func keyframes(_ keyPath: String, _ values: [Any], rest: Any) -> CAKeyframeAnimation {
      let animation = CAKeyframeAnimation(keyPath: keyPath)
      // At rest before its turn and after it.
      animation.values = [rest] + values + [rest]
      animation.keyTimes = [0] + turn + [1]
      animation.isAdditive = keyPath != "opacity"
      return animation
    }
    let group = CAAnimationGroup()
    group.animations = [
      keyframes("position.y", motion.rise.map { -$0 }, rest: CGFloat(0)),
      keyframes("position.x", motion.drift.map { driftsToLeading ? -$0 : $0 }, rest: CGFloat(0)),
      keyframes("opacity", motion.opacity, rest: Float(0)),
    ]
    group.duration = motion.period
    group.repeatCount = .infinity
    group.beginTime = beginTime
    group.isRemovedOnCompletion = false
    return group
  }
}

extension Array {
  /// The element at `index`, or nil past the array's ends.
  fileprivate subscript(safe index: Int) -> Element? {
    indices.contains(index) ? self[index] : nil
  }
}

extension CAMediaTimingFunction {
  /// The curve's value at `time`, from 0 to 1: how far an animation with
  /// this timing has got by then.
  func value(at time: Float) -> Float {
    var points = [[Float]](repeating: [0, 0], count: 4)
    for index in 0..<4 { getControlPoint(at: index, values: &points[index]) }
    func bezier(_ s: Float, _ axis: Int) -> Float {
      let a = points[1][axis], b = points[2][axis]
      let inverse = 1 - s
      return 3 * inverse * inverse * s * a + 3 * inverse * s * s * b + s * s * s
    }
    // The curve's parameter where its x is `time`, by bisection.
    var low: Float = 0, high: Float = 1
    for _ in 0..<24 {
      let middle = (low + high) / 2
      if bezier(middle, 0) < time { low = middle } else { high = middle }
    }
    return bezier((low + high) / 2, 1)
  }
}
