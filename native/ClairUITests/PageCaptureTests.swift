// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The picture's file (`page-capture`, "The picture opens in Preview").
@MainActor
struct PageCaptureFileTests {
  private static let utc = TimeZone(identifier: "UTC")!
  /// December 30, 2026, 15:09:12 UTC.
  private static let date = Date(timeIntervalSince1970: 1_798_643_352)

  private func name(_ title: String, _ url: String = "https://example.com/a") -> String {
    PageCaptureLogic.fileName(for: FakeTab(id: 1, title: title, url: url), at: Self.date, timeZone: Self.utc)
  }

  /// "The name" and "A page with no title", for which Chromium gives the
  /// address as the title.
  @Test func itsNamedAfterThePage() {
    #expect(name("Q3 / Q4 Plan") == "Q3 - Q4 Plan 2026-12-30 at 15.09.12.png")
    #expect(name("a:b\nc") == "a-b c 2026-12-30 at 15.09.12.png")
    #expect(name("...hidden") == "hidden 2026-12-30 at 15.09.12.png")
    for title in ["", "example.com/a", "https://example.com/a", "/"] {
      #expect(name(title) == "example.com 2026-12-30 at 15.09.12.png")
    }
    #expect(name("", "file:///tmp/notes.html") == "notes.html 2026-12-30 at 15.09.12.png")
  }

  /// A long title is cut between characters, and keeps the date.
  @Test func aLongNameIsCut() {
    let long = name(String(repeating: "👩‍👩‍👧", count: 60))
    #expect(long.utf8.count <= PageCaptureLogic.longestName)
    #expect(long.hasPrefix("👩‍👩‍👧👩‍👩‍👧") && long.hasSuffix("👩‍👩‍👧 2026-12-30 at 15.09.12.png"))
  }

  /// Stands in for the temporary folder; each test deletes it.
  private let temporary = FileManager.default.temporaryDirectory.appending(path: "ClairTests-\(UUID().uuidString)")

  private func makeFile() throws -> URL {
    let file = try PageCaptureLogic.makeFile(named: "Page.png", in: temporary)
    try Data("picture".utf8).write(to: file)
    return file
  }

  @Test func onlyTheUserCanOpenItsFolder() throws {
    defer { try? FileManager.default.removeItem(at: temporary) }
    let file = try makeFile()
    let folder = file.deletingLastPathComponent()
    let permissions = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
    #expect(permissions == 0o700)
    PageCaptureLogic.discard(file)
    #expect(!FileManager.default.fileExists(atPath: folder.path))
  }

  /// "The picture is unsaved until the user saves it": AppKit's own reading
  /// of the mark, which is what Preview goes by.
  @Test func theDraftMarkIsOnTheFile() async throws {
    func isMarked(_ file: URL) throws -> Bool {
      let size = listxattr(file.path, nil, 0, 0)
      var names = [CChar](repeating: 0, count: max(size, 1))
      let read = listxattr(file.path, &names, names.count, 0)
      return names.prefix(max(read, 0)).split(separator: 0)
        .contains { String(decoding: $0.map(UInt8.init(bitPattern:)), as: UTF8.self).hasPrefix("com.apple.document.draft") }
    }
    defer { try? FileManager.default.removeItem(at: temporary) }
    let file = try makeFile()
    #expect(try !isMarked(file))
    await DraftMark.set(true, on: file)
    #expect(try isMarked(file))
    await DraftMark.set(false, on: file)
    #expect(try !isMarked(file))
    #expect(try Data(contentsOf: file) == Data("picture".utf8))
  }
}

