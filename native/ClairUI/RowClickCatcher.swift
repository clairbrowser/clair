// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// Catches middle clicks and context-menu clicks (a right click or a
/// Control-click), and lets every other click through. Opening the menu here
/// keeps the press from the list, which would otherwise ring the row.
struct RowClickCatcher: NSViewRepresentable {
  let onMiddleClick: () -> Void
  let menuItems: [MenuBuilder.Entry]
  /// A ready-made menu, used instead of `menuItems`.
  var menuProvider: (() -> NSMenu?)?

  func makeNSView(context: Context) -> CatcherView {
    let view = CatcherView()
    updateNSView(view, context: context)
    return view
  }

  func updateNSView(_ view: CatcherView, context: Context) {
    view.onMiddleClick = onMiddleClick
    view.menuItems = menuItems
    view.menuProvider = menuProvider
  }

  final class CatcherView: NSView {
    var onMiddleClick: (() -> Void)?
    var menuItems: [MenuBuilder.Entry] = []
    var menuProvider: (() -> NSMenu?)?

    override func hitTest(_ point: NSPoint) -> NSView? {
      guard let event = NSApp.currentEvent else { return nil }
      switch event.type {
      case .otherMouseDown, .otherMouseUp, .rightMouseDown, .rightMouseUp:
        return super.hitTest(point)
      case .leftMouseDown where event.modifierFlags.contains(.control):
        return super.hitTest(point)
      default:
        return nil
      }
    }

    override func otherMouseUp(with event: NSEvent) {
      if event.buttonNumber == 2 {
        onMiddleClick?()
      }
    }

    override func mouseDown(with event: NSEvent) {
      // Only a Control-click gets here.
      if let menu = makeMenu() {
        NSMenu.popUpContextMenu(menu, with: event, for: self)
      }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
      makeMenu()
    }

    private func makeMenu() -> NSMenu? {
      if let menuProvider {
        return menuProvider()
      }
      return MenuBuilder.menu(menuItems)
    }
  }
}
