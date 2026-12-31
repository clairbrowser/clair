// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// A capture of a whole page that's running (`page-capture`), from the click to
/// the picture.
struct RunningPageCapture: Equatable {
  let id = UUID()
  let tabID: TabID
  /// The page as it was when the capture started, which covers it while the
  /// engine scrolls through it: none before the engine has copied it, or when
  /// that failed.
  var cover: NSImage?
}

/// The app's one capture at a time, which every window reads: a tab can go to
/// another window during its capture, and a picture takes hundreds of
/// megabytes while it's made.
@MainActor
@Observable
final class PageCaptures {
  private(set) var running: RunningPageCapture?
  /// Opens a picture in Preview, or saves it; tests set it.
  @ObservationIgnored var opener: any PictureOpener = WorkspacePictureOpener()
  /// The last picture's way to Preview, for tests to wait for.
  @ObservationIgnored var opening: Task<Void, Never>?

  func begin(_ tabID: TabID) { running = RunningPageCapture(tabID: tabID) }
  func setCover(_ picture: NSImage?) { running?.cover = picture }
  func end() { running = nil }
}

/// What Capture Full Page says, and what it names its files.
enum PageCaptureLogic {
  static let title = String(
    localized: "Capture Full Page", bundle: #bundle,
    comment: """
      File menu item, button in the Site Control Center and tooltip of the developer bar's camera button. Takes a \
      picture of the whole page, from top to bottom, and opens it in Preview.
      """)
  static let capturing = String(
    localized: "Capturing Page…", bundle: #bundle,
    comment: "Notice while Clair takes a picture of the whole page, which can take a few seconds.")
  static let failed = String(
    localized: "Couldn't Capture Page", bundle: #bundle,
    comment: "Notice when Capture Full Page couldn't take a picture of the page.")

  /// The longest name a file gets, in bytes: APFS takes 255.
  static let longestName = 200

  /// The picture's name: the page's title, or its host when it has none, then
  /// the date and time as macOS's own screenshots have them.
  static func fileName(for tab: any ClairTab, at date: Date, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    // The same in every language: a file's name isn't Clair's wording.
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
    let ending = " \(formatter.string(from: date)).png"
    var name = ""
    for character in plainName(of: tab) {
      guard name.utf8.count + String(character).utf8.count + ending.utf8.count <= longestName else { break }
      name.append(character)
    }
    return name.trimmingCharacters(in: .whitespaces) + ending
  }

  /// A page's name without what a file's can't have, or shouldn't: `/`, the
  /// Finder's `:`, line breaks, and a leading dot, which would hide the file.
  private static func plainName(of tab: any ClairTab) -> String {
    for name in [hasTitle(tab) ? tab.title : "", tab.url?.host() ?? "", tab.url?.lastPathComponent ?? ""] {
      let plain = name.map { character -> Character in
        if character == "/" || character == ":" { return "-" }
        // Not every format character: one joins the parts of an emoji.
        return character.unicodeScalars.contains { $0.properties.generalCategory == .control || $0.properties.isWhitespace }
          ? " " : character
      }
      let trimmed = String(plain).trimmingCharacters(in: .whitespaces).drop { $0 == "." }
      if !trimmed.isEmpty, trimmed != "-" { return String(trimmed) }
    }
    return "Clair"
  }

  /// Whether the page has a title of its own: Chromium gives a tab without one
  /// its address, less the scheme and a last slash.
  private static func hasTitle(_ tab: any ClairTab) -> Bool {
    func plain(_ address: String) -> Substring {
      let bare = address.range(of: "://").map { address[$0.upperBound...] } ?? address[...]
      return bare.hasSuffix("/") ? bare.dropLast() : bare
    }
    return !tab.title.isEmpty && plain(tab.title) != plain(tab.urlText)
  }

  /// Where the picture goes until the user saves it: a folder of its own in
  /// the temporary folder, so that its name needs no number. Only the user can
  /// open the folder.
  static func makeFile(named name: String, in temporary: URL = FileManager.default.temporaryDirectory) throws -> URL {
    let folder = temporary.appending(path: "Clair Captures/\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    return folder.appending(path: name, directoryHint: .notDirectory)
  }

  /// Opens the picture in Preview, unsaved. Without Preview, asks where to save
  /// it, over `window`, and again until it's saved or the user cancels.
  @MainActor
  static func open(_ file: URL, with opener: any PictureOpener, over window: () -> NSWindow?) async {
    await DraftMark.set(true, on: file)
    if await opener.openInPreview(file) { return }
    // Saved by Clair, it's no draft, or Preview would ask about it later.
    await DraftMark.set(false, on: file)
    defer { discard(file) }
    while let place = await opener.placeToSave(file.lastPathComponent, over: window()) {
      do {
        try save(file, to: place)
        return
      } catch {
        NativeLayer.logger.error("A captured page couldn't be saved: \(error.localizedDescription)")
        await opener.tell(error, over: window())
      }
    }
  }

  /// Puts the picture at `place`. A file that's there, which the dialog has
  /// asked about, goes only once the picture is beside it, on its volume.
  static func save(_ file: URL, to place: URL) throws {
    let files = FileManager.default
    guard files.fileExists(atPath: place.path) else {
      try files.copyItem(at: file, to: place)
      return
    }
    let beside = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: place, create: true)
    defer { try? files.removeItem(at: beside) }
    let copy = beside.appending(path: place.lastPathComponent)
    try files.copyItem(at: file, to: copy)
    _ = try files.replaceItemAt(place, withItemAt: copy)
  }

