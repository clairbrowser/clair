// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Titles of Chromium's menu items that read differently in Clair.
enum MainMenuTitles {
  /// Chromium's IDC_FOCUS_LOCATION, File > Open Location… (Cmd+L), which
  /// opens the command bar on the current URL.
  static let focusLocationTag = 39001
  /// "Location" alone is vague to most people.
  static let focusLocationTitle = String(
    localized: "Open Location Bar", bundle: #bundle,
    comment: "File menu item, in place of Chromium's Open Location…. Opens the command bar on the page's address.")

  /// Chromium's IDC_SHOW_BOOKMARK_MANAGER, Bookmarks > Open Bookmarks
  /// Manager (Option+Cmd+B), which opens `chrome://bookmarks`
  /// (add-bookmarks-menu D1).
  static let bookmarkManagerTag = 40011
  static let bookmarkManagerTitle = String(
    localized: "Manage Bookmarks", bundle: #bundle,
    comment: "Bookmarks menu item, in place of Chromium's Bookmark Manager. Opens the bookmarks page.")

  /// Edit > Copy URL's action, which the native window's root view answers
  /// through the responder chain, showing Arc's "Copied Current URL".
  static let copyURLAction = #selector(BrowserRootView.copyCurrentURL(_:))

  /// Adds Edit > Copy URL (Shift+Cmd+C) after Copy, as in Arc (design D18),
  /// and returns it. `copy-url-shortcut.patch` frees Shift+Cmd+C from
  /// Chromium's own table, where it inspected an element.
  @discardableResult
  static func addCopyURL(to menu: NSMenu?) -> NSMenuItem? {
    guard let menu else { return nil }
    for item in menu.items {
      guard let submenu = item.submenu else { continue }
      if let copy = submenu.items.firstIndex(where: { $0.action == #selector(NSText.copy(_:)) }) {
        if let existing = submenu.items.first(where: { $0.action == copyURLAction }) {
          return existing
        }
        let copyURL = NSMenuItem(
          title: String(
            localized: "Copy URL", bundle: #bundle,
            comment: "Edit menu item, after Copy. Copies the address of the page the window shows."),
          action: copyURLAction, keyEquivalent: "c")
        copyURL.keyEquivalentModifierMask = [.command, .shift]
        submenu.insertItem(copyURL, at: copy + 1)
        return copyURL
      }
      if let found = addCopyURL(to: submenu) {
        return found
      }
    }
    return nil
  }

  /// View › Hide Sidebar's tag, which the engine finds the item by to fire
  /// Cmd+S before the page (add-localization-support D14).
  static let hideSidebarTag = kClairHideSidebarTag

  /// Adds View › Hide Sidebar (Cmd+S) and a separator at the top of the View
  /// menu, Chromium's `IDC_VIEW_MENU`, once, and returns it
  /// (add-localization-support D14). An engine from before D14 adds its own
  /// after ClairUI has started, unless the menu has one; one already there is
  /// left as it is.
  @discardableResult
  static func addSidebarItem(to menu: NSMenu?, target: SidebarMenuTarget) -> NSMenuItem? {
    if let existing = item(withTag: hideSidebarTag, in: menu) {
      return existing
    }
    guard let viewMenu = menu?.items.first(where: { $0.tag == PinsMenu.viewMenuTag })?.submenu else { return nil }
    let sidebar = NSMenuItem(
      title: SidebarMenuTarget.title(isHidden: false), action: SidebarMenuTarget.action, keyEquivalent: "s")
    sidebar.keyEquivalentModifierMask = .command
    sidebar.tag = hideSidebarTag
    sidebar.target = target
    viewMenu.insertItem(sidebar, at: 0)
    viewMenu.insertItem(.separator(), at: 1)
    return sidebar
  }

  /// Adds View › Hide Toolbar (Shift+Cmd+D) after Hide Sidebar, as in Arc
  /// (add-page-toolbar D8), once, and returns it. Chromium binds Shift+Cmd+D
  /// only through Bookmark All Tabs, which Clair hides and clears.
  @discardableResult
  static func addToolbarItem(to menu: NSMenu?, target: ToolbarMenuTarget) -> NSMenuItem? {
    guard let menu else { return nil }
    for item in menu.items {
      guard let submenu = item.submenu else { continue }
      if let existing = submenu.items.first(where: { $0.action == ToolbarMenuTarget.action }) {
        return existing
      }
      if let sidebar = submenu.items.firstIndex(where: { $0.tag == hideSidebarTag }) {
        let toolbar = NSMenuItem(
          title: ToolbarPreference.menuTitle(isOn: target.preference.isOn), action: ToolbarMenuTarget.action,
          keyEquivalent: "d")
        toolbar.keyEquivalentModifierMask = [.command, .shift]
        toolbar.target = target
        submenu.insertItem(toolbar, at: sidebar + 1)
        return toolbar
      }
      if let found = addToolbarItem(to: submenu, target: target) {
        return found
      }
    }
    return nil
  }

  static func apply(to menu: NSMenu?) {
    guard let menu else { return }
    for item in menu.items {
      if item.tag == focusLocationTag {
        item.title = focusLocationTitle
      } else if item.tag == bookmarkManagerTag {
        item.title = bookmarkManagerTitle
      }
      apply(to: item.submenu)
    }
  }

  /// The first item tagged `tag` in `menu` or its submenus.
  static func item(withTag tag: Int, in menu: NSMenu?) -> NSMenuItem? {
    guard let menu else { return nil }
    for item in menu.items {
      if item.tag == tag {
        return item
      }
      if let found = self.item(withTag: tag, in: item.submenu) {
        return found
      }
    }
    return nil
  }
}

/// What View › Hide Sidebar acts on: a window's sidebar.
protocol SidebarToggling: AnyObject {
  var isSidebarHidden: Bool { get }
  func toggleSidebar()
}

/// View › Hide Sidebar's target (add-localization-support D14): it hides or
/// shows the key browser window's sidebar, and titles the item "Hide Sidebar"
/// or "Show Sidebar" from it. With no key browser window, the item is off.
final class SidebarMenuTarget: NSObject, NSMenuItemValidation {
  static let action = #selector(SidebarMenuTarget.toggleSidebar(_:))

  /// The window the item acts on.
  var currentWindow: () -> (any SidebarToggling)? = { BrowserWindowController.key }

  static func title(isHidden: Bool) -> String {
    isHidden
      ? String(
        localized: "Show Sidebar", bundle: #bundle,
        comment: "View menu item, while the window's sidebar is hidden. Shows it.")
      : String(
        localized: "Hide Sidebar", bundle: #bundle,
        comment: "View menu item, while the window's sidebar shows. Hides it.")
  }

  @objc func toggleSidebar(_ sender: Any?) {
    currentWindow()?.toggleSidebar()
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    let window = currentWindow()
    menuItem.title = Self.title(isHidden: window?.isSidebarHidden ?? false)
    return window != nil
  }
}

/// View › Hide Toolbar's target (add-page-toolbar D8): it turns the
/// preference over, and titles the item from it.
final class ToolbarMenuTarget: NSObject, NSMenuItemValidation {
  static let action = #selector(ToolbarMenuTarget.toggleToolbar(_:))

  let preference: ToolbarPreference

  init(preference: ToolbarPreference = ToolbarPreference()) {
    self.preference = preference
  }

  @objc func toggleToolbar(_ sender: Any?) {
    preference.isOn.toggle()
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == Self.action {
      menuItem.title = ToolbarPreference.menuTitle(isOn: preference.isOn)
    }
    return true
  }
}
