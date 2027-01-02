// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What the downloads list shows, what it says about a download, and what its row
/// offers.
@MainActor
struct DownloadsLogicTests {
  @Test func eachStateHasItsStatus() {
    let now = Date()
    func status(_ download: FakeDownload) -> String { DownloadsLogic.status(for: download, now: now) }
    let running = FakeDownload(id: "a", fileName: "a", received: 4_700_000, total: 24_000_000)
    #expect(status(running) == "4.7/24.0 MB")
    let timed = FakeDownload(id: "a", fileName: "a", received: 4_700_000, total: 24_000_000, timeLeft: 11.2)
    #expect(status(timed) == "4.7/24.0 MB · 12s")
    #expect(status(FakeDownload(id: "a", fileName: "a", timeLeft: 4)) == "Downloading…")
    #expect(status(FakeDownload(id: "a", fileName: "a", state: .paused)) == "Paused")
    func finished(_ seconds: TimeInterval) -> String {
      status(FakeDownload(id: "a", fileName: "a", state: .complete, total: 1, finishedAt: now - seconds))
    }
    #expect(finished(54) == "54 seconds ago")
    #expect(finished(0) == "1 second ago")
    #expect(finished(400) == "6 minutes ago")
    #expect(status(FakeDownload(id: "a", fileName: "a", state: .cancelled)) == "Cancelled")
  }

  /// Chromium's own words where it has any, and Clair's for the rest.
  @Test(arguments: [
    (DownloadFailure.other, "Disk full" as String?, "Disk full"), (.other, nil, "Failed"),
    (.noConnection, nil, "No connection"), (.fileNotAvailable, nil, "File not available"),
    (.cancelledByExtension, nil, "Cancelled by an extension"),
  ])
  func aFailedDownloadSaysWhy(failure: DownloadFailure, text: String?, status: String) {
    let download = FakeDownload(id: "a", fileName: "a", state: .interrupted, failure: failure, failureText: text)
    #expect(DownloadsLogic.status(for: download) == status)
  }

  /// The button marks one that finished or failed until it's seen, and none that runs
  /// or that the user cancelled.
  @Test(arguments: [
    (DownloadState.inProgress, false), (.paused, false), (.complete, true), (.cancelled, false), (.interrupted, true),
  ])
  func whatEndedIsUnseen(state: DownloadState, isUnseen: Bool) {
    #expect(DownloadsLogic.isUnseen(FakeDownload(id: "a", fileName: "a", state: state)) == isUnseen)
    #expect(!DownloadsLogic.isUnseen(FakeDownload(id: "a", fileName: "a", state: state, seen: true)))
  }

  /// Both in the whole size's unit, the next one up from where it would round up
  /// to 1000.
  @Test func bothSizesAreInOneUnit() {
    #expect(DownloadsLogic.sizes(received: 900_000, total: 2_500_000_000) == ("0.00", "2.50 GB"))
    #expect(DownloadsLogic.sizes(received: 0, total: 999_960_000) == ("0.00", "1.00 GB"))
    // What has arrived never passes the whole.
    #expect(DownloadsLogic.sizes(received: 3_000_000, total: 2_000_000) == ("2.0", "2.0 MB"))
  }

  /// Rounded up, and none without an estimate, as for a stalled download, whose
  /// time left grows without end.
  @Test func theTimeLeftIsAnEstimateOrNone() {
    #expect(DownloadsLogic.timeLeft(0) == "1s")
    #expect(DownloadsLogic.timeLeft(64.2) == "1m 5s")
    #expect(DownloadsLogic.timeLeft(-1) == nil)
    #expect(DownloadsLogic.timeLeft(.infinity) == nil)
    #expect(DownloadsLogic.timeLeft(DownloadsLogic.longestTimeLeft) == nil)
  }

