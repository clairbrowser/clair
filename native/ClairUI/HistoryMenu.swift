// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One open back or forward menu: a native menu of the active tab's pages in
/// that direction, nearest first, each with its favicon and title, from
/// Chromium's `BackForwardMenuModel` through a `ClairHistoryMenu` session.
/// Favicons that arrive while the menu is open replace the placeholder in
/// place.
final class HistoryMenuBuilder: NSObject, ClairHistoryMenuDelegate, NSMenuDelegate {
  static let iconSize = NSSize(width: 16, height: 16)
  /// What a page without a favicon yet shows, so titles stay aligned.
  static let placeholderIcon = BlankPageIcon.menu.image(size: iconSize)

  let menu = NSMenu()
  private var session: (any ClairHistoryMenu)?
  /// The modifier keys held as an item is chosen; tests replace it.
  var modifiers: () -> NSEvent.ModifierFlags = { NSApp.currentEvent?.modifierFlags ?? [] }

  /// Starts a session for the active tab, or returns nil when the tab can't
  /// go that way.
  init?(browser: any ClairBrowser, direction: HistoryDirection) {
    super.init()
    guard let session = browser.startHistoryMenu(direction: direction, delegate: self) else { return nil }
    self.session = session
    menu.autoenablesItems = false
    menu.delegate = self
    rebuild(Self.pages(session.items))
    if menu.items.isEmpty {
      close()
      return nil
    }
  }

  /// The items the menu shows: the tab's pages.
  private static func pages(_ items: [any ClairHistoryItem]) -> [any ClairHistoryItem] {
    items.filter { $0.kind == .page }
  }

  private func rebuild(_ pages: [any ClairHistoryItem]) {
    menu.removeAllItems()
    for page in pages {
      let item = NSMenuItem(title: page.title, action: #selector(choose(_:)), keyEquivalent: "")
      item.target = self
      item.tag = page.itemID
      item.setFavicon(page.icon)
      item.toolTip = page.url?.absoluteString
      menu.addItem(item)
    }
  }

  /// A favicon at a menu item's size, or the placeholder; the split menus
  /// use it too.
  static func icon(_ favicon: NSImage?) -> NSImage {
    guard let favicon, let copy = favicon.copy() as? NSImage else { return placeholderIcon }
    copy.size = iconSize
    return copy
  }

  // MARK: ClairHistoryMenuDelegate

  func historyMenu(_ menu: any ClairHistoryMenu, itemsDidChange items: [any ClairHistoryItem]) {
    guard session === menu else { return }
    let pages = Self.pages(items)
    if pages.isEmpty {
      // The tab can no longer go that way, or another tab became active.
      self.menu.cancelTracking()
      return
    }
    if pages.map(\.itemID) == self.menu.items.map(\.tag) {
      // A favicon arrived: update the open menu in place.
      for (item, page) in zip(self.menu.items, pages) {
        item.title = page.title
        item.setFavicon(page.icon)
      }
    } else {
      rebuild(pages)
    }
  }

  // MARK: Choosing

  @objc func choose(_ sender: NSMenuItem) {
    session?.open(item: sender.tag, disposition: OpenDisposition(clickedWith: modifiers()))
    session = nil
  }

  /// Opens the page nearest the tab's own, the one back or forward goes to,
  /// without showing the menu, and ends the session.
  func openNearest(_ disposition: OpenDisposition) {
    guard let nearest = menu.items.first else { return }
    session?.open(item: nearest.tag, disposition: disposition)
    session = nil
  }

  func close() {
    session?.close()
    session = nil
  }

  // MARK: NSMenuDelegate

  func menuDidClose(_ menu: NSMenu) {
    // AppKit sends the chosen item's action after this; end the session once
    // it has had its chance.
    DispatchQueue.main.async { [weak self] in
      self?.close()
    }
  }
}

extension OpenDisposition {
  /// Where a click on a page of the tab's history opens it, as a click on a
  /// link does: in the tab, in one behind it with Cmd held, or in front with
  /// Shift too.
  init(clickedWith modifiers: NSEvent.ModifierFlags) {
    guard modifiers.contains(.command) else {
      self = .currentTab
      return
    }
    self = modifiers.contains(.shift) ? .newForegroundTab : .newBackgroundTab
  }
}
