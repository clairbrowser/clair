// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Back or forward: an icon button whose right click or Control-click, or a
/// press held for `holdDelay`, opens the tab's history in that direction under
/// it. Pressed, its arrow moves the way it points. The sidebar's top row and
/// the page toolbar both show it.
final class HistoryButtonView: IconButton {
  /// How long a press is held before it opens the history.
  static let holdDelay: TimeInterval = 0.75
  /// How far the arrow moves while the button is pressed, and its spring.
  static let nudge: CGFloat = 2.8
  static let nudgeSpring = SpringCurve(response: 0.22, dampingRatio: 0.83)

  /// Starts the history menu, or returns nil when the tab can't go that way.
  var makeHistoryMenu: () -> HistoryMenuBuilder? = { nil }
  /// What a click with Cmd held does, in place of `onClick`.
  var onCommandClick: () -> Void = {}
  /// `holdDelay`, which tests shorten.
  var holdDelay = HistoryButtonView.holdDelay
  /// The open menu's session, kept while it shows.
  private var openMenu: HistoryMenuBuilder?
  private let arrow: PressedGlyphView

  init(_ direction: HistoryDirection, glyphSize: CGFloat, size: NSSize) {
    let nudge = direction == .back ? -Self.nudge : Self.nudge
    arrow = PressedGlyphView(
      symbol: direction == .back ? "arrow.left" : "arrow.right", size: glyphSize, spring: Self.nudgeSpring
    ) { _, _, press in CATransform3DMakeTranslation(nudge * press, 0, 0) }
    super.init(glyph: .view(arrow), size: size)
  }

  override func pressChanged() {
    super.pressChanged()
    arrow.show(isPressed: isPressed, animated: animatesPress)
  }

  override func rightMouseDown(with event: NSEvent) {
    showHistoryMenu()
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      showHistoryMenu()
    } else {
      trackPress(from: event)
    }
  }

  /// Follows the press, in place of `NSButton`'s own tracking, which would go
  /// on waiting for a release that the menu has taken: to the release, which
  /// clicks, or until the press has rested on the button for `holdDelay`,
  /// which opens the history and leaves the release nothing to do. A press
  /// that leaves the button no longer opens it.
  private func trackPress(from press: NSEvent) {
    guard isEnabled, let window else { return }
    var holdEnds: Date? = Date(timeIntervalSinceNow: holdDelay)
    highlight(true)
    while let event = window.nextEvent(
      matching: [.leftMouseDragged, .leftMouseUp], until: holdEnds ?? .distantFuture, inMode: .eventTracking,
      dequeue: true)
    {
      let isInside = bounds.contains(convert(event.locationInWindow, from: nil))
      if !isInside { holdEnds = nil }
      guard event.type == .leftMouseUp else {
        highlight(isInside)
        continue
      }
      highlight(false)
      if isInside, isEnabled {
        if event.modifierFlags.contains(.command) { onCommandClick() } else { onClick() }
      }
      return
    }
    highlight(false)
    showHistoryMenu(under: press)
  }

  /// The history, as a menu: not AppKit's own context menu, which would
  /// open at the pointer.
  override func menu(for event: NSEvent) -> NSMenu? { nil }

  /// Opens the history, `under` a press that's still held if there's one. A
  /// menu closes at the release of a press that has lasted, so it hears of one
  /// as it opens, as from a click: the real one then leaves it open, or
  /// chooses the entry it's over.
  private func showHistoryMenu(under press: NSEvent? = nil) {
    guard isEnabled, let builder = makeHistoryMenu() else { return }
    openMenu = builder
    if let press,
      let release = NSEvent.mouseEvent(
        with: .leftMouseUp, location: press.locationInWindow, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: press.windowNumber, context: nil,
        eventNumber: press.eventNumber, clickCount: 1, pressure: 0)
    {
      NSApp.postEvent(release, atStart: true)
    }
    let below = isFlipped ? bounds.maxY + 4 : -4
    builder.menu.followWindow(of: self)
    builder.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: below), in: self)
    openMenu = nil
    // The menu took the pointer's events.
    hover.update()
  }
}

