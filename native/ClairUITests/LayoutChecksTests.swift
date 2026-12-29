// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Testing

@testable import ClairUI

/// The launch check that AppKit keeps views up to date.
@MainActor
struct ObservationCheckTests {
  @Test func passesWhenAViewFollowsWhatItRead() {
    let probe = ObservationCheck.Probe()
    var reports: [String] = []
    let passed = ObservationCheck.run(view: ObservationCheck.ProbeView(probe), change: { probe.value += 1 }) {
      reports.append($0)
    }
    #expect(passed)
    #expect(reports.isEmpty)
  }

  /// A view that reads nothing stands for a system that doesn't track.
  @Test func logsTheMacOSVersionWhenAViewDoesntFollow() throws {
    let probe = ObservationCheck.Probe()
    var reports: [String] = []
    let passed = ObservationCheck.run(view: NSView(), change: { probe.value += 1 }) { reports.append($0) }
    #expect(!passed)
    let report = try #require(reports.first)
    #expect(reports.count == 1)
    #expect(report.contains(ProcessInfo.processInfo.operatingSystemVersionString))
    #expect(report.contains("NSObservationTrackingEnabled"))
  }
}

/// The layout check that runs in Clair under `CLAIR_LAYOUT_CHECK`.
@MainActor
@Suite(.serialized)
struct LayoutCheckTests {
  /// A view with a place and a height but nothing that decides its width.
  final class Widthless: NSView {}