/// A capture in the window, from the click to Preview (`page-capture`).
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct PageCaptureWindowTests {
  /// Stands in for Preview and the save dialog.
  final class Opener: PictureOpener {
    var opens = true
    /// Where the user saves, one answer after another: then they cancel.
    var places: [URL] = []
    private(set) var told = 0
    private(set) var opened: [URL] = []
    private(set) var asked: [String] = []

    func openInPreview(_ file: URL) async -> Bool {
      opened.append(file)
      return opens
    }

    func placeToSave(_ name: String, over window: NSWindow?) async -> URL? {
      asked.append(name)
      return places.isEmpty ? nil : places.removeFirst()
    }

    func tell(_ error: any Error, over window: NSWindow?) async { told += 1 }
  }

  private let w = PinWindow(suite: "PageCaptureWindowTests")
  private let opener = Opener()
  private var model: BrowserWindowModel { w.model }
  private var notice: String? { model.notice.isShown ? model.notice.notice?.text : nil }

  init() { w.model.pageCaptures.opener = opener }

  private func settle() {
    runLoopTurn()
    w.controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  /// Starts a capture of `tab`, and writes the file the engine would.
  private func start(_ tab: FakeTab) throws -> (file: URL, cover: (NSImage?) -> Void, end: (PageCaptureResult) -> Void) {
    w.controller.captureFullPage(of: tab.tabID)
    let capture = try #require(w.browser.capture)
    #expect(capture.tabID == tab.tabID)
    try Data("picture".utf8).write(to: capture.file)
    return (capture.file, capture.cover, capture.completion)
  }

  private var captures: Int { w.browser.commands.filter { $0.hasPrefix("capture") }.count }

  /// "One at a time" and "Saying that a capture runs": then it opens in
  /// Preview, a draft, and nothing else says so.
  @Test func itOpensInPreview() async throws {
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    let capture = try start(tab)
    #expect(notice == "Capturing Page…" && !model.canCaptureFullPage(model.activeTab))
    w.controller.captureFullPage(of: tab.tabID)
    #expect(captures == 1)
    capture.end(.done)
    #expect(notice == nil && model.canCaptureFullPage(model.activeTab))
    await model.pageCaptures.opening?.value
    #expect(opener.opened == [capture.file] && opener.asked.isEmpty)
    #expect(capture.file.lastPathComponent.hasPrefix("Plan "))
    #expect(FileManager.default.fileExists(atPath: capture.file.path))
    PageCaptureLogic.discard(capture.file)
  }

  /// "A capture that fails": a notice, and no file is left. Closing the tab
  /// says nothing.
  @Test(arguments: [PageCaptureResult.failed, .tabClosed])
  func aCaptureThatDoesntFinish(result: PageCaptureResult) async throws {
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    capture.end(result)
    await model.pageCaptures.opening?.value
    #expect(notice == (result == .failed ? "Couldn't Capture Page" : nil))
    #expect(opener.opened.isEmpty && model.pageCaptures.running == nil)
    #expect(!FileManager.default.fileExists(atPath: capture.file.deletingLastPathComponent().path))
  }

  /// "A long page": the notice outlasts the time notices have, with nothing to
  /// close it by, and goes with the capture.
  @Test func theNoticeLastsAsLongAsTheCapture() async throws {
    var waits = 0
    model.notice.wait = { _ in waits += 1 }
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    #expect(notice == "Capturing Page…" && model.notice.notice?.isOngoing == true)
    capture.end(.failed)
    #expect(model.notice.notice?.isOngoing == false)
    // The next notice has the usual time, which starts after the first one's
    // would have: one wait means that had none.
    for _ in 0..<200 where waits == 0 { try await Task.sleep(for: .milliseconds(5)) }
    #expect(waits == 1)
  }

  /// A newer notice stays when the capture it replaced ends.
  @Test func aNewerNoticeStays() async throws {
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    w.controller.showZoomLevel(110)
    capture.end(.done)
    #expect(notice == "110%")
    await model.pageCaptures.opening?.value
    PageCaptureLogic.discard(capture.file)
  }

  /// "A save dialog without Preview": saved, over a file that was there, or
  /// cancelled. The temporary file goes either way.
  @Test(arguments: [true, false])
  func withoutPreviewItAsksWhereToSave(saves: Bool) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "ClairTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let place = folder.appending(path: "Saved.png")
    try Data("older".utf8).write(to: place)
    opener.opens = false
    opener.places = saves ? [place] : []
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    capture.end(.done)
    await model.pageCaptures.opening?.value
    #expect(opener.asked == [capture.file.lastPathComponent])
    #expect(try Data(contentsOf: place) == Data((saves ? "picture" : "older").utf8))
    // Clair saved it: Preview has nothing to ask about.
    #expect(getxattr(place.path, "com.apple.document.draft#PS", nil, 0, 0, 0) == -1)
    #expect(!FileManager.default.fileExists(atPath: capture.file.path))
  }

  /// "Saving it fails": the picture and the file it was to replace are both
  /// still there, and Clair asks again.
  @Test func aPictureThatCantBeSavedIsKept() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "ClairTests-\(UUID().uuidString)")
    let locked = folder.appending(path: "locked"), place = locked.appending(path: "Saved.png")
    try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
    try Data("older".utf8).write(to: place)
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
      try? FileManager.default.removeItem(at: folder)
    }
    let elsewhere = folder.appending(path: "Saved.png")
    opener.opens = false
    opener.places = [place, elsewhere]
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    capture.end(.done)
    await model.pageCaptures.opening?.value
    #expect(opener.told == 1 && opener.asked.count == 2)
    #expect(try Data(contentsOf: place) == Data("older".utf8))
    #expect(try Data(contentsOf: elsewhere) == Data("picture".utf8))
  }

  /// The file a picture was to replace goes only once the picture is there.
  @Test func aPictureThatCantBeReadReplacesNothing() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "ClairTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let place = folder.appending(path: "Saved.png")
    try Data("older".utf8).write(to: place)
    #expect(throws: (any Error).self) { try PageCaptureLogic.save(folder.appending(path: "gone.png"), to: place) }
    #expect(try Data(contentsOf: place) == Data("older".utf8))
  }

  /// A file that can't be marked as a draft opens all the same.
  @Test func withoutTheDraftMarkItStillOpens() async throws {
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: capture.file.path)
    capture.end(.done)
    await model.pageCaptures.opening?.value
    #expect(opener.opened == [capture.file])
    #expect(getxattr(capture.file.path, "com.apple.document.draft#PS", nil, 0, 0, 0) == -1)
    PageCaptureLogic.discard(capture.file)
  }

  // MARK: Another window

  /// Regression: the window that started the capture was the only one to know
  /// of it. "Its window closes" and "Another window takes the tab": the window
  /// that has the tab covers it and says so, and the picture opens.
  @Test(arguments: [true, false])
  func theCaptureGoesWithItsTab(closesTheFirst: Bool) async throws {
    let other = FakeBrowser(host: w.host)
    let second = BrowserWindowController(
      browser: other, spaces: other.spaces, pageCaptures: model.pageCaptures,
      preferences: SidebarPreferences(defaults: w.defaults))
    other.clairWindow = second
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    let capture = try start(tab)
    capture.cover(picture)
    #expect(cover(in: w.controller.pageArea.card) != nil && cover(in: second.pageArea.card) == nil)
    if closesTheFirst { w.browser.closeWindow() }
    other.activate(tab: tab.tabID)
    // As the engine tells the window that loses the tab.
    if !closesTheFirst { w.controller.followPageCapture() }
    #expect(cover(in: second.pageArea.card)?.image === picture)
    #expect(second.model.notice.notice?.text == "Capturing Page…" && notice == nil)
    #expect(cover(in: w.controller.pageArea.card) == nil)
    #expect(!second.model.canCaptureFullPage(second.model.activeTab))
    capture.end(.done)
    // It follows the capture by itself.
    #expect(runLoop(within: 2) { cover(in: second.pageArea.card) == nil && !second.model.notice.isShown })
    await model.pageCaptures.opening?.value
    #expect(opener.opened == [capture.file])
    PageCaptureLogic.discard(capture.file)
    other.closeWindow()
  }

  /// "Pages that can be captured".
  @Test func onlyAPageItWorksOnIsCaptured() {
    for url in ["chrome://newtab/", "https://example.com/a.pdf"] {
      let tab = w.browser.addTab(title: "Page", url: url)
      w.controller.captureFullPage(of: tab.tabID)
    }
    #expect(captures == 0 && notice == nil)
  }

  // MARK: The cover

  private let picture = NSImage(size: NSSize(width: 300, height: 200), flipped: true) { _ in true }

  private func cover(in card: PageCardView) -> PageCoverView? { card.surface.cover }

  /// "The page stays still for the user" and "Another tab meanwhile": the
  /// cover is over the page while its tab shows, and goes with the capture,
  /// however that ends.
  @Test(arguments: [PageCaptureResult.done, .failed])
  func theCoverIsThePages(result: PageCaptureResult) async throws {
    let other = w.browser.addTab(title: "Other", url: "https://example.org/")
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    settle()
    let card = w.controller.pageArea.card
    let capture = try start(tab)
    capture.cover(picture)
    settle()
    let view = try #require(cover(in: card)), page = try #require(card.surface.page)
    #expect(view.frame == page.frame && view.image === picture)
    let order = card.surface.subviews
    #expect(try #require(order.firstIndex(of: view)) == (try #require(order.firstIndex(of: page))) + 1)
    w.browser.activate(tab: other.tabID)
    settle()
    #expect(cover(in: card) == nil)
    w.browser.activate(tab: tab.tabID)
    settle()
    #expect(cover(in: card) != nil)
    capture.end(result)
    #expect(cover(in: card) == nil)
    await model.pageCaptures.opening?.value
    PageCaptureLogic.discard(capture.file)
  }

  /// A split's other pane and a Peek's parent stay as they are.
  @Test func onlyTheCapturedPageIsCovered() throws {
    let left = w.browser.addTab(title: "Left", url: "https://example.com/")
    let right = w.browser.addTab(title: "Right", url: "https://example.org/")
    w.browser.makeSplit(left.tabID, with: right.tabID)
    settle()
    let cards = [w.controller.pageArea.card, w.controller.pageArea.secondCard]
    var capture = try start(right)
    capture.cover(picture)
    #expect(cards.map { cover(in: $0) != nil }.filter { $0 }.count == 1)
    #expect(cards.first { cover(in: $0) != nil }?.surface.page === w.browser.pageView(for: right.tabID))
    capture.end(.tabClosed)
    let lone = w.browser.addTab(title: "Lone", url: "https://example.net/")
    let peek = try #require(w.browser.openPeek(of: lone.tabID, title: "Peek", url: "https://example.com/peek"))
    settle()
    capture = try start(peek)
    capture.cover(picture)
    #expect(cards[0].peek.surface.cover != nil && cards[0].surface.cover == nil)
    capture.end(.tabClosed)
  }

  /// Before the picture, and when its copy failed, the cover is clear. With it,
  /// it's opaque: a window made larger would show the page beside it.
  @Test func theCoverIsClearWithoutAPicture() throws {
    let capture = try start(w.browser.addTab(title: "Plan", url: "https://example.com/"))
    let view = try #require(cover(in: w.controller.pageArea.card))
    capture.cover(nil)
    #expect(view.image == nil && view.layer?.backgroundColor == nil)
    capture.cover(picture)
    #expect(cover(in: w.controller.pageArea.card) === view && view.layer?.backgroundColor?.alpha == 1)
    capture.end(.tabClosed)
  }

  /// "Pasting during a capture": the page doesn't have the keyboard, also when
  /// something gives it back meanwhile. At the end the engine gives it to the
  /// page there is by then, also when only a click gave it to the cover.
  @Test func thePageHasNoKeyboardMeanwhile() async throws {
    final class Field: NSView {
      override var acceptsFirstResponder: Bool { true }
    }
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    settle()
    let page = try #require(w.controller.pageArea.card.surface.page), window = w.browser.window
    let field = Field(), elsewhere = Field()
    page.addSubview(field)
    w.controller.rootViewController.view.addSubview(elsewhere)
    defer { [field, elsewhere].forEach { $0.removeFromSuperview() } }
    func focuses() async -> Int {
      for _ in 0..<20 { try? await Task.sleep(for: .milliseconds(5)) }
      return w.browser.commands.filter { $0 == "focusPage" }.count
    }
    window.makeFirstResponder(field)
    var capture = try start(tab)
    var view = try #require(cover(in: w.controller.pageArea.card))
    #expect(window.firstResponder === view)
    window.makeFirstResponder(field)
    #expect(runLoop(within: 2) { window.firstResponder === view })
    capture.end(.tabClosed)
    #expect(await focuses() == 1)
    // What else has the keyboard keeps it.
    window.makeFirstResponder(elsewhere)
    capture = try start(tab)
    #expect(window.firstResponder === elsewhere)
    capture.end(.tabClosed)
    #expect(await focuses() == 1 && window.firstResponder === elsewhere)
    capture = try start(tab)
    view = try #require(cover(in: w.controller.pageArea.card))
    window.makeFirstResponder(view)
    capture.end(.tabClosed)
    #expect(await focuses() == 2)
  }

  /// "Find during a capture": it closes, and doesn't open until the end.
  @Test func findIsClosedMeanwhile() throws {
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    w.controller.showFind(text: "plan", focus: true)
    #expect(model.find != nil)
    let capture = try start(tab)
    #expect(model.find == nil && w.browser.commands.contains("stopFinding"))
    w.controller.showFind(text: "plan", focus: true)
    #expect(model.find == nil)
    capture.end(.tabClosed)
    w.controller.showFind(text: "plan", focus: true)
    #expect(model.find != nil)
    w.controller.closeFind()
  }

  @Test func theCoversLayoutIsSound() {
    expectSoundLayout(of: PageCoverView(over: NSView(), picture: picture), sizes: [NSSize(width: 210, height: 100), NSSize(width: 2000, height: 1200)])
  }

  // MARK: File › Capture Full Page

  /// "The item's place", once, whatever Share is called.
  @Test func theMenuItemFollowsShare() throws {
    let main = NSMenu(), file = NSMenu(title: "Fichier")
    main.addItem(withTitle: "Fichier", action: nil, keyEquivalent: "").submenu = file
    for title in ["Enregistrer", "", "Partager", "", "Imprimer"] {
      file.addItem(title.isEmpty ? .separator() : NSMenuItem(title: title, action: nil, keyEquivalent: ""))
    }
    file.items.last?.tag = PageCaptureMenuTarget.printTag
    let target = PageCaptureMenuTarget()
    let item = try #require(target.install(in: main))
    #expect(target.install(in: main) === item)
    #expect(
      file.items.map(\.title) == ["Enregistrer", "", "Partager", "Capture Full Page", "", "Imprimer"])
    #expect(item.keyEquivalent.isEmpty && item.target === target)
    #expect(target.install(in: NSMenu()) == nil)
  }

  /// "New tab page", "No tab", "A Peek" and no browser window, which
  /// onboarding has none of.
  @Test func theMenuItemActsOnTheWindowsPage() throws {
    let target = PageCaptureMenuTarget()
    let item = NSMenuItem(title: "", action: PageCaptureMenuTarget.action, keyEquivalent: "")
    target.currentController = { nil }
    #expect(!target.validateMenuItem(item))
    target.currentController = { [controller = w.controller] in controller }
    #expect(model.showsNoTab && !target.validateMenuItem(item))
    w.browser.addTab(title: "New Tab", url: "chrome://newtab/")
    #expect(!target.validateMenuItem(item))
    let tab = w.browser.addTab(title: "Plan", url: "https://example.com/")
    #expect(target.validateMenuItem(item))
    let peek = try #require(w.browser.openPeek(of: tab.tabID, title: "Peek", url: "https://example.com/peek"))
    target.captureFullPage(item)
    #expect(w.browser.capture?.tabID == peek.tabID)
    #expect(!target.validateMenuItem(item))
    w.browser.capture?.completion(.tabClosed)
  }
}
