// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// Whether the window is key, for the wrapped buttons, whose glyphs dim when
/// it isn't, as in Arc. The SwiftUI views that show them set it.
extension EnvironmentValues {
  @Entry var isWindowKey = true
}

/// `IconButtonView` for the SwiftUI views that still use it: the page toolbar
/// (`PageToolbar.swift`) and the Site Control Center. With `historyMenu`, it's
/// a `HistoryButtonView`, back or forward.
struct IconButton<Label: View>: View {
  let help: String
  var shortcut: [String]
  var isEnabled: Bool
  var size: CGFloat
  var height: CGFloat?
  var cornerRadius: CGFloat
  /// Whether the glyph dims while the window isn't key. The tab row's buttons
  /// don't: the row has its own inactive styling.
  var dimsWhenInactive: Bool
  /// A fixed colour in place of the dimming greys.
  var foreground: Color?
  /// Back's or forward's history menu, which a right click opens.
  var makeHistoryMenu: (() -> HistoryMenuBuilder?)?
  let action: () -> Void
  let label: Label

  init(
    help: String, shortcut: [String] = [], isEnabled: Bool = true, size: CGFloat = Metrics.IconButton.regular,
    height: CGFloat? = nil, cornerRadius: CGFloat = Metrics.IconButton.cornerRadius, dimsWhenInactive: Bool = true,
    foreground: Color? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label
  ) {
    self.help = help
    self.shortcut = shortcut
    self.isEnabled = isEnabled
    self.size = size
    self.height = height
    self.cornerRadius = cornerRadius
    self.dimsWhenInactive = dimsWhenInactive
    self.foreground = foreground
    self.action = action
    self.label = label()
  }

  var body: some View {
    // SwiftUI sets an AppKit control's `isEnabled` from its environment, so
    // that's where it's said.
    IconButtonWrapper(button: self).disabled(!isEnabled)
      // A row's own click doesn't see one on the button: an AppKit view in a
      // SwiftUI one takes the events, but doesn't keep them from its gestures.
      .gesture(TapGesture())
  }

  /// The button as back or forward, whose right click or Control-click opens
  /// `make`'s history menu under it.
  func historyMenu(_ make: @escaping () -> HistoryMenuBuilder?) -> Self {
    var button = self
    button.makeHistoryMenu = make
    return button
  }
}

private struct IconButtonWrapper<Label: View>: NSViewRepresentable {
  let button: IconButton<Label>

  private var buttonSize: CGSize { CGSize(width: button.size, height: button.height ?? button.size) }

  func makeNSView(context: Context) -> IconButtonView {
    let glyph = IconButtonLabel.glyph(button.label)
    let view =
      button.makeHistoryMenu == nil
      ? IconButtonView(glyph: glyph, size: buttonSize) : HistoryButtonView(glyph: glyph, size: buttonSize)
    updateNSView(view, context: context)
    return view
  }

  func updateNSView(_ view: IconButtonView, context: Context) {
    view.help = button.help
    view.shortcut = button.shortcut
    view.isEnabled = context.environment.isEnabled
    view.buttonSize = buttonSize
    view.cornerRadius = button.cornerRadius
    view.dimsWhenInactive = button.dimsWhenInactive
    view.isWindowKey = context.environment.isWindowKey
    view.foreground = button.foreground.map { NSColor($0) }
    view.onClick = button.action
    if let view = view as? HistoryButtonView, let make = button.makeHistoryMenu { view.makeHistoryMenu = make }
    let style =
      button.foreground.map { AnyShapeStyle($0) }
      ?? IconButtonStyle.grey(
        isEnabled: view.isEnabled, isWindowKey: view.isWindowKey, dimsWhenInactive: button.dimsWhenInactive)
    IconButtonLabel.update(view, label: button.label, style: style, environment: context.environment)
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: IconButtonView, context: Context) -> CGSize? {
    buttonSize
  }
}

/// `IconMenuButtonView` for the SwiftUI views that still use it: the Site
/// Control Center.
struct IconMenu<Content: View, Label: View>: View {
  let help: String
  var size: CGFloat = Metrics.IconButton.regular
  var cornerRadius: CGFloat = Metrics.IconButton.cornerRadius
  @ViewBuilder let content: () -> Content
  @ViewBuilder let label: () -> Label

