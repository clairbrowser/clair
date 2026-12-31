// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What the menu bar holds back while onboarding shows: every command that
/// opens a browser window or a page, Settings…, "Import from Another
/// Browser…", "Export Clair Data…" and View › Hide Toolbar, whose choice
/// onboarding's last screen makes. It takes those items over, validating them as disabled, so their
/// key equivalents do nothing too, and greys the History and Bookmarks menus,
/// whose items Chromium builds as they open. `end()` hands every item back as
/// it was. Clair's Spaces, Tabs, Pins and Split items need nothing: with no
/// browser window they're disabled already. About Clair, Hide Clair and Quit
/// Clair stay as they are.
///
/// Chromium's items are found by their command tags, never their titles,
/// which are in Chromium's language.
@MainActor
final class OnboardingMenuGuard: NSObject, NSMenuItemValidation {
  /// Chromium's commands that open a window or a page: IDC_NEW_WINDOW,
  /// IDC_NEW_INCOGNITO_WINDOW, IDC_NEW_TAB, IDC_RESTORE_TAB,
  /// IDC_FOCUS_LOCATION (Open Location), IDC_OPEN_FILE, IDC_SHOW_HISTORY,
  /// IDC_SHOW_BOOKMARK_MANAGER, IDC_SHOW_DOWNLOADS, IDC_CLEAR_BROWSING_DATA,
  /// IDC_OPTIONS (Settings…, which Clair's Settings window took over),
  /// IDC_HELP_PAGE_VIA_MENU and IDC_MANAGE_EXTENSIONS.
  static let commandTags: Set<Int> = [
    34000, 34001, 34014, 34028, 39001, 40000, 40010, 40011, 40012, 40013, SettingsWindowController.menuTag, 40020,
    40022,
  ]
  /// IDC_HISTORY_MENU and IDC_BOOKMARKS_MENU: the menu bar's History and
  /// Bookmarks, greyed whole.
  static let menuTags: Set<Int> = [57324, 57333]

  private struct Taken {
    let item: NSMenuItem
    let target: AnyObject?
    let action: Selector?
  }

  private var taken: [Taken] = []
  private var greyed: [NSMenuItem] = []
  private weak var mainMenu: NSMenu?
  private var autoenabled = true

  /// Whether it holds items now.
  var isHolding: Bool { mainMenu != nil }

  /// Takes the items over in `mainMenu`: Chromium's by tag anywhere in it,
  /// and `items`, Clair's own, such as the Import, Help, Hide Toolbar and
  /// Blank Window items. A second call does nothing.
  func begin(in mainMenu: NSMenu?, items: [NSMenuItem] = []) {
    guard let mainMenu, !isHolding else { return }
    self.mainMenu = mainMenu
    var seen = Set<ObjectIdentifier>()
    for item in Self.items(in: mainMenu).filter({ Self.commandTags.contains($0.tag) }) + items
    where seen.insert(ObjectIdentifier(item)).inserted {
      taken.append(Taken(item: item, target: item.target, action: item.action))
      item.target = self
      item.action = #selector(held(_:))
    }
    // A top-level item with a submenu validates as enabled whatever its
    // target, so the menu bar stops enabling its items by itself meanwhile.
    autoenabled = mainMenu.autoenablesItems
    mainMenu.autoenablesItems = false
    for item in mainMenu.items where Self.menuTags.contains(item.tag) && item.isEnabled {
      item.isEnabled = false
      greyed.append(item)
    }
  }

  /// Hands every item back as it was.
  func end() {
    for entry in taken {
      entry.item.target = entry.target
      entry.item.action = entry.action
    }
    taken = []
    for item in greyed {
      item.isEnabled = true
    }
    greyed = []
    mainMenu?.autoenablesItems = autoenabled
    mainMenu = nil
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    false
  }

  @objc private func held(_ sender: NSMenuItem) {}

  /// Every item in `menu` and its submenus.
  private static func items(in menu: NSMenu) -> [NSMenuItem] {
    menu.items.flatMap { item in [item] + (item.submenu.map(items(in:)) ?? []) }
  }
}
