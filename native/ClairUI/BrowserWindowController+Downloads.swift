// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What Finder shows and does with files; tests have their own.
protocol FinderOpener {
  /// Selects the file in a window of its folder.
  func reveal(_ file: URL)
  func open(folder: URL)
  /// Puts the file itself on the pasteboard, as Finder's Copy does.
  func copy(_ file: URL)
  /// Moves the file to the Trash, from where Finder can put it back.
  func trash(_ file: URL)
}

struct WorkspaceFinderOpener: FinderOpener {
  func reveal(_ file: URL) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
  func open(folder: URL) { NSWorkspace.shared.open(folder) }
  func copy(_ file: URL) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects([file as NSURL])
  }
  func trash(_ file: URL) { try? FileManager.default.trashItem(at: file, resultingItemURL: nil) }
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

  // A file that's gone since the list opened leaves it, and nothing else happens.
  func openDownload(_ downloadID: String) {
    if model.file(ofDownload: downloadID) != nil { browser?.openDownload(downloadID) }
  }
  func copyDownload(_ downloadID: String) {
    if let file = model.file(ofDownload: downloadID) { finder.copy(file) }
  }
  func showDownloadInFinder(_ downloadID: String) {
    if model.file(ofDownload: downloadID) != nil { browser?.showDownloadInFinder(downloadID) }
  }
  func trashDownload(_ downloadID: String) {
    guard let file = model.file(ofDownload: downloadID) else { return }
    finder.trash(file)
    _ = model.file(ofDownload: downloadID)
  }
  func cancelDownload(_ downloadID: String) { browser?.cancelDownload(downloadID) }
  func resumeDownload(_ downloadID: String) { browser?.resumeDownload(downloadID) }
  func keepDownload(_ downloadID: String) { browser?.keepDownload(downloadID) }
  func discardDownload(_ downloadID: String) { browser?.discardDownload(downloadID) }
  func downloadsListOpened() { browser?.markDownloadsSeen() }
}
