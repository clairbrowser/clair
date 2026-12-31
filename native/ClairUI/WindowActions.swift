// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the window's views ask its controller to do: the sidebar, the page's
/// headers and the popovers they open.
@MainActor
protocol WindowActions: SpaceActions, PinActions, SplitActions {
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
  /// Opens the page back or forward goes to in a new tab, leaving the tab
  /// where it is.
  func openNearestPage(_ direction: HistoryDirection, _ disposition: OpenDisposition)
  /// Starts the back or forward history menu, or nil when the tab can't go
  /// that way.
  func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder?
  func reloadOrStop()
  /// Reload or Stop in an unfocused pane's header, for its own page, which
  /// it focuses.
  func reloadOrStop(pane tabID: TabID)
  func reloadButtonHovered(_ hovering: Bool)
  func toggleSidebar()
  /// A double-click on the top row's empty space, as on a title bar.
  func titleBarDoubleClicked()
  func editURL()
  /// Edits the URL of the developer bar in `slot`, whose pane is focused, in
  /// the bar.
  func editAddress(in slot: PageHeaderSlot)
  func copyURL()
  /// Copies `tabID`'s URL: a pane's, from its header.
  func copyURL(of tabID: TabID)
  func showSiteControls(indicator: TabIndicators)
  /// Opens page info from the developer bar's site info button.
  func showSiteInfo()
  /// Opens the active tab's DevTools on `panel`, or closes it.
  func toggleDevTools(_ panel: DevToolsPanel)
  /// Takes a picture of `tabID`'s whole page and opens it in Preview.
  func captureFullPage(of tabID: TabID)
  /// Blocks ads and trackers on `site`, the active tab's page's, or stops, and
  /// reloads the tab to show it.
  func setContentBlocked(_ blocked: Bool, site: String)
  func openInNewTab(_ url: URL)
  /// Opens the page `tabID` shows in Safari, leaving the tab as it is.
  func openInSafari(_ tabID: TabID)
  // Extensions and downloads.
  func runExtension(_ extensionID: String, pinned: Bool)
  func setExtension(_ extensionID: String, pinned: Bool)
  func contextMenu(forExtension extensionID: String) -> NSMenu?
  /// Whether a download's file is still there for the downloads button to show. It
  /// looks at the disk.
  func hasLatestDownload() -> Bool
  /// The downloads button's click: the newest download's file that's still there, in
  /// Finder, or the download folder.
  func showLatestDownload()
  func openDownload(_ downloadID: String)
  func copyDownload(_ downloadID: String)
  func showDownloadInFinder(_ downloadID: String)
  func trashDownload(_ downloadID: String)
  func cancelDownload(_ downloadID: String)
  func resumeDownload(_ downloadID: String)
  /// Takes a download that has ended off the list and out of the history: a finished
  /// one's file stays.
  func discardDownload(_ downloadID: String)
  func downloadsListOpened()
  /// The footer's plus button's press, which opens its menu and chooses in
  /// it.
  func plusMenuPress(_ press: IconButton.Press, on button: NSView)
  /// Shows or hides the toolbar in every window.
  func setToolbarShown(_ shown: Bool)
  /// Shows the page's full URL in every window's toolbar, or only its host.
  func setFullURLShown(_ shown: Bool)
  // The media player's cards.
  /// Resumes or pauses the media of a card's tab.
  func setMediaPlaying(_ playing: Bool, tab: TabID)
  /// Asks the page of a card's tab for its next or previous track.
  func changeMediaTrack(toNext next: Bool, tab: TabID)
  func setMediaMuted(_ muted: Bool, tab: TabID)
  /// Selects a card's tab, showing its Space.
  func showMediaTab(_ tab: TabID)
  /// A card's close button.
  func dismissMediaPlayer(of tab: TabID)
  // The update banner.
  /// The banner's Restart and Update, with no version alert.
  func restartToUpdate()
  /// Closes "Update Complete!" in every window.
  func closeUpdateComplete()
  /// Opens the running version's release page and closes the card.
  func updateWhatsNewChosen()
}
