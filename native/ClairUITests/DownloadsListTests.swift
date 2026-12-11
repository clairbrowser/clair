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

  init() {
    controller = DownloadsListViewController(model: w.model, actions: w.controller)
    let view = controller.view
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: controller.preferredContentSize), styleMask: .borderless,
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    Self.windows.append(window)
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

  /// The column's views' heights and the gaps between them, 12 pt above
  /// and below.
  private func height(of views: [NSView]) -> CGFloat {
    views.map { $0.alignmentRect(forFrame: $0.frame).height }.reduce(0, +) + CGFloat(views.count - 1) * 8 + 24
  }

  @Test func withNoDownloadsItSaysSo() throws {
    let labels = elements(in: list)
    #expect(labels.count == 2)
    #expect((labels.first as? NSTextField)?.stringValue == "No recent downloads")
    #expect(labels.last?.accessibilityRole() == .button)
    #expect(labels.last?.accessibilityLabel() == "Show All Downloads")
    let divider = try #require(list.subviewsOfType(NSBox.self).first)
    #expect(controller.preferredContentSize.width == 240)
    #expect(controller.preferredContentSize.height == height(of: [list.empty, divider, list.showAll]))
  }

  /// 240 pt wide, or as wide as a longer "Show All Downloads" needs, 12 pt
  /// each side.
  @Test func itGrowsForALongerShowAll() {
    list.showAll.label.stringValue = String(repeating: "Show All Downloads ", count: 3)
    list.needsUpdateConstraints = true
    let size = list.contentSize()
    let text = list.showAll.label.intrinsicContentSize.width
    #expect(text > 240 && abs(size.width - (text + 24)) <= 0.5, "\(size) for \(text)")
  }

  @Test func itShowsTheNewestEight() {
    show((0..<10).map { FakeDownload(id: "d\($0)", fileName: "\($0).txt", state: .complete, total: 10) })
    #expect(list.rows.map(\.downloadID) == (0..<8).map { "d\($0)" })
    #expect(list.rows.allSatisfy { !$0.isHidden })
    #expect(!elements(in: list).contains { $0.accessibilityValue() as? String == "No recent downloads" })
  }

  /// The list is as tall as its rows, each 8 pt apart, and a bar adds its
  /// height and 2 pt to its row.
  @Test func itsHeightFollowsTheDownloads() throws {
    let divider = try #require(list.subviewsOfType(NSBox.self).first)
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10)])
    let one = controller.preferredContentSize.height
    #expect(one == height(of: list.rows + [divider, list.showAll]))
    let row = try #require(list.rows.first).frame.height
    show([
      FakeDownload(id: "b", fileName: "b.txt", state: .complete, total: 10),
      FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10),
    ])
    #expect(controller.preferredContentSize.height == one + row + 8)
    show([
      FakeDownload(id: "b", fileName: "b.txt", received: 5, total: 10),
      FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10),
    ])
    let first = try #require(list.rows.first)
    #expect(first.frame.height == first.name.frame.height + 2 + first.status.frame.height + 2 + first.bar.frame.height)
    #expect(controller.preferredContentSize.height == height(of: list.rows + [divider, list.showAll]))
    #expect(controller.preferredContentSize.height > one + row + 8)
  }

  @Test func theSizeIsSetOnlyWhenItChanges() {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let sets = controller.sizeSets
    for received in 2..<6 { show([FakeDownload(id: "a", fileName: "a.txt", received: Int64(received), total: 10)]) }
    #expect(controller.sizeSets == sets)
  }

  /// A long name is cut short in its middle, and a long status wraps, both
  /// inside the list's width (adopt-idiomatic-appkit-window D6).
  @Test func aLongNameIsCutAndALongStatusWraps() throws {
    let name = String(repeating: "a-very-long-file-name-", count: 6) + ".zip"
    show([FakeDownload(id: "a", fileName: name, state: .complete, total: 10)])
    let row = try #require(list.rows.first)
    #expect(controller.preferredContentSize.width == 240)
    #expect(row.name.lineBreakMode == .byTruncatingMiddle)
    #expect(row.frame.maxX <= list.bounds.maxX - 12)
    let warning = String(repeating: "This file may be dangerous. ", count: 4)
    show([FakeDownload(id: "a", fileName: "a.zip", needsDecision: true, warning: warning)])
    #expect(controller.preferredContentSize.width == 240)
    #expect(row.status.frame.height > row.name.frame.height)
    #expect(row.frame.maxX <= list.bounds.maxX - 12)
  }

  /// A bar fills the text's room up to the row's control, 8 pt each side of
  /// the empty gap between; without one, the gap takes the room the text
  /// leaves.
  @Test func aBarFillsTheRowUpToItsControl() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 5, total: 10)])
    let row = try #require(list.rows.first)
    let bar = row.convert(row.bar.bounds, from: row.bar)
    let button = row.convert(row.symbolButton.bounds, from: row.symbolButton)
    #expect(nearly(button.minX - bar.maxX, 16, in: row), "\(bar) \(button)")
    #expect(nearly(button.maxX, row.bounds.maxX, in: row))
    show([FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10)])
    let name = row.convert(row.name.alignmentRect(forFrame: row.name.bounds), from: row.name)
    let finder = row.convert(row.symbolButton.bounds, from: row.symbolButton)
    #expect(finder.minX - name.maxX > 16 && nearly(finder.maxX, row.bounds.maxX, in: row))
  }

  /// Its layout holds with no download, and with the most of every kind
  /// (adopt-idiomatic-appkit-window D12).
  @Test func itsLayoutIsSound() {
    let empty = DownloadsListView(model: w.model, actions: nil)
    expectSoundLayout(of: empty, sizes: [empty.contentSize()])
    w.browser.setDownloads(
      (0..<8).map { index in
        switch index % 4 {
        case 0: FakeDownload(id: "\(index)", fileName: "run.txt", received: 1, total: 10)
        case 1: FakeDownload(id: "\(index)", fileName: "fail.txt", state: .interrupted, canResume: true)
        case 2: FakeDownload(id: "\(index)", fileName: "done.txt", state: .complete, total: 10)
        default: FakeDownload(id: "\(index)", fileName: "warn.txt", needsDecision: true)
        }
      })
    let full = DownloadsListView(model: w.model, actions: nil)
    let size = full.contentSize()
    expectSoundLayout(of: full, sizes: [size])
    #expect(full.rows.count == 8)
  }

  /// A download's progress and its end show with nothing telling the list,
  /// in the next layout pass (adopt-idiomatic-appkit-window D9).
  @Test func aRowFollowsItsDownload() throws {
    let view = DownloadsListView(model: w.model, actions: nil)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: view.contentSize()), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    defer { window.close() }
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    view.layoutSubtreeIfNeeded()
    let row = try #require(view.rows.first)
    #expect(row.bar.doubleValue == 0.1 && !row.bar.isHidden)
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", received: 6, total: 10)])
    view.layoutSubtreeIfNeeded()
    #expect(view.rows.first === row)
    #expect(row.bar.doubleValue == 0.6)
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: .complete, total: 10)])
    view.layoutSubtreeIfNeeded()
    #expect(row.bar.isHidden)
    #expect(row.control == .showInFinder)
    #expect(row.status.stringValue == ByteCountFormatter.string(fromByteCount: 10, countStyle: .file))
    #expect(row.accessibilityRole() == .button)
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
        if let button = control as? IconButton {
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

  /// A press on Cancel outlasts progress, but not a change of what the
  /// button does: its release doesn't retry a download that failed
  /// meanwhile.
  @Test func aPressOnCancelEndsWhenTheButtonChanges() throws {
    show([FakeDownload(id: "a", fileName: "a.txt", received: 1, total: 10)])
    let button = try #require(list.rows.first).symbolButton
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
