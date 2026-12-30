// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Opens a page in another app: the workspace, or a test's stand-in.
@MainActor
protocol PageOpener {
  func open(_ url: URL, inApp bundleID: String)
}

/// The workspace, which brings the app forward.
struct WorkspacePageOpener: PageOpener {
  func open(_ url: URL, inApp bundleID: String) {
    guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
      NativeLayer.logger.error("No app has the bundle ID \(bundleID)")
      return
    }
    NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
  }
}

/// Shows the protected media message as the active tab arrives at a known
/// service or its page fails to play protected media, and what its buttons do.
extension BrowserWindowController {
  static let safariBundleID = "com.apple.Safari"
  static let protectedMediaNoticeID = "clair.protectedMediaNotice"

  /// Follows the active tab's page. A window that isn't on the screen yet, as
  /// at launch, waits for it, and is asked again as it becomes key.
  func followProtectedMedia() {
    let tab = model.activeTab
    let url = tab?.url
    _ = model.isWindowKey
    let isOff = model.protectedMedia.isOff(for: url)
    _ = model.protectedMedia.attempts
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      let media = self.model.protectedMedia
      // The balloon and the notice go with the page they're about, or as its
      // site is turned off, in another window too.
      @MainActor func stays(_ message: ProtectedMediaMessage) -> Bool {
        ProtectedMediaLogic.stays(
          message, tabID: tab?.tabID ?? ClairTabIDNone, site: media.site(for: url),
          service: media.sites.entry(for: url)?.service, isOff: isOff)
      }
      if case .protectedMedia(let message) = self.model.siteControlsPopover, !stays(message) {
        self.model.siteControlsPopover = nil
      }
      if let message = self.protectedMediaNotice, !stays(message) {
        self.protectedMediaNotice = nil
        if self.model.notice.notice?.identifier == Self.protectedMediaNoticeID { self.model.notice.hide() }
      }
      guard let tab, self.browserWindow.isVisible, let message = media.activeTabShows(url, in: tab.tabID)
      else { return }
      self.showProtectedMedia(message)
    }
  }

  private func showProtectedMedia(_ message: ProtectedMediaMessage) {
    if let place = siteControlsPlace {
      model.siteControlsPopoverPlace = place
      model.siteControlsPopover = .protectedMedia(message)
      return
    }
    protectedMediaNotice = message
    model.notice.show(
      Notice(
        text: ProtectedMediaView.title,
        action: NoticeAction(title: ProtectedMediaView.openInSafari, identifier: "clair.openInSafari") { [weak self] in
          self?.model.notice.hide()
          self?.openInSafari(message.tabID)
        }, stays: true, identifier: Self.protectedMediaNoticeID))
  }

  /// The site-controls button of the active tab's page that can show now, if
  /// any: its header's, unless the header is hidden or too narrow for it, or
  /// the sidebar's.
  private var siteControlsPlace: SiteControlsPopoverPlace? {
    let header = focusedToolbar
    let inHeader = header.controlFrames()[.siteControls] != nil
    let sidebar = model.sidebar
    return ProtectedMediaLogic.place(
      header: inHeader ? PageHeaderView.siteControlsPlace(for: header.slot) : nil,
      sidebarShowsButton: model.sidebarShowsURLField && !model.isPageFullscreen
        && (sidebar.isShownInPlace || sidebar.isRevealed))
  }

  func openInSafari(_ tabID: TabID) {
    guard let url = model.allTabs.first(where: { $0.tabID == tabID })?.url, ProtectedMediaSites.webHost(of: url) != nil
    else { return }
    pageOpener.open(url, inApp: Self.safariBundleID)
  }
}
