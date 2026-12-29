// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What shows files and folders in Finder; tests have their own.
protocol FinderOpener {
  /// Selects the file in a window of its folder.
  func reveal(_ file: URL)
  func open(folder: URL)
}

struct WorkspaceFinderOpener: FinderOpener {
  func reveal(_ file: URL) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
  func open(folder: URL) { NSWorkspace.shared.open(folder) }
}

/// The downloads button, its list and what lands on it.
extension BrowserWindowController {
  func downloadsDidChange(_ downloads: [any ClairDownload], progress: DownloadProgress) {
    model.setDownloads(downloads, progress: progress)
  }

  func downloadDidStart(_ downloadID: String, fromPage: Bool) {
    downloadFlights.downloadStarted(fromPage: fromPage)
  }

  /// What a download lands on: the downloads button while the sidebar shows it, in
  /// place or revealed.
  var downloadLanding: DownloadLanding {
    .resolve(
      buttonFrame: controlFrames[.downloads].map { sidebar.view.convert($0, to: nil) },
      sidebarShows: model.sidebar.isShownInPlace || model.sidebar.isRevealed, pageFullscreen: model.isPageFullscreen)
  }

  /// The tip on the downloads button, for the first download that lands on it.
  func showDownloadsTip() {
    guard let button = sidebar.sidebarView.downloadsButton else { return }
    downloadsTip.show(on: button, model: model)
  }

  func hasLatestDownload() -> Bool { browser?.latestDownloadedFile() != nil }

  func showLatestDownload() {
    if let file = browser?.latestDownloadedFile() {
      finder.reveal(file)
      return
    }
    let finder = finder
    // A guest window's profile isn't one of the host's: the user's own folder.
    guard let profileID = model.profileID else {
      finder.open(folder: DownloadsLogic.folder(directory: nil, asksWhereToSave: false))
      return
    }
    model.spaces.downloadSettings(ofProfile: profileID) { directory, asks in
      finder.open(folder: DownloadsLogic.folder(directory: directory, asksWhereToSave: asks))
    }
  }

  func downloadedFile(_ downloadID: String) -> URL? { browser?.file(ofDownload: downloadID) }
  func openDownload(_ downloadID: String) { browser?.openDownload(downloadID) }
  func showDownloadInFinder(_ downloadID: String) { browser?.showDownloadInFinder(downloadID) }
  func cancelDownload(_ downloadID: String) { browser?.cancelDownload(downloadID) }
  func resumeDownload(_ downloadID: String) { browser?.resumeDownload(downloadID) }
  func keepDownload(_ downloadID: String) { browser?.keepDownload(downloadID) }
  func discardDownload(_ downloadID: String) { browser?.discardDownload(downloadID) }
  func downloadsListOpened() { browser?.markDownloadsSeen() }
}
