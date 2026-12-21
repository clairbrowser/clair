// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The menu bar's Spaces menu, after View (add-spaces design D8): New Space…,
/// Rename Space, Change Profile › (add-profiles D10), Manage Spaces…, Next
/// Space (Opt+Cmd+Right), Previous Space
/// (Opt+Cmd+Left), then one item per Space, Ctrl+1 to Ctrl+9 for the first
/// nine, with a checkmark on the main window's. It's rebuilt whenever the
/// Spaces change, so the shortcuts follow their order. Its items act on the
/// main window and are off without a window that shows Spaces.
final class SpacesMenu: NSObject, NSMenuDelegate, NSMenuItemValidation, SpacesModelListener {
  static let title = String(
    localized: "Spaces", bundle: #bundle, comment: "Title of the menu bar's Spaces menu, after View.")

  let menu = NSMenu(title: SpacesMenu.title)
  let spaces: SpacesModel
  /// The window the items act on.
  var currentController: () -> BrowserWindowController? = { BrowserWindowController.main }
  /// The modifier of the Spaces' number shortcut, as the items last showed
  /// it (add-space-shortcut-setting D4).
  private let shortcutPreference: SpaceShortcutPreference
  private var shortcutModifier: SpaceShortcutModifier

  enum Command: Int {
    case newSpace = 1
    case rename
    case manage
    case next
    case previous
    case changeProfile
    case profile
    case newProfile
    /// A Space's item. The engine finds these by the tag to fire a Space's
    /// number before the page can take it (add-space-shortcut-setting D7).
    case space = 0x436C_7370
  }

  init(spaces: SpacesModel, shortcutPreference: SpaceShortcutPreference = SpaceShortcutPreference()) {
    self.spaces = spaces
    self.shortcutPreference = shortcutPreference
    shortcutModifier = shortcutPreference.modifier
    super.init()
    menu.delegate = self
    spaces.addListener(self)
    rebuild()
    // A key equivalent has to be right before the menu is ever opened, so
    // the items follow the preference as it changes. Posted on the thread
    // that changed the defaults: the main thread for Clair's own changes.
    NotificationCenter.default.addObserver(
      self, selector: #selector(defaultsDidChange), name: UserDefaults.didChangeNotification, object: nil)
  }

  @objc nonisolated private func defaultsDidChange() {
    if Thread.isMainThread {
      MainActor.assumeIsolated { refreshShortcutPreference() }
    } else {
      DispatchQueue.main.async { self.refreshShortcutPreference() }
    }
  }

  /// Reads the Spaces' shortcut preference again; only a change rebuilds.
  func refreshShortcutPreference() {
    if shortcutPreference.modifier != shortcutModifier { rebuild() }
  }

  /// Adds the menu after View, once. View is found by Chromium's command tag,
  /// since its title is in Chromium's language (add-localization-support D9).
  @discardableResult
  func install(in mainMenu: NSMenu?) -> Bool {
    guard let mainMenu, !mainMenu.items.contains(where: { $0.submenu === menu }) else { return false }
    let item = NSMenuItem(title: Self.title, action: nil, keyEquivalent: "")
    item.submenu = menu
    let view = mainMenu.items.firstIndex { $0.tag == PinsMenu.viewMenuTag }
    mainMenu.insertItem(item, at: view.map { $0 + 1 } ?? min(mainMenu.numberOfItems, 4))
    return true
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    rebuild()
  }

  /// Rebuilds the items from the Spaces, with the main window's checked.
  func rebuild() {
    menu.removeAllItems()
    shortcutModifier = shortcutPreference.modifier
    let shown = currentController()?.model.shownSpaceID
    add(
      String(localized: "New Space…", bundle: #bundle, comment: "Spaces menu item. Starts making a Space."), .newSpace)
    add(
      String(
        localized: "Rename Space", bundle: #bundle, comment: "Spaces menu item. Starts renaming the window's Space."),
      .rename)
    let changeProfile = add(Self.changeProfileTitle, .changeProfile)
    changeProfile.action = nil
    changeProfile.submenu = profileMenu(for: currentController()?.model.shownSpace)
    add(
      String(
        localized: "Manage Spaces…", bundle: #bundle,
        comment: "Menu item, in the Space's menu and the Spaces menu. Opens the Manage Spaces dialog."), .manage)
    menu.addItem(.separator())
    add(
      String(
        localized: "Next Space", bundle: #bundle, comment: "Spaces menu item. Shows the next Space in the window."),
      .next, key: Self.arrow(NSRightArrowFunctionKey), modifiers: [.command, .option])
    add(
      String(
        localized: "Previous Space", bundle: #bundle,
        comment: "Spaces menu item. Shows the previous Space in the window."), .previous,
      key: Self.arrow(NSLeftArrowFunctionKey), modifiers: [.command, .option])
    if !spaces.spaces.isEmpty {
      menu.addItem(.separator())
    }
    for (index, space) in spaces.spaces.enumerated() {
      let shortcut = SpacesLogic.shortcut(forSpaceAt: index, modifier: shortcutModifier)
      let item = add(
        SpacesLogic.label(of: space), .space, key: shortcut?.key ?? "", modifiers: shortcut?.modifier.flags ?? [])
      item.representedObject = space.spaceID
      item.state = space.spaceID == shown ? .on : .off
    }
  }

  @discardableResult
  private func add(
    _ title: String, _ command: Command, key: String = "", modifiers: NSEvent.ModifierFlags = [], to menu: NSMenu? = nil
  ) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    item.target = self
    item.tag = command.rawValue
    (menu ?? self.menu).addItem(item)
    return item
  }

  /// Change Profile's items: every profile, with a checkmark on the Space's,
  /// and "New Profile…".
  private func profileMenu(for space: (any ClairSpace)?) -> NSMenu {
    let submenu = NSMenu(title: Self.changeProfileTitle)
    for item in SpacesLogic.profileMenu(spaces.profiles, checked: space?.profileID) {
      guard let item else {
        submenu.addItem(.separator())
        continue
      }
      switch item.command {
      case .profile(let profileID):
        let menuItem = add(item.title, .profile, to: submenu)
        menuItem.representedObject = profileID
        menuItem.state = item.isChecked ? .on : .off
      case .newProfile:
        add(item.title, .newProfile, to: submenu)
      }
    }
    return submenu
  }

  private static let changeProfileTitle = String(
    localized: "Change Profile", bundle: #bundle,
    comment: "Spaces menu item, with a submenu of the profiles the window's Space can use.")

  private static func arrow(_ key: Int) -> String {
    String(Character(UnicodeScalar(UInt16(key))!))
  }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    guard let controller = currentController(), controller.model.showsSpaces else { return false }
    switch Command(rawValue: item.tag) {
    case .next, .previous: return controller.model.spaces.spaces.count > 1
    case .rename, .changeProfile, .profile, .newProfile: return controller.model.shownSpace != nil
    default: return true
    }
  }

  @objc func choose(_ sender: NSMenuItem) {
    guard let controller = currentController(), controller.model.showsSpaces else { return }
    switch Command(rawValue: sender.tag) {
    case .newSpace: controller.beginNewSpace()
    case .rename: controller.beginRenamingSpace()
    case .manage: controller.manageSpaces()
    case .next: controller.showSpace(step: 1)
    case .previous: controller.showSpace(step: -1)
    case .space:
      if let spaceID = sender.representedObject as? SpaceID {
        controller.showSpace(spaceID)
      }
    case .profile:
      if let profileID = sender.representedObject as? ProfileID, let spaceID = controller.model.shownSpace?.spaceID {
        controller.setProfile(profileID, forSpace: spaceID)
      }
    case .newProfile:
      if let spaceID = controller.model.shownSpace?.spaceID {
        controller.newProfile(forSpace: spaceID)
      }
    case .changeProfile, nil: break
    }
  }

  // MARK: SpacesModelListener

  func spacesDidChange() {
    rebuild()
  }

  func profilesDidChange() {
    rebuild()
  }

  func spaceTabsDidChange(_ spaceID: SpaceID) {}
  func spaceTabDidChange(_ tab: any ClairTab) {}
}
