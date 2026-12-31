// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// ClairUI.framework's principal class (`NSPrincipalClass`): the entry point
/// Chromium calls once it has built the main menu (`ClairHost.h`).
@objc(ClairUIMain)
final class ClairUIMain: NSObject, ClairUIEntryPoint {
  static func start(host: any ClairHost) {
    NativeLayer.start(host: host)
  }

  static func window(for browser: any ClairBrowser) -> any ClairWindow {
    BrowserWindowController(browser: browser)
  }

  /// Shows onboarding's window, or brings it forward.
  static func showOnboarding() {
    NativeLayer.current?.showOnboarding()
  }

  /// A page's favicon for an item of Chromium's Bookmarks and History menus,
  /// as in Clair's own.
  static func menuImage(for favicon: NSImage) -> NSImage {
    HistoryMenuBuilder.icon(.favicon(favicon))
  }

  /// Clair's wording that the engine shows or stores, from the catalog like
  /// every other string. The engine has the same English, which it uses when
  /// this answers with an empty string.
  static func text(for text: EngineText, name: String?) -> String {
    switch text {
    case .bookmarkThisPage:
      String(
        localized: "Bookmark This Page…", bundle: #bundle,
        comment: "Bookmarks menu item. Bookmarks the page of the active tab and opens the bookmark dialog.")
    case .editBookmark:
      String(
        localized: "Edit Bookmark…", bundle: #bundle,
        comment:
          "Bookmarks menu item, in place of Bookmark This Page… while the active tab's page is bookmarked. Opens the bookmark dialog.")
    case .firstSpaceName:
      String(
        localized: "Home", bundle: #bundle,
        comment: "The name Clair gives the first Space of a new installation. The user can rename it.")
    case .pointerHidden:
      String(
        localized: "Your cursor is hidden. Press |esc| to show cursor.", bundle: #bundle,
        comment:
          "Notice shown while a web page hides the pointer. Keep |esc| exactly as it is, bars included: it is drawn as the Escape key.")
    case .extensionIsMalware:
      String(
        localized: "“\(name ?? "")” contains malware, so Clair turned it off for your safety.", bundle: #bundle,
        comment: "Alert shown when one extension was turned off as malware. The placeholder is the extension's name.")
    case .extensionsAreMalware:
      String(
        localized: "These extensions contain malware, so Clair turned them off for your safety.", bundle: #bundle,
        comment: "Alert shown when several extensions were turned off as malware. Their names are listed under it.")
    @unknown default:
      ""
    }
  }
}