  /// Deletes a picture nobody has opened, with its folder.
  static func discard(_ file: URL) {
    try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
  }
}

/// Marks a file as a draft: a document the user hasn't chosen to keep. AppKit
/// writes the mark on the file, and any app of AppKit's that opens it, Preview
/// among them, then asks to save it as its window closes, and deletes it if
/// the user doesn't. The mark holds the file's name, so it goes on last.
@MainActor
enum DraftMark {
  private final class Draft: NSDocument {
    override nonisolated class var autosavesInPlace: Bool { true }
  }

  static func set(_ isDraft: Bool, on file: URL) async {
    let document = Draft()
    document.fileURL = file
    // Only a change reaches the file, and a new document isn't a draft.
    document.isDraft = true
    if !isDraft { document.isDraft = false }
    // AppKit writes the mark in turn with its other file access: wait for it.
    // Not with performSynchronousFileAccess, which keeps the closure it says
    // it doesn't, and so stops a Swift app.
    await withCheckedContinuation { continuation in
      document.performAsynchronousFileAccess { done in
        done()
        continuation.resume()
      }
    }
    document.close()
  }
}

/// What happens to a finished picture: the workspace and a save dialog, or a
/// test's stand-in.
@MainActor
protocol PictureOpener {
  /// Opens `file` in Preview, in front. False when it couldn't.
  func openInPreview(_ file: URL) async -> Bool
  /// Asks, over `window` or alone, where to save a picture called `name`: nil
  /// when the user cancels.
  func placeToSave(_ name: String, over window: NSWindow?) async -> URL?
  /// Says why a picture couldn't be saved.
  func tell(_ error: any Error, over window: NSWindow?) async
}

struct WorkspacePictureOpener: PictureOpener {
  static let previewBundleID = "com.apple.Preview"

  func openInPreview(_ file: URL) async -> Bool {
    guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.previewBundleID) else {
      NativeLayer.logger.error("No app has the bundle ID \(Self.previewBundleID)")
      return false
    }
    do {
      _ = try await NSWorkspace.shared.open(
        [file], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
      return true
    } catch {
      NativeLayer.logger.error("Preview couldn't open a captured page: \(error.localizedDescription)")
      return false
    }
  }

  func placeToSave(_ name: String, over window: NSWindow?) async -> URL? {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    panel.allowedContentTypes = [.png]
    let answer = if let window { await panel.beginSheetModal(for: window) } else { await panel.begin() }
    return answer == .OK ? panel.url : nil
  }

  func tell(_ error: any Error, over window: NSWindow?) async {
    let alert = NSAlert(error: error)
    if let window { await alert.beginSheetModal(for: window) } else { alert.runModal() }
  }
}

/// File › Capture Full Page: it acts on the key browser window's page.
final class PageCaptureMenuTarget: NSObject, NSMenuItemValidation {
  static let action = #selector(PageCaptureMenuTarget.captureFullPage(_:))
  /// Chromium's IDC_PRINT, File › Print….
  static let printTag = 35003

  /// The window the item acts on.
  var currentController: () -> BrowserWindowController? = { BrowserWindowController.key }

  /// Adds the item after Share, once, and returns it. Share has no command
  /// tag: it's the last item of the group before Print's.
  @discardableResult
  func install(in mainMenu: NSMenu?) -> NSMenuItem? {
    guard let menu = MainMenuTitles.item(withTag: Self.printTag, in: mainMenu)?.menu else { return nil }
    if let existing = menu.items.first(where: { $0.action == Self.action }) { return existing }
    let print = menu.indexOfItem(withTag: Self.printTag)
    let line = menu.items[..<print].lastIndex { $0.isSeparatorItem }
    let item = NSMenuItem(title: PageCaptureLogic.title, action: Self.action, keyEquivalent: "")
    item.target = self
    menu.insertItem(item, at: line ?? print)
    return item
  }

  @objc func captureFullPage(_ sender: Any?) {
    guard let controller = currentController() else { return }
    controller.captureFullPage(of: controller.model.activeTabID)
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    guard let model = currentController()?.model else { return false }
    return model.canCaptureFullPage(model.activeTab)
  }
}
