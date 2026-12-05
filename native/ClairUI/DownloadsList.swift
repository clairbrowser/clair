// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// Recent downloads, with their actions, in the popover that hangs from the
/// sidebar's downloads button. It stays SwiftUI (migrate-sidebar-to-appkit
/// D14).
struct DownloadsList: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if model.downloads.isEmpty {
        Text(
          "No recent downloads", bundle: #bundle,
          comment: "Shown in the popover of the sidebar's downloads button while there are no downloads."
        )
        .foregroundStyle(.secondary)
      } else {
        ForEach(model.downloads.prefix(8), id: \.downloadID) { download in
          DownloadRow(download: download, actions: actions)
        }
      }
      Divider()
      Button(
        String(
          localized: "Show All Downloads", bundle: #bundle,
          comment: "Button at the bottom of the sidebar's downloads popover. Opens the downloads page.")
      ) { actions?.openDownloadsPage() }
      .buttonStyle(.plain)
      .foregroundStyle(Color.accentColor)
    }
    .padding(12)
    .frame(width: 300)
  }
}

struct DownloadRow: View {
  let download: any ClairDownload
  weak var actions: (any SidebarActions)?

  var status: String {
    switch download.state {
    case .inProgress:
      if download.totalBytes > 0 {
        let format = ByteCountFormatter()
        let received = format.string(fromByteCount: download.receivedBytes)
        let total = format.string(fromByteCount: download.totalBytes)
        return String(
          localized: "\(received) of \(total)", bundle: #bundle,
          comment: """
            Status of a download in the sidebar's downloads popover. The placeholders are the amount downloaded \
            and the file's size, such as 1.2 MB and 4.5 MB.
            """)
      }
      return String(
        localized: "Downloading…", bundle: #bundle,
        comment: "Status of a download in the sidebar's downloads popover while its size isn't known yet.")
    case .paused:
      return String(
        localized: "Paused", bundle: #bundle,
        comment: "Status of a paused download in the sidebar's downloads popover.")
    case .complete: return ByteCountFormatter.string(fromByteCount: download.totalBytes, countStyle: .file)
    case .cancelled:
      return String(
        localized: "Cancelled", bundle: #bundle,
        comment: "Status of a cancelled download in the sidebar's downloads popover.")
    case .interrupted:
      return String(
        localized: "Failed", bundle: #bundle,
        comment: "Status of a failed download in the sidebar's downloads popover.")
    @unknown default: return ""
    }
  }

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: download.needsDecision ? "exclamationmark.triangle.fill" : "doc")
        .foregroundStyle(download.needsDecision ? Color.orange : Color.secondary)
      VStack(alignment: .leading, spacing: 2) {
        Text(download.fileName).lineLimit(1).truncationMode(.middle)
        Text(download.warningText ?? status).font(.caption).foregroundStyle(.secondary)
        if download.state == .inProgress, download.totalBytes > 0 {
          ProgressView(value: Double(download.receivedBytes), total: Double(download.totalBytes))
        }
      }
      Spacer(minLength: 0)
      if download.needsDecision {
        Button(
          String(
            localized: "Keep", bundle: #bundle,
            comment: "Button on a download Clair warns about, in the sidebar's downloads popover. Keeps the file.")
        ) { actions?.keepDownload(download.downloadID) }
        Button(
          String(
            localized: "Delete", bundle: #bundle,
            comment: "Button or menu item that deletes the thing it's on, after confirming where the dialog says so.")
        ) { actions?.discardDownload(download.downloadID) }
      } else {
        switch download.state {
        case .inProgress, .paused:
          Button { actions?.cancelDownload(download.downloadID) } label: { Image(systemName: "xmark.circle") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Cancel", bundle: #bundle,
                comment: "Tooltip of the button that cancels a download in the sidebar's downloads list."))
        case .interrupted where download.canResume:
          Button { actions?.resumeDownload(download.downloadID) } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Retry", bundle: #bundle,
                comment: "Tooltip of the button on a failed download, in the sidebar's downloads popover. Resumes it."))
        case .complete:
          Button { actions?.showDownloadInFinder(download.downloadID) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Show in Finder", bundle: #bundle,
                comment: "Tooltip of the button on a finished download, in the sidebar's downloads popover."))
        default:
          EmptyView()
        }
      }
    }
    .contentShape(Rectangle())
    .onTapGesture {
      if download.state == .complete {
        actions?.openDownload(download.downloadID)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("clair.downloadRow")
  }
}

extension DownloadsList {
  /// The popover's content, sized to fit it.
  static func controller(model: BrowserWindowModel, actions: (any SidebarActions)?) -> NSViewController {
    let controller = NSHostingController(rootView: DownloadsList(model: model, actions: actions))
    controller.sizingOptions = .preferredContentSize
    return controller
  }
}