  var body: some View {
    // As `IconButton`'s.
    IconMenuWrapper(menu: self).gesture(TapGesture())
  }
}

private struct IconMenuWrapper<Content: View, Label: View>: NSViewRepresentable {
  let menu: IconMenu<Content, Label>

  func makeNSView(context: Context) -> IconMenuButtonView {
    let view = IconMenuButtonView(
      glyph: IconButtonLabel.glyph(menu.label()), size: NSSize(width: menu.size, height: menu.size))
    updateNSView(view, context: context)
    return view
  }

  func updateNSView(_ view: IconMenuButtonView, context: Context) {
    view.help = menu.help
    view.isEnabled = context.environment.isEnabled
    view.buttonSize = NSSize(width: menu.size, height: menu.size)
    view.cornerRadius = menu.cornerRadius
    view.isWindowKey = context.environment.isWindowKey
    let content = menu.content
    view.makeMenu = { NSHostingMenu(rootView: content()) }
    IconButtonLabel.update(
      view, label: menu.label(), style: IconButtonStyle.grey(isWindowKey: view.isWindowKey),
      environment: context.environment)
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: IconMenuButtonView, context: Context) -> CGSize? {
    CGSize(width: menu.size, height: menu.size)
  }
}

/// A wrapped button's SwiftUI label, as the view's glyph: a symbol as one,
/// anything else in a hosting view.
@MainActor
enum IconButtonLabel {
  static func glyph(_ label: some View) -> IconButtonView.Glyph {
    if let symbol = label as? SymbolGlyph {
      return .symbol(symbol.systemImage, size: symbol.size, weight: symbol.weight)
    }
    return .view(Host(rootView: AnyView(EmptyView())))
  }

  static func update(
    _ view: IconButtonView, label: some View, style: AnyShapeStyle, environment: EnvironmentValues
  ) {
    if label is SymbolGlyph {
      view.glyph = glyph(label)
    } else if case .view(let host as Host) = view.glyph {
      host.rootView = AnyView(
        label.frame(width: view.buttonSize.width, height: view.buttonSize.height)
          .foregroundStyle(style).environment(\.self, environment))
    }
  }

  final class Host: NSHostingView<AnyView> {
    required init(rootView: AnyView) {
      super.init(rootView: rootView)
      sizingOptions = []
      // The top row is in the title bar's safe area.
      safeAreaRegions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

/// The icon controls' grey, shared by buttons and menus: secondary, or
/// tertiary while disabled or while the window isn't key.
enum IconButtonStyle {
  static func grey(isEnabled: Bool = true, isWindowKey: Bool, dimsWhenInactive: Bool = true) -> AnyShapeStyle {
    isEnabled && (isWindowKey || !dimsWhenInactive) ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary)
  }
}

/// An SF Symbol at an icon button's glyph size.
struct SymbolGlyph: View {
  let systemImage: String
  var size: CGFloat = Metrics.IconButton.glyphSize
  var weight: NSFont.Weight = .medium

  var body: some View {
    Image(systemName: systemImage).font(Font(NSFont.systemFont(ofSize: size, weight: weight)))
  }
}

extension IconButton where Label == SymbolGlyph {
  init(
    systemImage: String, help: String, shortcut: [String] = [], isEnabled: Bool = true,
    size: CGFloat = Metrics.IconButton.regular, height: CGFloat? = nil,
    cornerRadius: CGFloat = Metrics.IconButton.cornerRadius, glyphSize: CGFloat = Metrics.IconButton.glyphSize,
    glyphWeight: NSFont.Weight = .medium, dimsWhenInactive: Bool = true, foreground: Color? = nil,
    action: @escaping () -> Void
  ) {
    self.init(
      help: help, shortcut: shortcut, isEnabled: isEnabled, size: size, height: height, cornerRadius: cornerRadius,
      dimsWhenInactive: dimsWhenInactive, foreground: foreground, action: action
    ) {
      SymbolGlyph(systemImage: systemImage, size: glyphSize, weight: glyphWeight)
    }
  }
}