  private static func window(holding view: NSView, sound: Bool) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 200, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: view)
    var constraints = [
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
      view.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
      view.heightAnchor.constraint(equalToConstant: 20),
    ]
    if sound { constraints.append(view.widthAnchor.constraint(equalToConstant: 50)) }
    NSLayoutConstraint.activate(constraints)
    view.setAccessibilityIdentifier("clair.test")
    content.layoutSubtreeIfNeeded()
    return window
  }

  @Test func namesAViewWithNoWidth() throws {
    let window = Self.window(holding: Widthless(), sound: false)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    var reports: [String] = []
    let check = LayoutCheck(interval: 0) { reports.append($0) }
    check.watch(window)
    check.check()
    check.check()
    let report = try #require(reports.first)
    #expect(reports.count == 1)
    #expect(report.hasPrefix(LayoutCheck.marker))
    #expect(report.contains("Widthless (clair.test) has an ambiguous layout"))
    // Once.
    check.check()
    #expect(reports.count == 1)
  }

  /// A view of the system's private frameworks isn't Clair's to lay out: the
  /// input source's indicator, a remote view in a child window, said it was
  /// ambiguous while an input method was chosen. Made outside its view
  /// service, such a view throws, so the bundle's rule is tested.
  @Test func leavesOutTheSystemsPrivateViews() throws {
    let remote: AnyClass = try #require(NSClassFromString("NSRemoteView"))
    #expect(LayoutCheck.isPrivateSystemBundle(Bundle(for: remote).bundlePath))
    #expect(LayoutCheck.isPrivateSystemBundle("/System/Library/PrivateFrameworks/ViewBridge.framework"))
    #expect(!LayoutCheck.isPrivateSystemBundle(Bundle(for: NSTextField.self).bundlePath))
    #expect(!LayoutCheck.isPrivateSystemView(Widthless()))
    #expect(!LayoutCheck.isPrivateSystemView(NSTextField()))
  }

  /// A popover's window and a child panel, such as the tab switcher's, are
  /// the watched window's child windows, which the check walks too.
  @Test func namesAViewInAPopoverAndInAChildPanel() throws {
    let window = Self.window(holding: Widthless(), sound: true)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let anchor = try #require(window.contentView?.subviews.first)
    let content = NSViewController()
    content.view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 60))
    let inPopover = Widthless()
    content.view.addSubview(constrained: inPopover)
    NSLayoutConstraint.activate([
      inPopover.leadingAnchor.constraint(equalTo: content.view.leadingAnchor),
      inPopover.topAnchor.constraint(equalTo: content.view.topAnchor),
      inPopover.heightAnchor.constraint(equalToConstant: 20),
    ])
    inPopover.setAccessibilityIdentifier("clair.inPopover")
    let popover = NSPopover()
    popover.behavior = .applicationDefined
    popover.animates = false
    popover.contentViewController = content
    popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
    defer { popover.close() }
    let panel = Self.window(holding: Widthless(), sound: false)
    panel.contentView?.subviews.first?.setAccessibilityIdentifier("clair.inPanel")
    window.addChildWindow(panel, ordered: .above)
    defer { window.removeChildWindow(panel) }
    RunLoop.main.run(until: .now + 0.2)
    content.view.layoutSubtreeIfNeeded()
    #expect(window.childWindows?.contains { $0 === content.view.window } == true)
    var reports: [String] = []
    let check = LayoutCheck(interval: 0) { reports.append($0) }
    check.watch(window)
    check.check()
    check.check()
    #expect(reports.contains { $0.contains("Widthless (clair.inPopover) has an ambiguous layout") }, "\(reports)")
    #expect(reports.contains { $0.contains("Widthless (clair.inPanel) has an ambiguous layout") }, "\(reports)")
  }

  @Test func passesASoundLayout() {
    let window = Self.window(holding: Widthless(), sound: true)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    var reports: [String] = []
    let check = LayoutCheck(interval: 0) { reports.append($0) }
    check.watch(window)
    check.check()
    check.check()
    #expect(reports.isEmpty)
  }

  /// Regression: the runtime suite failed on "CapsuleLabelView (clair.toast)
  /// has an ambiguous layout, at {{0, 0}, {0, 0}}". AppKit hadn't laid the
  /// window out yet in the turn the toast was added, and a label has no size
  /// in the layout before its first pass, so a sound view read as ambiguous.
  @Test func passesASoundViewAddedSinceTheLastLayoutPass() throws {
    let window = Self.window(holding: Widthless(), sound: true)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let content = try #require(window.contentView)
    let toast = CapsuleLabelView(
      text: "Cannot Add New Pane", font: CapsuleLabelView.toastFont, identifier: "clair.toast")
    content.addSubview(constrained: toast)
    NSLayoutConstraint.activate([
      toast.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      toast.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
    var reports: [String] = []
    let check = LayoutCheck(interval: 0) { reports.append($0) }
    check.watch(window)
    check.check()
    check.check()
    #expect(reports.isEmpty, "\(reports)")
  }

  /// Regression: the runtime suite failed on "CommandBarPanelView
  /// (clair.commandBar) has an ambiguous layout", with every view in it at its
  /// right place: one read, between a change and the layout engine's next
  /// solution. Only a view still ambiguous at the next look is reported.
  @Test func passesAViewAmbiguousForAMoment() throws {
    let window = Self.window(holding: Widthless(), sound: false)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let view = try #require(window.contentView?.subviews.first)
    var reports: [String] = []
    let check = LayoutCheck(interval: 0) { reports.append($0) }
    check.watch(window)
    check.check()
    view.widthAnchor.constraint(equalToConstant: 50).isActive = true
    check.check()
    check.check()
    #expect(reports.isEmpty, "\(reports)")
  }

  /// Once started, it checks after the run loop's turn, without being asked,
  /// and looks again at an ambiguous view well before the next second's check.
  @Test func checksAfterATurnOfTheRunLoop() {
    let window = Self.window(holding: Widthless(), sound: false)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    var reports: [String] = []
    let check = LayoutCheck(interval: 1) {
      reports.append($0)
      CFRunLoopStop(CFRunLoopGetMain())
    }
    check.watch(window)
    check.startObserving()
    defer { check.stopObserving() }
    // Until the report, with no turn of the test's own to look again in.
    CFRunLoopRunInMode(.defaultMode, 0.8, false)
    #expect(reports.count == 1)
  }

  @Test func isOffWithoutTheVariable() {
    #expect(!LayoutCheck.isOn(in: [:]))
    #expect(!LayoutCheck.isOn(in: ["CLAIR_LAYOUT_CHECK": ""]))
    #expect(!LayoutCheck.isOn(in: ["CLAIR_LAYOUT_CHECK": "0"]))
    #expect(LayoutCheck.isOn(in: ["CLAIR_LAYOUT_CHECK": "1"]))
    // The test process's environment hasn't it, so nothing starts.
    #expect(LayoutCheck.start(environment: [:]) == nil)
    #expect(LayoutCheck.current == nil)
  }
}

/// The unit tests' own check, `expectSoundLayout`.
@MainActor
@Suite(.serialized)
struct SoundLayoutTests {
  private let sizes = [NSSize(width: 120, height: 40), NSSize(width: 600, height: 80)]

  @Test func failsOnAnAmbiguousView() async {
    let container = NSView()
    let loose = NSView()
    container.addSubview(constrained: loose)
    // A place, and no size.
    NSLayoutConstraint.activate([
      loose.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      loose.topAnchor.constraint(equalTo: container.topAnchor),
    ])
    let faults = await layoutFaults(of: container, sizes: sizes)
    #expect(faults.count == 2, "\(faults)")
    #expect(faults.allSatisfy { $0.contains("NSView has an ambiguous layout") })
  }

  /// Two required widths that don't fit the container fail at the small size
  /// only (`native-layer`, "Constraints that conflict at a small size").
  @Test func failsAtTheSizeThatConflicts() async {
    let container = NSView()
    let first = NSView(), second = NSView()
    for view in [first, second] { container.addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      first.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      second.leadingAnchor.constraint(equalTo: first.trailingAnchor),
      second.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
      first.widthAnchor.constraint(equalToConstant: 100), second.widthAnchor.constraint(equalToConstant: 100),
      first.topAnchor.constraint(equalTo: container.topAnchor), second.topAnchor.constraint(equalTo: container.topAnchor),
      first.heightAnchor.constraint(equalToConstant: 10), second.heightAnchor.constraint(equalToConstant: 10),
    ])
    let faults = await layoutFaults(
      of: container, sizes: [NSSize(width: 164, height: 40), NSSize(width: 500, height: 40)])
    #expect(!faults.isEmpty)
    #expect(faults.allSatisfy { $0.contains("at 164 × 40") }, "\(faults)")
  }

  @Test func passesASoundStackView() async {
    let stack = NSStackView(views: [NSTextField.label("A label"), NSImageView.symbol("plus", size: 16)])
    stack.orientation = .horizontal
    stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
    // Narrower than its content: the label cuts its text short.
    let faults = await layoutFaults(of: stack, sizes: [NSSize(width: 60, height: 30), NSSize(width: 600, height: 30)])
    #expect(faults.isEmpty)
  }

  /// A log that can't be read fails the check: no pass is taken for one
  /// without conflicts.
  @Test func failsWhenTheLogCantBeRead() {
    struct Unreadable: Error {}
    let stack = NSStackView(views: [NSTextField.label("A label")])
    let faults = layoutFaults(of: stack, sizes: sizes) { _ in throw Unreadable() }
    #expect(faults.count == 1, "\(faults)")
    #expect(faults.allSatisfy { $0.contains("couldn't be read from the process's log") })
    // So is a log without the helper's marks.
    let unmarked = layoutFaults(of: stack, sizes: sizes) { _ in [] }
    #expect(unmarked.count == 1 && unmarked[0].contains("marks"), "\(unmarked)")
  }

  /// Regression: the merge queue failed `failsOnAnAmbiguousView` on a log with
  /// "6 of the helper's 3 marks". The log can return its newest entries twice.
  @Test func anEntryTheLogReturnsTwiceCountsOnce() {
    let error = LayoutLogEntry(date: Date(timeIntervalSince1970: 1), message: "conflict")
    let later = LayoutLogEntry(date: Date(timeIntervalSince1970: 2), message: "conflict")
    let read: [LayoutLogRecord] = [
      .mark("a 0"), .mark("a 0"), .error(error), .error(error), .error(later), .mark("a 1"), .mark("a 1"),
    ]
    #expect(withoutRepeats(read) == [.mark("a 0"), .error(error), .error(later), .mark("a 1")])
  }

  /// The helper records an issue for each fault.
  @Test func recordsEachFault() {
    let container = NSView()
    container.addSubview(constrained: NSView())
    withKnownIssue {
      expectSoundLayout(of: container, sizes: sizes)
    }
  }

  /// With the log left to the end of the test, a conflict is recorded then,
  /// and a sound view records nothing.
  @Test func aReadLeftToTheEndOfTheTestRecordsTheConflict() async {
    let container = NSView()
    let first = NSView(), second = NSView()
    for view in [first, second] { container.addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      first.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      first.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      first.topAnchor.constraint(equalTo: container.topAnchor),
      first.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      second.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      second.topAnchor.constraint(equalTo: container.topAnchor),
      second.widthAnchor.constraint(equalToConstant: 10), second.heightAnchor.constraint(equalToConstant: 10),
      first.widthAnchor.constraint(equalToConstant: 300),
    ])
    let conflicting = LayoutLogChecks()
    LayoutLogChecks.$current.withValue(conflicting) {
      expectSoundLayout(of: container, sizes: sizes)
    }
    // Only AppKit's conflict is expected: a log that couldn't be read fails.
    await withKnownIssue {
      await conflicting.resolve()
    } matching: { issue in
      issue.comments.contains { $0.rawValue.hasPrefix("AppKit at ") }
    }
    let sound = LayoutLogChecks()
    LayoutLogChecks.$current.withValue(sound) {
      expectSoundLayout(of: NSStackView(views: [NSTextField.label("A label")]), sizes: sizes)
    }
    await sound.resolve()
  }
}
