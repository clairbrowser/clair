// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// Back or forward: an icon button whose right click or Control-click opens
/// the tab's history in that direction under it (arc-navigation-feedback
/// design D3). The sidebar's top row and the page toolbar both show it.
final class HistoryButtonView: IconButtonView {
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
    builder.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY + 4), in: self)
    openMenu = nil
    // The menu took the pointer's events.
    hover.update()
  }
}

/// Reload, which turns into stop while the page loads: Arc crossfades the
/// two glyphs in about 100 ms. The sidebar's top row and the page toolbar
/// both show it.
final class ReloadButtonView: IconButtonView {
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

  /// The two glyphs, one on top of the other.
  private final class ReloadGlyphs: NSView, TintedGlyph {
    private let reload = SymbolView()
    private let stop = SymbolView()

    var tint = NSColor.secondaryLabelColor {
      didSet {
        reload.color = tint
        stop.color = tint
      }
    }

    init(size: CGFloat) {
      super.init(frame: .zero)
      wantsLayer = true
      reload.show("arrow.clockwise", size: size, weight: .medium)
      stop.show("xmark", size: size, weight: .medium)
      stop.alphaValue = 0
      addSubview(reload)
      addSubview(stop)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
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

    override func layout() {
      super.layout()
      reload.place(in: bounds)
      stop.place(in: bounds)
    }

    override func setFrameSize(_ newSize: NSSize) {
      super.setFrameSize(newSize)
      needsLayout = true
    }

    override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      needsLayout = true
    }
  }
}

/// The split button, as in Arc, with Dia's menu (add-split-view design D9):
/// Split with Tab on a single page, Move Left or Right, Separate Tabs and
/// Close This Tab in a pane. Its click opens the menu below it, its trailing
/// edge at the button's when it's wider, as the button sits at the toolbar's
/// trailing end.
final class SplitButtonView: IconButtonView {
  static let symbol = "square.split.2x1"

  /// Builds the menu, as it opens.
  var makeMenu: () -> NSMenu = { NSMenu() }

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
    let menu = makeMenu()
    let x = min(0, bounds.width - menu.size.width)
    menu.popUp(positioning: nil, at: NSPoint(x: x, y: bounds.maxY + 4), in: self)
    // The menu took the pointer's events.
    hover.update()
  }
}

/// `ReloadButtonView` for the page toolbar (`PageToolbar.swift`), which keeps
/// it until the toolbar is rewritten in AppKit.
struct ReloadButton: NSViewRepresentable {
  let isLoading: Bool
  let help: String
  let shortcut: [String]
  var glyphSize: CGFloat = Metrics.IconButton.toolbarGlyph
  var size = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight)
  let onHover: (Bool) -> Void
  let action: () -> Void

  func makeNSView(context: Context) -> ReloadButtonView {
    let view = ReloadButtonView(glyphSize: glyphSize, size: size)
    // The first state shows at once.
    view.isLoading = isLoading
    return view
  }

  func updateNSView(_ view: ReloadButtonView, context: Context) {
    view.isLoading = isLoading
    view.help = help
    view.shortcut = shortcut
    // SwiftUI sets an AppKit control's `isEnabled` from its environment, so
    // the caller says it with `.disabled`.
    view.isEnabled = context.environment.isEnabled
    view.isWindowKey = context.environment.isWindowKey
    view.onHover = onHover
    view.onClick = action
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: ReloadButtonView, context: Context) -> CGSize? {
    size
  }
}

/// `SplitButtonView` for the page toolbar (`PageToolbar.swift`), which keeps
/// it until the toolbar is rewritten in AppKit.
struct SplitButton: View {
  let entries: [SplitLogic.MenuEntry]
  /// Each Today tab's favicon, by ID.
  let icon: (TabID) -> NSImage?
  let choose: (SplitLogic.MenuEntry) -> Void

  var body: some View {
    Wrapper(button: self)
      // A tap on the button isn't one on what's around it, as `IconButton`'s.
      .gesture(TapGesture())
  }

  private struct Wrapper: NSViewRepresentable {
    let button: SplitButton

    func makeNSView(context: Context) -> SplitButtonView {
      SplitButtonView()
    }

    func updateNSView(_ view: SplitButtonView, context: Context) {
      view.isWindowKey = context.environment.isWindowKey
      let button = button
      view.makeMenu = { SplitButtonView.menu(button.entries, icon: button.icon, choose: button.choose) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SplitButtonView, context: Context) -> CGSize? {
      CGSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight)
    }
  }
}
