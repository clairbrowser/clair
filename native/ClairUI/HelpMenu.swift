// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The Help menu's links (add-help-menu-links design D3): Visit Website,
/// Improve Translation and Send Feedback, in place of Chromium's Clair Help,
/// which the engine deletes (D2). Each opens its page through the host, in a
/// new tab of the most recently active browser window or a new window, so
/// they're on without a window.
final class HelpMenu: NSObject {
  /// Clair's tags, clear of Chromium's command IDs and the other menus'.
  static let baseTag = 0x436C_5300

  enum Link: Int, CaseIterable {
    case website = 1
    case translation
    case feedback

    var url: URL {
      switch self {
      case .website: URL(string: "https://clairbrowser.com/")!
      case .translation: URL(string: "https://crowdin.com/project/clairbrowser")!
      case .feedback: URL(string: "https://github.com/clairbrowser/clair/issues/new/choose")!
      }
    }

    var title: String {
      switch self {
      case .website:
        String(localized: "Visit Website", bundle: #bundle, comment: "Help menu item. Opens Clair's website.")
      case .translation:
        String(
          localized: "Improve Translation", bundle: #bundle,
          comment: "Help menu item. Opens Clair's project on Crowdin, where people translate Clair.")
      case .feedback:
        String(
          localized: "Send Feedback", bundle: #bundle,
          comment: "Help menu item. Opens the page on GitHub for reporting a problem or suggesting an idea.")
      }
    }
  }

  let host: any ClairHost

  private(set) var items: [Link: NSMenuItem] = [:]

  init(host: any ClairHost) {
    self.host = host
  }

  /// Adds the links to the end of the Help menu, once.
  @discardableResult
  func install(in helpMenu: NSMenu?) -> Bool {
    guard let helpMenu, items.isEmpty else { return false }
    for link in Link.allCases {
      let item = NSMenuItem(title: link.title, action: #selector(choose(_:)), keyEquivalent: "")
      item.target = self
      item.tag = Self.baseTag + link.rawValue
      items[link] = item
      helpMenu.addItem(item)
    }
    return true
  }

  @objc func choose(_ sender: NSMenuItem) {
    guard let link = Link(rawValue: sender.tag - Self.baseTag) else { return }
    host.open(link.url)
  }
}