  @Test func eachStateHasItsControlAndItsPicture() {
    func check(
      _ download: FakeDownload, _ control: DownloadsLogic.Control, _ picture: DownloadsLogic.Picture
    ) {
      #expect(DownloadsLogic.control(for: download) == control)
      #expect(DownloadsLogic.picture(of: download) == picture)
    }
    check(FakeDownload(id: "a", fileName: "a", received: 1, total: 4), .cancel, .progress(0.25))
    // Of unknown size, an empty ring.
    check(FakeDownload(id: "a", fileName: "a", received: 1), .cancel, .progress(0))
    check(FakeDownload(id: "a", fileName: "a", state: .paused, received: 1, total: 2), .cancel, .progress(0.5))
    check(FakeDownload(id: "a", fileName: "a", state: .interrupted, canResume: true), .retry, .none)
    check(FakeDownload(id: "a", fileName: "a", state: .interrupted), .none, .none)
    check(FakeDownload(id: "a", fileName: "a", state: .cancelled), .none, .none)
    check(FakeDownload(id: "a", fileName: "a", state: .complete), .showInFinder, .file)
  }

  /// Open and Copy name the file by its kind, the first that fits, or else by its
  /// extension.
  @Test(arguments: [
    ("a.JPG", DownloadMenu.Kind.image), ("a.dmg", .diskImage), ("a.pdf", .pdf), ("a.mov", .movie), ("a.mp3", .audio),
    ("a.zip", .zip), ("a.tar.gz", .archive), ("a.txt", .other("txt")), ("a.Unknown", .other("Unknown")), ("a", .file),
  ])
  func eachFileHasItsKind(name: String, kind: DownloadMenu.Kind) {
    #expect(DownloadMenu.Kind(URL(filePath: "/nowhere/\(name)")) == kind)
  }

  /// The newest four, the newest last, or as many as there's room for: one at
  /// least.
  @Test func itListsTheNewestLast() {
    let downloads = (0..<6).map { FakeDownload(id: "\($0)", fileName: "\($0)") }
    #expect(DownloadsLogic.listed(downloads).map(\.downloadID) == ["3", "2", "1", "0"])
    #expect(DownloadsLogic.listed(downloads, room: 2).map(\.downloadID) == ["1", "0"])
    #expect(DownloadsLogic.rows(fitting: 1000) == 4)
    #expect(DownloadsLogic.rows(fitting: 104) == 2)
    #expect(DownloadsLogic.rows(fitting: 103) == 1)
    #expect(DownloadsLogic.rows(fitting: -20) == 1)
  }

  @Test func theFolderIsTheProfilesUnlessItAsks() {
    let folder = URL(filePath: "/Users/test/Files", directoryHint: .isDirectory)
    #expect(DownloadsLogic.folder(directory: folder, asksWhereToSave: false) == folder)
    #expect(DownloadsLogic.folder(directory: folder, asksWhereToSave: true) == .downloadsDirectory)
    #expect(DownloadsLogic.folder(directory: nil, asksWhereToSave: false) == .downloadsDirectory)
  }
}

/// When the downloads list opens and closes.
@MainActor
struct DownloadsListHoverTests {
  private let model = BrowserWindowModel(profileKind: .regular, sidebar: SidebarState())
  private let hover: DownloadsListHover
  /// The waits the hover asked for, each let go by the test.
  private final class Clock {
    var pending: [(delay: TimeInterval, resume: CheckedContinuation<Void, Never>)] = []
    func run() {
      let due = pending
      pending = []
      for entry in due { entry.resume.resume() }
    }
    deinit { for entry in pending { entry.resume.resume() } }
  }
  private let clock = Clock()

  init() {
    hover = DownloadsListHover(model: model)
    model.findDownloadFile = { URL(filePath: "/nowhere/\($0)") }
    let clock = clock
    hover.wait = { delay in await withCheckedContinuation { clock.pending.append((delay, $0)) } }
    list(.complete, seen: true)
  }

