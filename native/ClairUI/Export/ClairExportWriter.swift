// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// Writes an export's files and its .zip (data-export).
nonisolated enum ClairExportWriter {
  enum Error: Swift.Error {
    case zipFailed
  }

  /// Writes the export's contents into `folder`, moving the files the engine
  /// wrote for the snapshot.
  static func write(
    _ snapshot: ExportSnapshot, settings: ClairSettings, clairVersion: String?, into folder: URL
  ) throws {
    let folders = ClairExport.folderNames(for: snapshot.profiles.map(\.name))
    let folderOf = Dictionary(
      zip(snapshot.profiles.map(\.id), folders), uniquingKeysWith: { first, _ in first })
    let export = ClairExport(
      clairVersion: clairVersion,
      profiles: zip(snapshot.profiles, folders).map { profile, folder in
        ClairExport.Profile(
          name: profile.name, folder: folder,
          spaces: profile.spaces.map {
            ClairExport.Space(name: $0.name, icon: $0.icon, position: $0.position, pinned: $0.pinned, today: $0.today)
          },
          favorites: profile.favorites)
      },
      linkRules: snapshot.linkRules.compactMap { rule in
        folderOf[rule.profile].map {
          ClairExport.LinkRule(match: rule.match, text: rule.text, profile: $0, space: rule.space)
        }
      })
    try json(export).write(to: folder.appending(path: ClairExport.fileName))
    try json(settings).write(to: folder.appending(path: ClairExport.settingsName))
    for (profile, name) in zip(snapshot.profiles, folders) {
      let directory = folder.appending(path: name, directoryHint: .isDirectory)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      try Data(bookmarksHTML(profile.bookmarks).utf8).write(to: directory.appending(path: ClairExport.bookmarksName))
      try json(ClairExport.Extensions(extensions: profile.extensions))
        .write(to: directory.appending(path: ClairExport.extensionsName))
      if let history = profile.history {
        try FileManager.default.moveItem(
          at: URL(filePath: history), to: directory.appending(path: ClairExport.historyName))
      }
      if let icons = profile.iconFiles {
        for file in [ClairExport.iconListName, ClairExport.iconFolderName] {
          try FileManager.default.moveItem(
            at: URL(filePath: icons).appending(path: file), to: directory.appending(path: file))
        }
      }
    }
  }

  /// Readable JSON, for a user who looks inside.
  private static func json(_ value: some Encodable) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(value)
  }

  /// Bookmarks in Netscape's format, which every browser imports.
  static func bookmarksHTML(_ bookmarks: [ImportBookmark]) -> String {
    var lines = [
      "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
      "<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">",
      "<TITLE>Bookmarks</TITLE>",
      "<H1>Bookmarks</H1>",
    ]
    func list(_ items: [ImportBookmark], indent: String) {
      lines.append("\(indent)<DL><p>")
      for item in items {
        switch item {
        case .bookmark(let title, let url):
          lines.append("\(indent)    <DT><A HREF=\"\(escaped(url))\">\(escaped(title))</A>")
        case .folder(let name, let children):
          lines.append("\(indent)    <DT><H3>\(escaped(name))</H3>")
          list(children, indent: indent + "    ")
        }
      }
      lines.append("\(indent)</DL><p>")
    }
    list(bookmarks, indent: "")
    return lines.joined(separator: "\n") + "\n"
  }

  private static func escaped(_ text: String) -> String {
    text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
      .replacing("\"", with: "&quot;")
  }

  /// Zips `contents` into `file`, which only the user can read. It's made in
  /// `work`, the export's private folder, and takes its place once it's
  /// whole, so a failure leaves a file that was there as it was.
  static func archive(_ contents: URL, to file: URL, in work: URL) throws {
    let zip = work.appending(path: "export.zip")
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/ditto")
    process.arguments = ["-c", "-k", "--norsrc", "--noextattr", "--noqtn", contents.path, zip.path]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw Error.zipFailed }
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: zip.path)
    guard FileManager.default.fileExists(atPath: file.path) else {
      try FileManager.default.moveItem(at: zip, to: file)
      return
    }
    // On the file's own volume first, as replacing needs: a copy that doesn't
    // fit fails here, with the old file still in place.
    let staging = try FileManager.default.url(
      for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: file, create: true)
    defer { try? FileManager.default.removeItem(at: staging) }
    let staged = staging.appending(path: file.lastPathComponent)
    try FileManager.default.moveItem(at: zip, to: staged)
    _ = try FileManager.default.replaceItemAt(file, withItemAt: staged, options: .usingNewMetadataOnly)
  }
}
