// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Back or forward: an icon button whose right click or Control-click opens
/// the tab's history in that direction under it (arc-navigation-feedback
/// design D3). The sidebar's top row and the page toolbar both show it.
final class HistoryButtonView: IconButton {
  /// Starts the history menu, or returns nil when the tab can't go that way.
  var makeHistoryMenu: () -> HistoryMenuBuilder? = { nil }
  /// The open menu's session, kept while it shows.
  private var openMenu: HistoryMenuBuilder?

  override func rightMouseDown(with event: NSEvent) {
    showHistoryMenu()
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      showHistoryMenu()
    } else {
      super.mouseDown(with: event)
    }
  }

  /// The history, as a menu: not AppKit's own context menu, which would
  /// open at the pointer.
  override func menu(for event: NSEvent) -> NSMenu? { nil }

  private func showHistoryMenu() {
    guard isEnabled, let builder = makeHistoryMenu() else { return }
    openMenu = builder
    let below = isFlipped ? bounds.maxY + 4 : -4
    builder.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: below), in: self)
    openMenu = nil
    // The menu took the pointer's events.
    hover.update()
  }
}

/// Reload, which turns into stop while the page loads: Arc crossfades the
/// two glyphs in about 100 ms. The sidebar's top row and the page toolbar
/// both show it.
final class ReloadButtonView: IconButton {
  /// Arc's crossfade.
  static let crossfade: CFTimeInterval = 0.1

  /// Whether it shows stop.
  var isLoading = false {
    didSet {
      if isLoading != oldValue { glyphs.show(isLoading: isLoading, animated: window != nil) }
    }
  }
  /// The pointer came over it or left it, for reload's timing (design D2).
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

  /// The two glyphs, one on top of the other, in the middle of the button.
  private final class ReloadGlyphs: NSView, TintedGlyph {
    private let reload: NSImageView
    private let stop: NSImageView

    var tint = NSColor.secondaryLabelColor {
      didSet {
        reload.contentTintColor = tint
        stop.contentTintColor = tint
      }
    }

    init(size: CGFloat) {
      reload = .symbol("arrow.clockwise", size: size, weight: .medium)
      stop = .symbol("xmark", size: size, weight: .medium)
      super.init(frame: .zero)
      wantsLayer = true
      stop.alphaValue = 0
      for glyph in [reload, stop] {
        addSubview(constrained: glyph)
        NSLayoutConstraint.activate([
          glyph.centerXAnchor.constraint(equalTo: centerXAnchor),
          glyph.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
      }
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

/// The split button, as in Arc, with Dia's menu (add-split-view design D9):
/// Split with Tab on a single page, Move Left or Right, Separate Tabs and
/// Close This Tab in a pane. Its click opens the menu below it, its trailing
/// edge at the button's when it's wider, as the button sits at the toolbar's
/// trailing end.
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
    let x = min(0, bounds.width - menu.size.width)
    menu.popUp(positioning: nil, at: NSPoint(x: x, y: isFlipped ? bounds.maxY + 4 : -4), in: self)
    // The menu took the pointer's events.
    hover.update()
  }
}