  private func list(_ state: DownloadState, seen: Bool = false) {
    model.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: state, seen: seen)], progress: DownloadProgress())
  }

  private func turns() async { for _ in 0..<5 { await Task.yield() } }

  /// Lets every wait pass.
  private func pass() async {
    await turns()
    clock.run()
    await turns()
  }

  @Test(arguments: [
    (DownloadsListHover.Place.button, false, false, DownloadsListHover.Step.open(after: 0.125)),
    // Something new stands on the button.
    (.button, false, true, .open(after: 0)), (.button, true, false, .stay), (.list, true, false, .stay),
    (.footer, true, false, .close(after: 0.5)), (.footer, false, true, .stay),
    (.elsewhere, true, false, .close(after: 0.07)), (.elsewhere, false, false, .stay),
  ])
  func eachPlaceAsksSomething(
    place: DownloadsListHover.Place, isOpen: Bool, isMarked: Bool, step: DownloadsListHover.Step
  ) {
    #expect(DownloadsListHover.step(at: place, isOpen: isOpen, isMarked: isMarked) == step)
  }

  /// A pointer that only passes over the button opens nothing; one that rests does,
  /// and keeps the list open from the button through to the list.
  @Test func itOpensUnderAPointerThatRests() async {
    hover.isOverButton = true
    await turns()
    hover.isOverButton = false
    await pass()
    #expect(!model.isDownloadsListOpen)
    hover.isOverButton = true
    await pass()
    #expect(model.isDownloadsListOpen)
    hover.isOverButton = false
    await turns()
    hover.isOverList = true
    await pass()
    #expect(model.isDownloadsListOpen)
    hover.isOverList = false
    await pass()
    #expect(!model.isDownloadsListOpen)
  }

  /// Out of the footer, the longer wait there gives way to the short one.
  @Test func leavingTheFooterClosesItSooner() async {
    model.showDownloadsList(true)
    hover.isOverFooter = true
    await turns()
    #expect(clock.pending.map(\.delay) == [0.5])
    hover.isOverFooter = false
    await turns()
    #expect(clock.pending.map(\.delay) == [0.5, 0.07])
    await pass()
    #expect(!model.isDownloadsListOpen)
  }

  /// A click puts the list away until the pointer comes back to the button.
  @Test func aClickPutsItAway() async {
    list(.complete)
    hover.isOverButton = true
    #expect(model.isDownloadsListOpen)
    hover.buttonClicked()
    #expect(!model.isDownloadsListOpen)
    hover.isOverFooter = true
    await pass()
    #expect(!model.isDownloadsListOpen)
    hover.isOverButton = false
    hover.isOverButton = true
    #expect(model.isDownloadsListOpen)
  }

  @Test func aDragKeepsItOpen() async {
    model.showDownloadsList(true)
    hover.isOverList = true
    hover.isHeld = true
    hover.isOverList = false
    await pass()
    #expect(model.isDownloadsListOpen)
    hover.isHeld = false
    await pass()
    #expect(!model.isDownloadsListOpen)
  }

}

