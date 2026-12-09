// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What the downloads list says about a download, and what its row offers.
@MainActor
struct DownloadsLogicTests {
  @Test func eachStateHasItsStatus() {
    let format = ByteCountFormatter()
    #expect(
      DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a", received: 50, total: 100))
        == "\(format.string(fromByteCount: 50)) of \(format.string(fromByteCount: 100))")
    #expect(DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a")) == "Downloading…")
    #expect(DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a", state: .paused)) == "Paused")
    #expect(
      DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a", state: .complete, total: 200_000))
        == ByteCountFormatter.string(fromByteCount: 200_000, countStyle: .file))
    #expect(DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a", state: .cancelled)) == "Cancelled")
    #expect(DownloadsLogic.status(for: FakeDownload(id: "a", fileName: "a", state: .interrupted)) == "Failed")
  }

  @Test func eachStateHasItsControl() {
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", needsDecision: true)) == .decision)
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a")) == .cancel)
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", state: .paused)) == .cancel)
    #expect(
      DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", state: .interrupted, canResume: true)) == .retry)
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", state: .interrupted)) == .none)
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", state: .complete)) == .showInFinder)
    #expect(DownloadsLogic.control(for: FakeDownload(id: "a", fileName: "a", state: .cancelled)) == .none)
  }

  @Test func onlyADownloadOfAKnownSizeShowsABar() {
    #expect(DownloadsLogic.showsProgress(FakeDownload(id: "a", fileName: "a", received: 1, total: 2)))
    #expect(!DownloadsLogic.showsProgress(FakeDownload(id: "a", fileName: "a")))
    #expect(!DownloadsLogic.showsProgress(FakeDownload(id: "a", fileName: "a", state: .paused, received: 1, total: 2)))
  }
}

