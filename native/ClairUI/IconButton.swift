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

/// `IconMenuButtonView` for the SwiftUI views that still use it: the Site
/// Control Center.
struct IconMenu<Content: View, Label: View>: View {
  let help: String
  var size: CGFloat = Metrics.IconButton.regular
  var cornerRadius: CGFloat = Metrics.IconButton.cornerRadius
  @ViewBuilder let content: () -> Content
  @ViewBuilder let label: () -> Label

  var body: some View {
    // A row's own click doesn't see one on the menu: an AppKit view in a
    // SwiftUI one takes the events, but doesn't keep them from its gestures.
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