/// The downloads list on the window's model, in a window of its own.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct DownloadsListTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "DownloadsListTests")
  private let list: DownloadsListView
  private let pointer: DownloadsListHover
  private let window: NSWindow

  init() {
    pointer = DownloadsListHover(model: w.model)
    list = DownloadsListView(model: w.model, actions: w.controller, pointer: pointer)
    list.reducesMotion = { true }
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 400), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 228, height: 400))
    window.contentView = content
    content.addSubview(constrained: list)
    NSLayoutConstraint.activate([
      list.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      list.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      list.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
  }

  private func settle() {
    for _ in 0..<2 {
      runLoopTurn()
      window.contentView?.layoutSubtreeIfNeeded()
    }
  }

  /// Opens the list with the downloads, the newest first. A finished one's file is
  /// where it was saved, unless it's in `gone`.
  private func show(_ downloads: [FakeDownload], gone: Set<String> = []) {
    for download in downloads where download.state == .complete && !gone.contains(download.downloadID) {
      w.browser.downloadedFiles[download.downloadID] = URL(filePath: "/nowhere/\(download.fileName)")
    }
    w.browser.setDownloads(downloads)
    w.model.showDownloadsList(true)
    settle()
  }

  private func row(_ id: String) throws -> DownloadRowView { try #require(list.rows.first { $0.downloadID == id }) }

  private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in view: NSView) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  /// Clicks the row away from its controls, through what AppKit finds there.
  private func click(_ row: DownloadRowView) throws {
    let point = NSPoint(x: 70, y: row.bounds.midY)
    let hit = try #require(row.hitTest(row.convert(point, to: row.superview)))
    #expect(hit === row)
    row.mouseDown(with: try mouse(.leftMouseDown, at: point, in: row))
    row.mouseUp(with: try mouse(.leftMouseUp, at: point, in: row))
  }

  private let everyKind = [
    FakeDownload(id: "run", fileName: "a-very-long-file-name-that-is-cut.txt", received: 1, total: 10, timeLeft: 70),
    FakeDownload(id: "fail", fileName: "fail.txt", state: .interrupted, canResume: true),
    FakeDownload(id: "done", fileName: "done.txt", state: .complete, total: 10, finishedAt: .now),
    FakeDownload(id: "block", fileName: "block.txt", state: .interrupted, failureText: "Blocked"),
  ]

  /// Its layout holds with the most of every kind, in the narrowest sidebar and the
  /// widest: each row 48 pt high and 8 pt apart, with its text before its button, or up to its
  /// end with none.
  @Test func itsLayoutIsSound() throws {
    show(everyKind)
    #expect(list.rows.map(\.downloadID) == ["block", "done", "fail", "run"])
    let height = Metrics.DownloadsList.topReach + 4 * 48 + 3 * 8 + DownloadsListView.reach
    #expect(list.frame.height == height)
    for row in list.rows {
      let end = row.symbolButton.isHidden ? row.bounds.maxX : row.symbolButton.frame.minX
      #expect(row.name.frame.maxX <= end)
    }
    let detached = DownloadsListView(model: w.model, actions: nil, pointer: pointer)
    expectSoundLayout(
      of: detached, sizes: [NSSize(width: 164, height: height), NSSize(width: 500, height: height)])
  }

  /// With nothing to list it says so, in a row's place: with no download, as the last
  /// one goes, and with every file gone, which still counts as seen. A download that
  /// starts takes the message's place.
  @Test func withNothingToListItSaysSo() throws {
    func saysSo() -> Bool { !list.isHidden && !list.message.isHiddenOrHasHiddenAncestor && list.rows.isEmpty }
    show([])
    #expect(saysSo())
    let height = list.frame.height
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    #expect(list.rows.count == 1 && list.message.isHiddenOrHasHiddenAncestor)
    #expect(list.frame.height == height)
    show([])
    #expect(saysSo())
    w.model.showDownloadsList(false)
    settle()
    #expect(list.isHidden)
    let seen = w.browser.commands.filter { $0 == "downloadsSeen" }.count
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, finishedAt: .now)], gone: ["a"])
    #expect(saysSo())
    #expect(w.browser.commands.filter { $0 == "downloadsSeen" }.count > seen)
    let detached = DownloadsListView(model: w.model, actions: nil, pointer: pointer)
    expectSoundLayout(of: detached, sizes: [NSSize(width: 164, height: height), NSSize(width: 500, height: height)])
  }

  /// A download's progress and its end show with nothing telling the list, in the
  /// next layout pass.
  @Test func aRowFollowsItsDownload() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let row = try row("a")
    #expect(row.accessibilityValue() as? Double == 0.1)
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", received: 6, total: 10)])
    window.contentView?.layoutSubtreeIfNeeded()
    #expect(try self.row("a") === row)
    #expect(row.accessibilityValue() as? Double == 0.6)
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10, finishedAt: .now)])
    #expect(row.control == .showInFinder)
    #expect(row.accessibilityRole() == .button)
    #expect(row.accessibilityLabel() == "a.txt, 1 second ago")
  }

  /// A status with no room for all of it is in the row's tooltip, and one that
  /// fits isn't, as the download changes.
  @Test func aStatusCutShortHasATooltip() throws {
    let long = "Cancelled by an extension you installed"
    show([
      FakeDownload(id: "a", fileName: "a.txt", state: .interrupted, failureText: "Blocked"),
      FakeDownload(id: "b", fileName: "b.txt", state: .interrupted, failureText: long),
    ])
    #expect(try row("a").statusTooltip == nil)
    #expect(try row("b").statusTooltip == Tooltip(text: long))
    w.browser.setDownloads([FakeDownload(id: "b", fileName: "b.txt", state: .interrupted, failureText: "Blocked")])
    window.contentView?.layoutSubtreeIfNeeded()
    #expect(try row("b").statusTooltip == nil)
  }

  /// Closed, it's out of the pointer's way and of VoiceOver's sight, and its clock
  /// stops; opening it says the downloads were seen.
  @Test func itHidesAsItCloses() {
    #expect(list.isHidden)
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, finishedAt: .now)])
    #expect(!list.isHidden && list.clock != nil)
    #expect(w.browser.commands.contains("downloadsSeen"))
    let top = Metrics.DownloadsList.topReach
    #expect(list.hitTest(list.convert(NSPoint(x: 70, y: top + 20), to: list.superview)) != nil)
    // Above the rows, and under them on the way to the button, it takes no clicks.
    #expect(list.hitTest(list.convert(NSPoint(x: 70, y: top - 3), to: list.superview)) == nil)
    #expect(list.hitTest(list.convert(NSPoint(x: 70, y: list.bounds.maxY - 3), to: list.superview)) == nil)
    w.model.showDownloadsList(false)
    settle()
    #expect(list.isHidden && list.clock == nil)
  }

  /// An open list whose sidebar moves to another place in the window, as when a
  /// revealed one is docked, still shows there.
  @Test func itStaysOpenAsItsSidebarMoves() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, finishedAt: .now)])
    let content = try #require(window.contentView)
    list.removeFromSuperview()
    #expect(list.isHidden && list.clock == nil)
    content.addSubview(constrained: list)
    list.bottomAnchor.constraint(equalTo: content.bottomAnchor).isActive = true
    settle()
    #expect(w.model.isDownloadsListOpen && !list.isHidden && list.clock != nil)
  }

  /// A file moved or renamed since shows its present name. One that's gone isn't
  /// listed, and an older download takes its row.
  @Test func aFileIsShownWhereItIsNow() throws {
    show(
      (0..<6).map { FakeDownload(id: "\($0)", fileName: "\($0).txt", state: .complete, finishedAt: .now) },
      gone: ["0", "2"])
    #expect(list.rows.map(\.downloadID) == ["5", "4", "3", "1"])
    w.model.showDownloadsList(false)
    w.browser.downloadedFiles["1"] = URL(filePath: "/elsewhere/renamed.txt")
    // Put back, as from the Trash.
    w.browser.downloadedFiles["2"] = URL(filePath: "/nowhere/2.txt")
    w.model.showDownloadsList(true)
    settle()
    #expect(list.rows.map(\.downloadID) == ["4", "3", "2", "1"])
    #expect(try row("1").name.stringValue == "renamed.txt")
  }

  /// A file that goes while the list is open leaves it as something is done with it,
  /// and nothing else happens. With the last one gone, the list says so.
  @Test func aFileThatGoesMeanwhileLeavesTheList() throws {
    let downloads = ["a", "b"].map {
      FakeDownload(id: $0, fileName: "\($0).txt", state: .complete, seen: true, finishedAt: .now)
    }
    show(downloads)
    try click(try row("a"))
    #expect(w.browser.commands.last == "openDownload a")
    let commands = w.browser.commands.count
    let a = try row("a")
    w.browser.downloadedFiles["a"] = nil
    try click(a)
    settle()
    #expect(list.rows.map(\.downloadID) == ["b"])
    let b = try row("b")
    w.browser.downloadedFiles = [:]
    #expect(b.menu(for: try mouse(.rightMouseDown, at: .zero, in: b)) == nil)
    #expect(w.browser.commands.count == commands)
    settle()
    #expect(w.model.isDownloadsListOpen && list.rows.isEmpty)
  }

  /// The menu does what it says, and VoiceOver, which sees neither it nor a row's
  /// controls, gets the same actions.
  @Test func eachRowHasAMenu() throws {
    let finder = FakeFinder()
    w.controller.finder = finder
    show(everyKind)
    w.browser.downloadedFiles["run"] = URL(filePath: "/nowhere/run.crdownload")
    let done = ["openDownload done", "showDownload done", "discardDownload done"]
    let acts: [String: (titles: [String], commands: [String])] = [
      "run": (["Show in Finder", "", "Cancel Download"], ["showDownload run", "cancelDownload run"]),
      "fail": (["Remove from List"], ["discardDownload fail"]),
      "block": (["Remove from List"], ["discardDownload block"]),
      "done": (["Open txt", "Copy txt", "Show in Finder", "", "Remove from List", "Move to Trash"], done),
    ]
    for (id, expected) in acts {
      let row = try row(id)
      let menu = try #require(row.menu(for: try mouse(.rightMouseDown, at: .zero, in: row)))
      #expect(menu.items.map(\.title) == expected.titles)
      var count = w.browser.commands.count
      for (index, item) in menu.items.enumerated() where !item.isSeparatorItem { menu.performActionForItem(at: index) }
      #expect(Array(w.browser.commands.dropFirst(count)) == expected.commands)
      count = w.browser.commands.count
      let actions = try #require(row.accessibilityCustomActions())
      let retry = id == "fail" ? ["Retry"] : []
      #expect(actions.map(\.name) == retry + expected.titles.filter { !$0.isEmpty })
      for action in actions { _ = action.handler?() }
      let resumed = id == "fail" ? ["resumeDownload fail"] : []
      #expect(Array(w.browser.commands.dropFirst(count)) == resumed + expected.commands)
    }
    #expect(finder.log == Array(repeating: ["copy /nowhere/done.txt", "trash /nowhere/done.txt"], count: 2).flatMap { $0 })
  }

  /// The list stays open while a row's menu is, with the pointer on the menu.
  @Test func anOpenMenuKeepsTheListOpen() throws {
    show(everyKind)
    let row = try row("fail")
    let event = try mouse(.rightMouseDown, at: .zero, in: row)
    let menu = try #require(row.menu(for: event))
    row.willOpenMenu(menu, with: event)
    #expect(pointer.isHeld)
    row.didCloseMenu(menu, with: event)
    #expect(!pointer.isHeld)
  }

  /// A file moved to the Trash leaves the list.
  @Test func aTrashedFileLeavesTheList() throws {
    let finder = FakeFinder()
    finder.onTrash = { w.browser.downloadedFiles = [:] }
    w.controller.finder = finder
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, finishedAt: .now)])
    w.controller.trashDownload("a")
    #expect(finder.log == ["trash /nowhere/a.txt"])
    settle()
    #expect(list.rows.isEmpty)
  }

  @Test func eachStatesControlActs() throws {
    show(everyKind)
    for id in ["run", "fail", "done", "block"] {
      for button in try row(id).subviewsOfType(IconButton.self) where !button.isHiddenOrHasHiddenAncestor {
        button.onClick()
      }
    }
    #expect(w.browser.commands.suffix(3) == ["cancelDownload run", "resumeDownload fail", "showDownload done"])
  }

  /// A press on Cancel outlasts progress, but not a change of what the
  /// button does: its release doesn't retry a download that failed
  /// meanwhile.
  @Test func aPressOnCancelEndsWhenTheButtonChanges() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let button = try row("a").symbolButton
    let cell = try #require(button.cell)
    // The press, as the button's cell tracks it, and its release.
    func press() { cell.highlight(true, withFrame: button.bounds, in: button) }
    func release() {
      cell.highlight(false, withFrame: button.bounds, in: button)
      button.onClick()
    }
    press()
    show([FakeDownload(id: "a", fileName: "a.txt", received: 5, total: 10)])
    release()
    #expect(w.browser.commands.last == "cancelDownload a")

    press()
    show([FakeDownload(id: "a", fileName: "a.txt", state: .interrupted, canResume: true)])
    let commands = w.browser.commands.count
    release()
    #expect(w.browser.commands.count == commands)
    // The next press retries.
    press()
    release()
    #expect(w.browser.commands.last == "resumeDownload a")
  }

  /// One element per row: a progress indicator while it downloads, a button with a
  /// file to open, and text otherwise.
  @Test func eachRowIsOneElement() throws {
    show(everyKind)
    #expect(list.rows.allSatisfy { $0.accessibilityIdentifier() == "clair.downloadRow" })
    #expect(list.rows.allSatisfy { ($0.accessibilityChildren() ?? []).isEmpty })
    #expect(list.rows.map { $0.accessibilityRole() } == [.staticText, .button, .staticText, .progressIndicator])
    #expect(try row("fail").accessibilityValue() as? String == "fail.txt, Failed")
    #expect(try row("block").accessibilityValue() as? String == "block.txt, Blocked")
  }
}

