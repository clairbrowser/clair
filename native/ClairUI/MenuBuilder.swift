// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Builds the menus views open, from `menu(for:)` or a button.
@MainActor
enum MenuBuilder {
  /// An item.
  enum Entry {
    case action(String, () -> Void)
    /// An action with a checkmark, as the Space's profile in Set Profile.
    case checked(String, () -> Void)
    /// Shown, but can't be chosen.
    case disabled(String)
    /// A small title over the items below it, which can't be chosen.
    case heading(String)
    case submenu(String, [Entry])
    /// A submenu of a page's, with its favicon, or the blank square
    /// without one.
    case pageSubmenu(String, NSImage?, [Entry])
    /// An action with an icon, as a tab with its favicon.
    case icon(String, NSImage?, () -> Void)
    /// An action with an SF Symbol, by its name.
    case symbol(String, String, () -> Void)
    case separator

    /// The item's title, or nil for a separator.
    var title: String? {
      switch self {
      case .action(let title, _), .checked(let title, _), .disabled(let title), .heading(let title),
        .submenu(let title, _), .pageSubmenu(let title, _, _), .icon(let title, _, _), .symbol(let title, _, _):
        title
      case .separator: nil
      }
    }
  }

  static func menu(_ entries: [Entry]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      switch entry {
      case .separator:
        menu.addItem(.separator())
      case .action(let title, let action):
        menu.addItem(item(title, action: action))
      case .checked(let title, let action):
        let item = item(title, action: action)
        item.state = .on
        menu.addItem(item)
      case .disabled(let title):
        menu.addItem(disabledItem(title))
      case .icon(let title, let image, let action):
        let item = item(title, action: action)
        item.setFavicon(image)
        menu.addItem(item)
      case .symbol(let title, let symbol, let action):
        let item = item(title, action: action)
        item.setSymbol(symbol)
        menu.addItem(item)
      case .heading(let title):
        menu.addItem(.sectionHeader(title: title))
      case .submenu(let title, let entries):
        menu.addItem(submenuItem(title, entries))
      case .pageSubmenu(let title, let favicon, let entries):
        let item = submenuItem(title, entries)
        item.setFavicon(favicon)
        menu.addItem(item)
      }
    }
    return menu
  }

  /// An item that runs `action`.
  static func item(_ title: String, action: @escaping () -> Void) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(Target.run(_:)), keyEquivalent: "")
    item.target = Target.shared
    item.representedObject = Action(run: action)
    return item
  }

  private static func submenuItem(_ title: String, _ entries: [Entry]) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.submenu = menu(entries)
    return item
  }

  private static func disabledItem(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  /// An item's action, boxed for `representedObject`.
  private final class Action: NSObject {
    let run: () -> Void

    init(run: @escaping () -> Void) {
      self.run = run
    }
  }

  /// The items' target. An item doesn't keep its target alive, so it's one
  /// that always lives.
  private final class Target: NSObject {
    static let shared = Target()

    @objc func run(_ sender: NSMenuItem) {
      (sender.representedObject as? Action)?.run()
    }
  }
}

extension NSMenu {
  /// Light or dark as `view`'s window is. A menu takes the appearance of the
  /// view it opens from, and a toolbar's is its page's (`ToolbarBackground`).
  func followWindow(of view: NSView) {
    appearance = view.window?.effectiveAppearance
  }
}