/// Reload, which turns into stop while the page loads: Arc crossfades the
/// two glyphs in about 100 ms. Pressed, the arrow turns a quarter clockwise,
/// and springs back on release. The sidebar's top row and the page toolbar
/// both show it.
final class ReloadButtonView: IconButton {
  /// Arc's crossfade.
  static let crossfade: CFTimeInterval = 0.1
  /// The pressed arrow's turn, and its spring.
  static let turn: CGFloat = .pi / 2
  static let turnSpring = SpringCurve(response: 0.28, dampingRatio: 0.64)
  /// The middle of the arrow's circle, which it turns about: how far it is to
  /// the left of the symbol's middle and above its bottom, for each point of
  /// the symbol's size, as measured. The arrowhead reaches above the circle.
  static let circle = CGPoint(x: 0.01, y: 0.523)

  /// Whether it shows stop.
  var isLoading = false {
    didSet {
      if isLoading != oldValue { glyphs.show(isLoading: isLoading, animated: window != nil) }
    }
  }
  /// The pointer came over it or left it, for reload's timing.
  var onHover: (Bool) -> Void = { _ in }

  private let glyphs: ReloadGlyphs

  init(glyphSize: CGFloat, size: NSSize) {
    glyphs = ReloadGlyphs(size: glyphSize)
    super.init(glyph: .view(glyphs), size: size)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    onHover(isHovered)
  }

  /// Stop doesn't turn. Its arrow, out of sight, mustn't either: the click
  /// brings it back.
  override func pressChanged() {
    super.pressChanged()
    glyphs.reload.show(isPressed: isPressed && !isLoading, animated: animatesPress)
  }

  /// The two glyphs, one on top of the other, in the middle of the button.
  private final class ReloadGlyphs: NSView, TintedGlyph {
    let reload: PressedGlyphView
    private let stop: NSImageView

    var tint = NSColor.secondaryLabelColor {
      didSet {
        reload.tint = tint
        stop.contentTintColor = tint
      }
    }

