// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The Help menu's links (add-help-menu-links D3, `help-menu`).
@MainActor
struct HelpMenuTests {
  let host = FakeHost()

  /// help-menu, "Help menu items".
  @Test func itAddsTheLinksInOrder() {
    let help = NSMenu(title: "Help")
    let menu = HelpMenu(host: host)
    #expect(menu.install(in: help))
    #expect(help.items.map(\.title) == ["Visit Website", "Improve Translation", "Send Feedback"])
    #expect(help.items.allSatisfy { $0.keyEquivalent.isEmpty })
    #expect(!menu.install(in: help))
    #expect(help.numberOfItems == 3)
  }

  @Test func withoutAHelpMenuItAddsNothing() {
    let menu = HelpMenu(host: host)
    #expect(!menu.install(in: nil))
    #expect(menu.items.isEmpty)
  }

  /// help-menu, "Visit Website", "Improve Translation" and "Send Feedback":
  /// each opens its page through the host, which needs no window.
  @Test func eachLinkOpensItsPage() throws {
    let help = NSMenu(title: "Help")
    let menu = HelpMenu(host: host)
    menu.install(in: help)
    for link in HelpMenu.Link.allCases {
      let item = try #require(menu.items[link])
      #expect(item.isEnabled && item.target === menu)
      menu.choose(item)
    }
    #expect(
      host.openedURLs.map(\.absoluteString) == [
        "https://clairbrowser.com/",
        "https://crowdin.com/project/clairbrowser",
        "https://github.com/clairbrowser/clair/issues/new/choose",
      ])
  }
}
