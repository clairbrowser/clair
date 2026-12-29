// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// Where a finished download's file is, as the downloads list last looked. The list
/// leaves out one whose file is gone.
enum DownloadFile: Equatable {
  case at(URL)
  /// Deleted, or in the Trash.
  case gone
}

/// What the downloads list shows, what it says about a download, and what its
/// row offers.
enum DownloadsLogic {
  /// The list shows the newest downloads, at most this many.
  static let maximumRows = 4
  /// A time left past this is no estimate: a stalled download's grows without
  /// end.
  static let longestTimeLeft: TimeInterval = 365 * 24 * 3600

  /// The list's rows in a sidebar with room for `room` of them: the newest
  /// downloads, the newest last, nearest the button. `downloads` has the newest
  /// first.
  static func listed(_ downloads: [any ClairDownload], room: Int = maximumRows) -> [any ClairDownload] {
    downloads.prefix(max(1, min(room, maximumRows))).reversed()
  }

  /// How many rows, each `Metrics.DownloadsList.rowHeight` tall and `spacing`
  /// apart, fit in `height`: one at least.
  static func rows(fitting height: CGFloat) -> Int {
    typealias M = Metrics.DownloadsList
    return max(1, min(maximumRows, Int(((height + M.spacing) / (M.rowHeight + M.spacing)).rounded(.down))))
  }

  /// What stands at a row's leading end.
  enum Picture: Equatable {
    /// The file.
    case file
    /// How far a running download has got, from 0 to 1: 0 while its size isn't
    /// known.
    case progress(Double)
    /// A cancelled or failed download has no file.
    case none
  }

  static func picture(of download: any ClairDownload) -> Picture {
    switch download.state {
    case .inProgress, .paused:
      guard download.totalBytes > 0 else { return .progress(0) }
      return .progress(min(1, max(0, Double(download.receivedBytes) / Double(download.totalBytes))))
    case .complete: return .file
    default: return .none
    }
  }

  /// What a row offers at its trailing end.
  enum Control: Equatable {
    case cancel
    case retry
    case showInFinder
    case none
  }

  static func control(for download: any ClairDownload) -> Control {
    switch download.state {
    case .inProgress, .paused: return .cancel
    case .interrupted where download.canResume: return .retry
    case .complete: return .showInFinder
    default: return .none
    }
  }

  /// Whether the downloads button marks the download until the user has looked: it
  /// finished, or ended in a way the user didn't choose.
  static func isUnseen(_ download: any ClairDownload) -> Bool {
    (download.state == .complete || download.state == .interrupted) && !download.isSeen
  }

  /// The line under the file's name, at `now`.
  static func status(for download: any ClairDownload, now: Date = .now) -> String {
    switch download.state {
    case .inProgress:
      guard download.totalBytes > 0 else {
        return String(
          localized: "Downloading…", bundle: #bundle,
          comment: "Status of a download in the sidebar's downloads list while its size isn't known yet.")
      }
      let (received, total) = sizes(received: download.receivedBytes, total: download.totalBytes)
      guard let left = timeLeft(download.timeLeft) else {
        return String(
          localized: "\(received)/\(total)", bundle: #bundle,
          comment: """
            Status of a running download in the sidebar's downloads list. The first placeholder is the amount \
            downloaded, without its unit, and the second the file's size with it, such as 4.7/24.0 MB.
            """)
      }
      return String(
        localized: "\(received)/\(total) · \(left)", bundle: #bundle,
        comment: """
          Status of a running download in the sidebar's downloads list. The first placeholder is the amount \
          downloaded, without its unit, the second the file's size with it, and the third the time left, such as \
          4.7/24.0 MB · 12s.
          """)
    case .paused:
      return String(
        localized: "Paused", bundle: #bundle,
        comment: "Status of a paused download in the sidebar's downloads list.")
    case .complete:
      guard let finished = download.finishedAt else {
        return ByteCountFormatter.string(fromByteCount: download.totalBytes, countStyle: .file)
      }
      let formatter = RelativeDateTimeFormatter()
      formatter.unitsStyle = .full
      // A second at least: at none, it would say "in 0 seconds".
      return formatter.localizedString(fromTimeInterval: min(-1, finished.timeIntervalSince(now)))
    case .cancelled:
      return String(
        localized: "Cancelled", bundle: #bundle,
        comment: "Status of a download the user cancelled, in the sidebar's downloads list.")
    case .interrupted: return download.failureText ?? reason(for: download.failure)
    @unknown default: return ""
    }
  }

  /// Why a download failed, in a few words, for what Chromium has none that fit.
  private static func reason(for failure: DownloadFailure) -> String {
    switch failure {
    case .noConnection:
      String(
        localized: "No connection", bundle: #bundle,
        comment: "Status of a download in the sidebar's downloads list that failed as the Mac went offline.")
    case .fileNotAvailable:
      String(
        localized: "File not available", bundle: #bundle,
        comment: "Status of a download in the sidebar's downloads list whose file the website doesn't have.")
    case .cancelledByExtension:
      String(
        localized: "Cancelled by an extension", bundle: #bundle,
        comment: "Status of a download in the sidebar's downloads list that a browser extension cancelled.")
    case .other: failed
    @unknown default: failed
    }
  }

  private static var failed: String {
    String(
      localized: "Failed", bundle: #bundle,
      comment: "Status of a download in the sidebar's downloads list that failed for no reason worth naming.")
  }

  /// How much has arrived and the whole size, both in the unit that suits the
  /// size, which the second alone names: "4.7" and "24.0 MB".
  static func sizes(received: Int64, total: Int64) -> (received: String, total: String) {
    let units: [(ByteCountFormatter.Units, Double)] = [
      (.useBytes, 1), (.useKB, 1e3), (.useMB, 1e6), (.useGB, 1e9), (.useTB, 1e12),
    ]
    // The next unit from where this one would round up to 1000.
    let unit = units.last { Double(total) >= $0.1 * 0.9995 }?.0 ?? .useBytes
    let formatter = ByteCountFormatter()
    formatter.countStyle = .file
    formatter.allowedUnits = unit
    formatter.allowsNonnumericFormatting = false
    formatter.zeroPadsFractionDigits = true
    let whole = formatter.string(fromByteCount: total)
    formatter.includesUnit = false
    return (formatter.string(fromByteCount: min(received, total)), whole)
  }

  /// The time left as "12s" or "1m 5s", rounded up, so that a running download
  /// never has none; nil while there's no estimate.
  static func timeLeft(_ seconds: TimeInterval) -> String? {
    guard seconds >= 0, seconds < longestTimeLeft else { return nil }
    return Duration.seconds(max(1, seconds.rounded(.up))).formatted(
      .units(allowed: [.days, .hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
  }

  /// Where the downloads button takes the user while there's no latest file to
  /// show: the profile's download folder, or the user's own Downloads for a
  /// profile that asks where to save each file, or has no folder.
  static func folder(directory: URL?, asksWhereToSave: Bool) -> URL {
    if let directory, !asksWhereToSave { return directory }
    return .downloadsDirectory
  }
}
