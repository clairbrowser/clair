// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the sidebar asks the window to do.
@MainActor
protocol SidebarActions: SpaceActions, PinActions, SplitActions {
  // Tabs.
  func activate(tab: TabID)
  func close(tab: TabID)
  func closeTabs(below tab: TabID)
  func duplicate(tab: TabID)
  func setMuted(_ muted: Bool, tab: TabID)
  func copyLink(of tab: TabID)
  func move(tab: TabID, to index: Int)
  func newTab()
  // The top row and the URL field.
  func goBack()
  func goForward()
  /// Starts the back or forward history menu, or nil when the tab can't go
  /// that way (arc-navigation-feedback design D3).
  func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder?
  func reloadOrStop()
  /// Reload or Stop in an unfocused pane's header, for its own page, which
  /// it focuses (add-split-view D9).
  func reloadOrStop(pane tabID: TabID)
  func reloadButtonHovered(_ hovering: Bool)
  func toggleSidebar()
  /// A double-click on the top row's empty space, as on a title bar.
  func titleBarDoubleClicked()
  func editURL()
  func copyURL()
  /// Copies `tabID`'s URL: a pane's, from its header.
  func copyURL(of tabID: TabID)
  func showSiteControls(indicator: TabIndicators)
  func openInNewTab(_ url: URL)
  // Extensions and downloads.
  func runExtension(_ extensionID: String, pinned: Bool)
  func setExtension(_ extensionID: String, pinned: Bool)
  func contextMenu(forExtension extensionID: String) -> NSMenu?
  func openDownload(_ downloadID: String)
  func showDownloadInFinder(_ downloadID: String)
  func cancelDownload(_ downloadID: String)
  func resumeDownload(_ downloadID: String)
  func keepDownload(_ downloadID: String)
  func discardDownload(_ downloadID: String)
  func downloadsListOpened()
  func openDownloadsPage()
  // Where the controls are, for Chromium's bubbles.
  func controlFramesChanged(_ frames: [AnchorControl: CGRect])
  /// The toolbar's controls, in its own coordinate space (add-page-toolbar
  /// D6).
  func toolbarControlFramesChanged(_ frames: [AnchorControl: CGRect], pane: Int)
  /// Shows or hides the toolbar in every window (add-page-toolbar D8).
  func setToolbarShown(_ shown: Bool)
  // The update banner (add-update-banners).
  /// The banner's Restart and Update, with no version alert (D2).
  func restartToUpdate()
  /// Closes "Update Complete!" in every window (D3).
  func closeUpdateComplete()
  /// Opens the running version's release page and closes the card (D6).
  func updateWhatsNewChosen()
}
