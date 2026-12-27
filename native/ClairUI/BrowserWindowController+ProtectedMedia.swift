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
    let offSites = model.protectedMedia.offSites
    _ = model.protectedMedia.attempts
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      let media = self.model.protectedMedia
      if case .protectedMedia(let message) = self.model.siteControlsPopover,
        !ProtectedMediaLogic.stays(
          message, tabID: tab?.tabID ?? ClairTabIDNone, site: media.site(for: url),
          service: media.sites.entry(for: url)?.service, isOff: isOff)
      {
        self.model.siteControlsPopover = nil
      }
      // Turned off meanwhile, in another window.
      if let site = self.protectedMediaNoticeSite, offSites.contains(site),
        self.model.notice.notice?.identifier == Self.protectedMediaNoticeID
      {
        self.model.notice.hide()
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
    protectedMediaNoticeSite = message.site
    model.notice.show(
      Notice(
        text: ProtectedMediaView.title,
        action: NoticeAction(title: ProtectedMediaView.openInSafari, identifier: "clair.openInSafari") { [weak self] in
          self?.model.notice.hide()
          self?.openInSafari(message.tabID)
        }, identifier: Self.protectedMediaNoticeID))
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
      sidebarShowsButton: model.sidebarShowsControls && !model.isPageFullscreen
        && (sidebar.isShownInPlace || sidebar.isRevealed))
  }

  func openInSafari(_ tabID: TabID) {
    guard let url = model.allTabs.first(where: { $0.tabID == tabID })?.url, ProtectedMediaSites.webHost(of: url) != nil
    else { return }
    pageOpener.open(url, inApp: Self.safariBundleID)
  }
}
