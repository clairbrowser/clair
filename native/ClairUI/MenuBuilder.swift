// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Builds the menus views open, from `menu(for:)` or a button
/// (migrate-sidebar-to-appkit D16).
@MainActor
enum MenuBuilder {
  /// An item.
  enum Entry {
    case action(String, () -> Void)
    /// An action with a checkmark, as the Space's profile in Set Profile.
    case checked(String, () -> Void)
    /// Shown, but can't be chosen.
    case disabled(String)
    case submenu(String, [Entry])
    /// An action with an icon, as a tab with its favicon (add-split-view D9).
    case icon(String, NSImage?, () -> Void)
    /// A disabled submenu.
    case disabledSubmenu(String)
    case separator

    /// The item's title, or nil for a separator.
    var title: String? {
      switch self {
      case .action(let title, _), .checked(let title, _), .disabled(let title), .submenu(let title, _),
        .icon(let title, _, _), .disabledSubmenu(let title):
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
      case .disabledSubmenu(let title):
        let item = disabledItem(title)
        item.submenu = NSMenu()
        menu.addItem(item)
      case .icon(let title, let image, let action):
        let item = item(title, action: action)
        item.setFavicon(image)
        menu.addItem(item)
      case .submenu(let title, let entries):
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = Self.menu(entries)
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
