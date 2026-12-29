// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import UniformTypeIdentifiers

/// What a row of the downloads list offers in its context menu, and VoiceOver as the
/// row's actions.
enum DownloadMenu {
  enum Item: Equatable {
    case open(Kind), copy(Kind), showInFinder, removeFromList, moveToTrash, cancel, keep, delete
  }

  /// What Open and Copy call the file, by its extension.
  enum Kind: Equatable {
    case image, diskImage, pdf, movie, audio, zip, archive
    /// Any other, by its extension.
    case other(String)
    /// A file with no extension.
    case file

    init(_ file: URL) {
      // The first that fits: a disk image and a zip file are archives too.
      let kinds: [(UTType, Kind)] = [
        (.image, .image), (.diskImage, .diskImage), (.pdf, .pdf), (.movie, .movie), (.audio, .audio), (.zip, .zip),
        (.archive, .archive),
      ]
      let fileExtension = file.pathExtension
      let type = UTType(filenameExtension: fileExtension)
      self =
        kinds.first { type?.conforms(to: $0.0) == true }?.1 ?? (fileExtension.isEmpty ? .file : .other(fileExtension))
    }
  }

  /// The menu's groups, with a divider between each. `file` is where the download's
  /// file is now, or a running one's partial file: with none, a finished download
  /// has no menu.
  static func groups(for download: any ClairDownload, file: URL?) -> [[Item]] {
    if download.needsDecision { return [[.keep, .delete]] }
    switch download.state {
    case .inProgress, .paused: return (file == nil ? [] : [[.showInFinder]]) + [[.cancel]]
    case .complete:
      guard let file else { return [] }
      let kind = Kind(file)
      return [[.open(kind), .copy(kind), .showInFinder], [.removeFromList, .moveToTrash]]
    default: return [[.removeFromList]]
    }
  }
}

extension DownloadMenu.Item {
  var title: String {
    switch self {
    case .open(let kind): Self.openTitle(kind)
    case .copy(let kind): Self.copyTitle(kind)
    case .showInFinder: RowSymbolButton.Symbol.showInFinder.help
    case .removeFromList:
      String(
        localized: "Remove from List", bundle: #bundle,
        comment: """
          Menu item of a download that has ended, in the sidebar's downloads list. Takes it off the list and out of the \
          history, and leaves a downloaded file where it is.
          """)
    case .moveToTrash:
      String(
        localized: "Move to Trash", bundle: #bundle,
        comment: "Menu item of a finished download in the sidebar's downloads list. Moves its file to the Trash.")
    case .cancel:
      String(
        localized: "Cancel Download", bundle: #bundle,
        comment: "Menu item of a running or paused download in the sidebar's downloads list. Stops it.")
    case .keep: RowSymbolButton.Symbol.keep.help
    case .delete: RowSymbolButton.Symbol.delete.help
    }
  }

  private static func openTitle(_ kind: DownloadMenu.Kind) -> String {
    switch kind {
    case .image:
      String(
        localized: "Open Image", bundle: #bundle,
        comment: "Menu item of a finished download, an image, in the sidebar's downloads list. Opens it.")
    case .diskImage:
      String(
        localized: "Open Disk Image", bundle: #bundle,
        comment: "Menu item of a finished download, a disk image, in the sidebar's downloads list. Opens it.")
    case .pdf:
      String(
        localized: "Open PDF", bundle: #bundle,
        comment: "Menu item of a finished download, a PDF, in the sidebar's downloads list. Opens it.")
    case .movie:
      String(
        localized: "Open Movie", bundle: #bundle,
        comment: "Menu item of a finished download, a movie, in the sidebar's downloads list. Opens it.")
    case .audio:
      String(
        localized: "Open Audio", bundle: #bundle,
        comment: "Menu item of a finished download, a sound or a song, in the sidebar's downloads list. Opens it.")
    case .zip:
      String(
        localized: "Open Zip Archive", bundle: #bundle,
        comment: "Menu item of a finished download, a zip archive, in the sidebar's downloads list. Opens it.")
    case .archive:
      String(
        localized: "Open Archive", bundle: #bundle,
        comment: "Menu item of a finished download, another archive, in the sidebar's downloads list. Opens it.")
    case .other(let fileExtension):
      String(
        localized: "Open \(fileExtension)", bundle: #bundle,
        comment: """
          Menu item of a finished download in the sidebar's downloads list. Opens it. The placeholder is the \
          file's extension as it's written, such as txt.
          """)
    case .file:
      String(
        localized: "Open File", bundle: #bundle,
        comment: """
          Menu item of a finished download in the sidebar's downloads list, a file whose name has no extension. \
          Opens it.
          """)
    }
  }

  private static func copyTitle(_ kind: DownloadMenu.Kind) -> String {
    switch kind {
    case .image:
      String(
        localized: "Copy Image", bundle: #bundle,
        comment: "Menu item of a finished download, an image, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .diskImage:
      String(
        localized: "Copy Disk Image", bundle: #bundle,
        comment: "Menu item of a finished download, a disk image, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .pdf:
      String(
        localized: "Copy PDF", bundle: #bundle,
        comment: "Menu item of a finished download, a PDF, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .movie:
      String(
        localized: "Copy Movie", bundle: #bundle,
        comment: "Menu item of a finished download, a movie, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .audio:
      String(
        localized: "Copy Audio", bundle: #bundle,
        comment: "Menu item of a finished download, a sound or a song, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .zip:
      String(
        localized: "Copy Zip Archive", bundle: #bundle,
        comment: "Menu item of a finished download, a zip archive, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .archive:
      String(
        localized: "Copy Archive", bundle: #bundle,
        comment: "Menu item of a finished download, another archive, in the sidebar's downloads list. Puts the file on the pasteboard.")
    case .other(let fileExtension):
      String(
        localized: "Copy \(fileExtension)", bundle: #bundle,
        comment: """
          Menu item of a finished download in the sidebar's downloads list. Puts the file on the pasteboard. The placeholder is the \
          file's extension as it's written, such as txt.
          """)
    case .file:
      String(
        localized: "Copy File", bundle: #bundle,
        comment: """
          Menu item of a finished download in the sidebar's downloads list, a file whose name has no extension. \
          Puts the file on the pasteboard.
          """)
    }
  }
}