/// Stands for Finder, and says what it was asked.
private final class FakeFinder: FinderOpener {
  var log: [String] = []
  var onTrash: () -> Void = {}
  func reveal(_ file: URL) { log.append("reveal \(file.path)") }
  func open(folder: URL) { log.append("open \(folder.path)") }
  func copy(_ file: URL) { log.append("copy \(file.path)") }
  func trash(_ file: URL) {
    log.append("trash \(file.path)")
    onTrash()
  }
}

/// The downloads button's click, and the tip for the first download.
@MainActor
@Suite(.serialized)
struct DownloadsButtonTests {
  private let w = PinWindow(suite: "DownloadsButtonTests")
  private let finder = FakeFinder()

  init() { w.controller.finder = finder }

  /// The latest download's file, or the profile's folder with none, or the user's own
  /// Downloads for a profile that asks.
  @Test func aClickShowsTheLatestDownload() throws {
    let profile = try #require(w.model.profileID)
    w.browser.latestDownload = "a"
    w.browser.downloadedFiles["a"] = URL(filePath: "/moved/a.txt")
    w.controller.showLatestDownload()
    w.browser.downloadedFiles = [:]
    w.host.setDownloadDirectory(URL(filePath: "/Users/test/Files"), forProfile: profile)
    w.controller.showLatestDownload()
    w.host.setAsksWhereToSave(true, forProfile: profile)
    w.controller.showLatestDownload()
    #expect(finder.log == ["reveal /moved/a.txt", "open /Users/test/Files", "open \(URL.downloadsDirectory.path)"])
  }