/// The downloads list in its popover's content, on the window's model
/// (migrate-window-to-appkit D5).
@MainActor
@Suite(.serialized)
struct DownloadsListTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "DownloadsListTests")
  private let controller: DownloadsListViewController
  private let window: NSWindow
  private let sizes = SizeLog()

  final class SizeLog {
    var sets: [CGSize] = []
  }

  init() {
    controller = DownloadsListViewController(model: w.model, actions: w.controller)
    let view = controller.view
    window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    Self.windows.append(window)
    let list = try? #require(view as? DownloadsListView)
    let original = list?.onSizeChange
    list?.onSizeChange = { [sizes] size in
      sizes.sets.append(size)
      original?(size)
    }
    settle()
  }

  private var list: DownloadsListView { controller.view as! DownloadsListView }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    list.layoutSubtreeIfNeeded()
  }

  private func show(_ downloads: [FakeDownload]) {
    w.browser.setDownloads(downloads)
    settle()
  }

  private func elements(in view: NSView) -> [NSView] { accessibilityElements(in: view) }

  private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in view: NSView) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  /// Clicks the row away from its controls, through what AppKit finds there.
  private func click(_ row: DownloadRowView) throws {
    let point = NSPoint(x: row.bounds.midX - 60, y: row.bounds.midY)
    let hit = try #require(row.hitTest(row.convert(point, to: row.superview)))
    #expect(hit === row)
    row.mouseDown(with: try mouse(.leftMouseDown, at: point, in: row))
    row.mouseUp(with: try mouse(.leftMouseUp, at: point, in: row))
  }

  @Test func withNoDownloadsItSaysSo() throws {
    let labels = elements(in: list)
    #expect(labels.count == 2)
    #expect(labels.first is TextLabel)
    #expect((labels.first as? TextLabel)?.stringValue == "No recent downloads")
    #expect(labels.last?.accessibilityRole() == .button)
    #expect(labels.last?.accessibilityLabel() == "Show All Downloads")
    #expect(list.contentSize == CGSize(width: 240, height: 73))
    #expect(controller.preferredContentSize == CGSize(width: 240, height: 73))
  }

  /// 240 pt wide, or as wide as a longer "Show All Downloads" needs.
  @Test func itGrowsForALongerShowAll() {
    #expect(DownloadsListView.width(showAllWidth: 120) == 240)
    #expect(DownloadsListView.width(showAllWidth: 216) == 240)
    #expect(DownloadsListView.width(showAllWidth: 250.4) == 275)
  }

  @Test func itShowsTheNewestEight() {
    show((0..<10).map { FakeDownload(id: "d\($0)", fileName: "\($0).txt", state: .complete, total: 10) })
    #expect(list.rows.map(\.downloadID) == (0..<8).map { "d\($0)" })
    #expect(list.rows.allSatisfy { !$0.isHidden })
    #expect(!elements(in: list).contains { $0.accessibilityValue() as? String == "No recent downloads" })
  }

  /// Heights on macOS 27.2: 88 with a finished download, 39 more for each
  /// further one, and a bar's 22 more.
  @Test func itsHeightFollowsTheDownloads() {
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10)])
    #expect(controller.preferredContentSize.height == 88)
    show([
      FakeDownload(id: "b", fileName: "b.txt", state: .complete, total: 10),
      FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10),
    ])
    #expect(controller.preferredContentSize.height == 127)
    show([
      FakeDownload(id: "b", fileName: "b.txt", received: 5, total: 10),
      FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10),
    ])
    #expect(controller.preferredContentSize.height == 149)
    #expect(list.rows.first?.frame.height == 53)
  }

  @Test func theSizeIsSetOnlyWhenItChanges() {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let sets = sizes.sets.count
    for received in 2..<6 { show([FakeDownload(id: "a", fileName: "a.txt", received: Int64(received), total: 10)]) }
    #expect(sizes.sets.count == sets)
  }

  @Test func aRowKeepsItsViewAsItProgresses() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let row = try #require(list.rows.first)
    show([FakeDownload(id: "a", fileName: "a.txt", received: 5, total: 10)])
    #expect(list.rows.first === row)
    #expect(row.accessibilityValue() as? NSNumber == 0.5)
  }

  @Test func eachStatesControlActs() throws {
    show([
      FakeDownload(id: "run", fileName: "run.txt", received: 1, total: 10),
      FakeDownload(id: "fail", fileName: "fail.txt", state: .interrupted, canResume: true),
      FakeDownload(id: "done", fileName: "done.txt", state: .complete, total: 10),
      FakeDownload(id: "warn", fileName: "warn.txt", needsDecision: true),
    ])
    for row in list.rows {
      let controls = row.subviewsOfType(NSControl.self).filter { !$0.isHiddenOrHasHiddenAncestor && !($0 is NSTextField) }
      for control in controls {
        if let button = control as? IconButtonView {
          button.onClick()
        } else if let button = control as? NSButton {
          button.performClick(nil)
        }
      }
    }
    #expect(
      w.browser.commands.suffix(5) == [
        "cancelDownload run", "resumeDownload fail", "showDownload done", "keepDownload warn", "discardDownload warn",
      ])
  }

  @Test func aClickOpensADownloadThatsDone() throws {
    show([
      FakeDownload(id: "run", fileName: "run.txt", received: 1, total: 10),
      FakeDownload(id: "done", fileName: "done.txt", state: .complete, total: 10),
    ])
    let commands = w.browser.commands.count
    try click(list.rows[0])
    #expect(w.browser.commands.count == commands)
    try click(list.rows[1])
    #expect(w.browser.commands.last == "openDownload done")
  }

  private func symbolButton(_ row: DownloadRowView) throws -> IconButtonView {
    try #require(row.subviewsOfType(IconButtonView.self).first { !$0.isHiddenOrHasHiddenAncestor })
  }

  /// A press on Cancel outlasts progress, but not a change of what the
  /// button does: its release doesn't retry a download that failed
  /// meanwhile.
  @Test func aPressOnCancelEndsWhenTheButtonChanges() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    var button = try symbolButton(try #require(list.rows.first))
    let middle = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
    button.mouseDown(with: try mouse(.leftMouseDown, at: middle, in: button))
    show([FakeDownload(id: "a", fileName: "a.txt", received: 5, total: 10)])
    button.mouseUp(with: try mouse(.leftMouseUp, at: middle, in: button))
    #expect(w.browser.commands.last == "cancelDownload a")

    button = try symbolButton(try #require(list.rows.first))
    button.mouseDown(with: try mouse(.leftMouseDown, at: middle, in: button))
    show([FakeDownload(id: "a", fileName: "a.txt", state: .interrupted, canResume: true)])
    let commands = w.browser.commands.count
    button.mouseUp(with: try mouse(.leftMouseUp, at: middle, in: button))
    #expect(w.browser.commands.count == commands)
  }

  /// VoiceOver doesn't see a row's controls, so the row offers what they do.
  @Test func aRowOffersItsControlsActions() throws {
    show([
      FakeDownload(id: "run", fileName: "run.txt", received: 1, total: 10),
      FakeDownload(id: "fail", fileName: "fail.txt", state: .interrupted, canResume: true),
      FakeDownload(id: "done", fileName: "done.txt", state: .complete, total: 10),
      FakeDownload(id: "warn", fileName: "warn.txt", needsDecision: true),
      FakeDownload(id: "gone", fileName: "gone.txt", state: .cancelled),
    ])
    let actions = list.rows.map { $0.accessibilityCustomActions() ?? [] }
    #expect(actions.map { $0.map(\.name) } == [["Cancel"], ["Retry"], ["Show in Finder"], ["Keep", "Delete"], []])
    for action in actions.joined() { _ = action.handler?() }
    #expect(
      w.browser.commands.suffix(5) == [
        "cancelDownload run", "resumeDownload fail", "showDownload done", "keepDownload warn", "discardDownload warn",
      ])
  }

  @Test func showAllOpensTheDownloadsPage() {
    list.showAll.onClick()
    #expect(w.browser.commands.last == "open chrome://downloads/ \(OpenDisposition.newForegroundTab.rawValue)")
  }

  /// One element per row: a progress indicator with its bar, a button with a
  /// control, and text otherwise.
  @Test func eachRowIsOneElement() throws {
    show([
      FakeDownload(id: "run", fileName: "run.txt", received: 100_000, total: 200_000),
      FakeDownload(id: "fail", fileName: "fail.txt", state: .interrupted, canResume: true),
      FakeDownload(id: "done", fileName: "done.txt", state: .complete, total: 200_000),
      FakeDownload(id: "gone", fileName: "gone.txt", state: .cancelled),
      FakeDownload(id: "warn", fileName: "warn.txt", needsDecision: true),
    ])
    let rows = list.rows
    #expect(rows.allSatisfy { $0.accessibilityIdentifier() == "clair.downloadRow" })
    #expect(rows.allSatisfy { ($0.accessibilityChildren() ?? []).isEmpty })
    let format = ByteCountFormatter()
    let status = "\(format.string(fromByteCount: 100_000)) of \(format.string(fromByteCount: 200_000))"
    #expect(rows[0].accessibilityRole() == .progressIndicator)
    #expect(rows[0].accessibilityLabel() == "run.txt, \(status), Close")
    #expect(rows[0].accessibilityValue() as? NSNumber == 0.5)
    #expect(rows[1].accessibilityRole() == .button)
    #expect(rows[1].accessibilityLabel() == "fail.txt, Failed, Refresh")
    #expect(rows[2].accessibilityRole() == .button)
    #expect(
      rows[2].accessibilityLabel()
        == "done.txt, \(ByteCountFormatter.string(fromByteCount: 200_000, countStyle: .file)), Search")
    #expect(rows[3].accessibilityRole() == .staticText)
    #expect(rows[3].accessibilityLabel() == nil)
    #expect(rows[3].accessibilityValue() as? String == "gone.txt, Cancelled")
    #expect(rows[4].accessibilityRole() == .button)
    #expect(rows[4].accessibilityLabel() == "warn.txt, This file may be dangerous, Keep, Delete")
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