    init(size: CGFloat) {
      reload = PressedGlyphView(
        symbol: "arrow.clockwise", size: size, spring: ReloadButtonView.turnSpring, tieBreak: -0.1
      ) {
        layer, symbol, press in
        let circle = ReloadButtonView.circle
        let middle = CGPoint(x: symbol.midX - circle.x * size, y: symbol.maxY - circle.y * size)
        return layer.turning(ReloadButtonView.turn * press, about: middle)
      }
      stop = .symbol("xmark", size: size, weight: .medium)
      super.init(frame: .zero)
      wantsLayer = true
      stop.alphaValue = 0
      for glyph in [reload, stop] { addSubview(constrained: glyph) }
      NSLayoutConstraint.activate(
        PageCardView.pin(reload, to: self) + [
          stop.centerXAnchor.constraint(equalTo: centerXAnchor),
          stop.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(isLoading: Bool, animated: Bool) {
      let animates = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      NSAnimationContext.runAnimationGroup { context in
        context.duration = animates ? ReloadButtonView.crossfade : 0
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        (animates ? reload.animator() : reload).alphaValue = isLoading ? 0 : 1
        (animates ? stop.animator() : stop).alphaValue = isLoading ? 1 : 0
      }
    }
  }
}

/// An SF Symbol in the middle of its button that moves on a spring as the
/// button is pressed, and back as it's let go. Turned round on the way, it
/// goes on from where it is at the speed it has.
final class PressedGlyphView: NSView, TintedGlyph {
  private let symbol: NSImageView
  /// How far the press has moved it: 0 at rest and 1 pressed.
  private var press: SpringValue
  /// How the layer draws the symbol, given its frame, for a `press`.
  private let transform: (CALayer, CGRect, CGFloat) -> CATransform3D
  /// The move's key on the layer, while it moves.
  static let moveKey = "press"

  var tint = NSColor.secondaryLabelColor {
    didSet { symbol.contentTintColor = tint }
  }

  /// `tieBreak` is how far below the middle the symbol is meant to be, less
  /// than a pixel: it decides which pixel a middle between two rounds to.
  init(
    symbol name: String, size: CGFloat, spring: SpringCurve, tieBreak: CGFloat = 0,
    transform: @escaping (CALayer, CGRect, CGFloat) -> CATransform3D
  ) {
    symbol = .symbol(name, size: size, weight: .medium)
    press = SpringValue(0, spring: spring)
    self.transform = transform
    super.init(frame: .zero)
    wantsLayer = true
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
      symbol.centerYAnchor.constraint(equalTo: centerYAnchor, constant: tieBreak),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Down from the top, so Core Animation's angles run clockwise.
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(isPressed: Bool, animated: Bool) {
    guard let layer else { return }
    let target: CGFloat = isPressed ? 1 : 0
    let now = CACurrentMediaTime()
    press.step(at: now)
    guard target != press.target else { return }
    if animated {
      press.animate(to: target, at: now)
      // The way there, frame by frame: from one matrix to the other, a turn
      // would leave its circle.
      let duration = press.spring.settlingDuration
      let frames = Int((duration * 60).rounded(.up))
      var path = press
      let move = CAKeyframeAnimation(keyPath: "sublayerTransform")
      move.values = (0...frames).map { frame in
        path.step(at: now + duration * Double(frame) / Double(frames))
        return NSValue(caTransform3D: transform(layer, symbol.frame, path.value))
      }
      move.duration = duration
      layer.add(move, forKey: Self.moveKey)
    } else {
      press.jump(to: target)
      layer.removeAnimation(forKey: Self.moveKey)
    }
    place()
  }

  override func layout() {
    super.layout()
    place()
  }

  /// Draws the symbol where the press ends.
  private func place() {
    guard let layer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.sublayerTransform = transform(layer, symbol.frame, press.target)
    CATransaction.commit()
  }
}

/// The split button, as in Arc, with Dia's menu: Split with Tab on a single
/// page, Move Left or Right, Separate Tabs and Close This Tab in a pane. Its
/// click opens the menu below it, its trailing edge at the button's when it's
/// wider, as the button sits at the toolbar's trailing end.
final class SplitButtonView: IconButton {
  static let symbol = "square.split.2x1"

  /// Builds the menu, as it opens. Not `IconButton`'s pull-down, which
  /// VoiceOver reads as a menu button and which opens at the leading edge:
  /// this one stays a button, as it was.
  var makeSplitMenu: () -> NSMenu = { NSMenu() }

  init() {
    super.init(
      glyph: .symbol(Self.symbol, size: Metrics.IconButton.toolbarSiteControlsGlyph, weight: .regular),
      size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight))
    help = String(
      localized: "Split view", bundle: #bundle,
      comment: "Tooltip of the toolbar button that opens the split view menu, to show pages side by side.")
    setAccessibilityIdentifier("clair.splitButton")
    onClick = { [weak self] in self?.openMenu() }
  }

  /// The menu for `entries`: a heading as a section header, a tab with its
  /// favicon.
  static func menu(
    _ entries: [SplitLogic.MenuEntry], icon: (TabID) -> NSImage?, choose: @escaping (SplitLogic.MenuEntry) -> Void
  ) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      let item: NSMenuItem
      switch entry {
      case .separator:
        menu.addItem(.separator())
        continue
      case .heading(let title):
        menu.addItem(.sectionHeader(title: title))
        continue
      case .tab(let tabID, let title):
        item = MenuBuilder.item(title) { choose(entry) }
        item.setFavicon(icon(tabID))
      case .moveLeft(let isEnabled), .moveRight(let isEnabled):
        item = MenuBuilder.item(entry.title) { choose(entry) }
        item.isEnabled = isEnabled
      case .newTab, .separateTabs, .closeThisTab:
        item = MenuBuilder.item(entry.title) { choose(entry) }
      }
      menu.addItem(item)
    }
    return menu
  }

  private func openMenu() {
    let menu = makeSplitMenu()
    menu.followWindow(of: self)
    let x = min(0, bounds.width - menu.size.width)
    menu.popUp(positioning: nil, at: NSPoint(x: x, y: isFlipped ? bounds.maxY + 4 : -4), in: self)
    // The menu took the pointer's events.
    hover.update()
  }
}