  /// A blank window shows no Space, but has a profile, with its folder.
  @Test func aClickInABlankWindowShowsItsProfilesFolder() {
    let browser = FakeBrowser(host: w.host, isBlank: true)
    let controller = BrowserWindowController(browser: browser, spaces: browser.spaces)
    browser.clairWindow = controller
    controller.finder = finder
    w.host.setDownloadDirectory(URL(filePath: "/Users/test/Files"), forProfile: FakeHost.defaultProfileID)
    controller.showLatestDownload()
    #expect(finder.log == ["open /Users/test/Files"])
  }

  /// The tip shows for the first download that lands on the button, goes as the
  /// list it's about opens, and never comes back.
  @Test func theTipShowsOnce() throws {
    let window = w.controller.browserWindow
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let tip = w.controller.downloadsTip
    defer { tip.close() }
    #expect(DownloadsTipPreference.key == "ClairDownloadsTipShown")
    w.controller.showDownloadsTip()
    #expect(tip.popover?.isShown == true)
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt")])
    w.model.showDownloadsList(true)
    runLoopTurn()
    #expect(tip.popover == nil)
    w.model.showDownloadsList(false)
    w.controller.showDownloadsTip()
    #expect(tip.popover == nil)
  }
}

/// The views in `root` that VoiceOver and the runtime suite read, texts,
/// buttons and progress indicators, in the order AppKit lists them.
@MainActor
func accessibilityElements(in root: NSView) -> [NSView] {
  var found: [NSView] = []
  func walk(_ element: Any) {
    // A text field's element may be its cell.
    guard let element = element as? any NSAccessibilityProtocol,
      let view = (element as? NSCell)?.controlView ?? (element as? NSView), !view.isHiddenOrHasHiddenAncestor
    else { return }
    if let role = element.accessibilityRole(), [.staticText, .button, .menuButton, .progressIndicator].contains(role) {
      found.append(view)
    }
    for child in element.accessibilityChildren() ?? [] { walk(child) }
  }
  for child in root.accessibilityChildren() ?? [] { walk(child) }
  return found
}

extension NSView {
  /// Every view of that type in this one, in order.
  func subviewsOfType<T: NSView>(_ type: T.Type) -> [T] {
    subviews.flatMap { view -> [T] in ((view as? T).map { [$0] } ?? []) + view.subviewsOfType(type) }
  }
}
