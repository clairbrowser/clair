// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import OSLog
import Testing

@testable import ClairUI

/// Fails the test when `view`, laid out at each of `sizes`, has a view with
/// an ambiguous layout or constraints AppKit can't all satisfy. Call it at
/// the smallest and the largest size the view can take.
///
/// The view, which has no superview yet, is pinned to the edges of an
/// off-screen window's content at each size, and taken out again after.
/// AppKit reports a conflict only in its log, not to the caller: the helper
/// reads the process's own log for AppKit's layout errors logged during the
/// pass (`com.apple.AppKit`, category `Layout`).
///
/// Reading the log takes over a second whatever it holds. In a suite with
/// the `.readsTheLayoutLogAfterEachTest` trait, the helper leaves the read
/// to the end of the test, off the main thread and shared with the other
/// tests waiting for one: a conflict then fails the test once its body has
/// run. Without the trait it reads before it returns.
@MainActor
func expectSoundLayout(of view: NSView, sizes: [NSSize], sourceLocation: SourceLocation = #_sourceLocation) {
  let run = LayoutRun(of: view, sizes: sizes)
  for fault in run.ambiguous { Issue.record(Comment(rawValue: fault), sourceLocation: sourceLocation) }
  if let checks = LayoutLogChecks.current {
    checks.add(run, sourceLocation)
  } else {
    for fault in run.logFaults(in: { try layoutLog(since: run.start) }) {
      Issue.record(Comment(rawValue: fault), sourceLocation: sourceLocation)
    }
  }
}

/// `expectSoundLayout` for a view controller's view.
@MainActor
func expectSoundLayout(
  of controller: NSViewController, sizes: [NSSize], sourceLocation: SourceLocation = #_sourceLocation
) {
  expectSoundLayout(of: controller.view, sizes: sizes, sourceLocation: sourceLocation)
}

/// What `expectSoundLayout` fails on, one line each: each ambiguous view and
/// each of AppKit's layout errors, with the size it was laid out at, and a
/// read of the log that failed. The log is read off the main thread, in the
/// read the tests waiting share.
@MainActor
func layoutFaults(of view: NSView, sizes: [NSSize]) async -> [String] {
  let run = LayoutRun(of: view, sizes: sizes)
  let log: Result<[LayoutLogRecord], any Error>
  do {
    log = .success(try await LayoutLogReader.shared.records(since: run.start))
  } catch {
    log = .failure(error)
  }
  return run.ambiguous + run.logFaults(in: { try log.get() })
}

/// `layoutFaults` with the log `readLog` reads, the helper's marks and
/// AppKit's layout errors since a date, for a test of the helper.
@MainActor
func layoutFaults(of view: NSView, sizes: [NSSize], readLog: (Date) throws -> [LayoutLogRecord]) -> [String] {
  let run = LayoutRun(of: view, sizes: sizes)
  return run.ambiguous + run.logFaults(in: { try readLog(run.start) })
}

/// A view laid out at each of some sizes: the views found ambiguous, and
/// where AppKit's errors for each size are in the process's log.
///
/// The log is read once, after the last size. The run logs a mark before
/// each size's pass and one after the last, and an error belongs to the size
/// whose mark it follows.
struct LayoutRun: Sendable {
  /// Each ambiguous view, with the size it was laid out at.
  private(set) var ambiguous: [String] = []
  /// From when to read the log: a little before the first mark, since the
  /// log's clock and `Date()` differ by a fraction of a millisecond.
  let start = Date().addingTimeInterval(-1)
  private let id = UUID().uuidString
  private let sizes: [String]

  @MainActor
  init(of view: NSView, sizes: [NSSize]) {
    self.sizes = sizes.map { "at \(Int($0.width)) × \(Int($0.height))" }
    let first = sizes.first ?? NSSize(width: 100, height: 100)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: first), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    // The view's container has a frame of its own, as a container that sets
    // frames gives its constrained subview: a window would grow to fit
    // constraints that don't, and hide the conflict.
    let content = NSView(frame: NSRect(origin: .zero, size: first))
    window.contentView = NSView()
    window.contentView?.addSubview(content)
    // AppKit may solve the constraints, and report a conflict, as soon as the
    // view is in the window: the first size's faults count from here.
    logMark(0)
    content.addSubview(constrained: view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      view.topAnchor.constraint(equalTo: content.topAnchor),
      view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
    for (index, size) in sizes.enumerated() {
      if index > 0 { logMark(index) }
      window.setContentSize(size)
      content.setFrameSize(size)
      content.layoutSubtreeIfNeeded()
      // A view whose layout settles over a few turns, as one that reads the
      // model in `layout()`, settles here too.
      runLoopTurn()
      content.layoutSubtreeIfNeeded()
      for ambiguous in LayoutCheck.ambiguousViews(in: view) {
        self.ambiguous.append("\(LayoutCheck.name(of: ambiguous)) has an ambiguous layout \(self.sizes[index])")
      }
    }
    logMark(sizes.count)
    view.removeFromSuperview()
    window.contentView = nil
  }

  private func mark(_ index: Int) -> String { "\(id) \(index)" }

  private func logMark(_ index: Int) {
    layoutMarks.notice("\(mark(index), privacy: .public)")
  }

  /// AppKit's layout errors between the run's marks in what `readLog`
  /// returns, with the size each was logged at. A log that can't be read,
  /// or that lacks one of the marks, is a fault of its own: a pass without
  /// AppKit's report would say nothing about conflicts.
  func logFaults(in readLog: () throws -> [LayoutLogRecord]) -> [String] {
    guard !sizes.isEmpty else { return [] }
    var faults: [String] = []
    do {
      var current: Int?
      var found = 0
      for record in try readLog() {
        switch record {
        case .mark(let text):
          guard let index = (0...sizes.count).first(where: { mark($0) == text }) else { continue }
          current = index < sizes.count ? index : nil
          found += 1
        case .error(let entry):
          if let current { faults.append("AppKit \(sizes[current]): \(entry.message.prefix(600))") }
        }
      }
      if found != sizes.count + 1 {
        faults.append(
          "AppKit's layout errors couldn't be read from the process's log: it has \(found) of the helper's \(sizes.count + 1) marks"
        )
      }
    } catch {
      faults.append("AppKit's layout errors couldn't be read from the process's log: \(error)")
    }
    return faults
  }
}

/// One of AppKit's layout errors in the process's log.
nonisolated struct LayoutLogEntry: Hashable, Sendable {
  let date: Date
  let message: String
}

/// What a `LayoutRun` reads from the process's log, in the log's order: its
/// own marks and AppKit's layout errors.
nonisolated enum LayoutLogRecord: Hashable, Sendable {
  case mark(String)
  case error(LayoutLogEntry)
}

/// Where a `LayoutRun` logs its marks.
nonisolated private let layoutMarksSubsystem = "com.clairbrowser.clair.tests.layout"
private let layoutMarks = Logger(subsystem: layoutMarksSubsystem, category: "Marks")

/// The runs' marks and AppKit's layout errors and faults this process has
/// logged since `start`, in order. It throws when the log can't be read.
nonisolated func layoutLog(since start: Date) throws -> [LayoutLogRecord] {
  let store = try OSLogStore(scope: .currentProcessIdentifier)
  let entries = try store.getEntries(
    at: store.position(date: start),
    matching: NSPredicate(
      format: "(subsystem == %@ AND category == %@) OR subsystem == %@", "com.apple.AppKit", "Layout",
      layoutMarksSubsystem))
  let records = entries.compactMap { entry -> LayoutLogRecord? in
    guard let log = entry as? OSLogEntryLog, log.date >= start else { return nil }
    if log.subsystem == layoutMarksSubsystem { return .mark(log.composedMessage) }
    guard log.level == .error || log.level == .fault else { return nil }
    return .error(LayoutLogEntry(date: log.date, message: log.composedMessage))
  }
  return withoutRepeats(records)
}

/// `records` with each one once, where it came first. The log can return the
/// entries logged just before a read twice, one after the other and alike to
/// the date, and once in the next read. A mark is logged once and has an ID
/// of its own, and an error has its date, so no two are the same but for that.
nonisolated func withoutRepeats(_ records: [LayoutLogRecord]) -> [LayoutLogRecord] {
  var seen: Set<LayoutLogRecord> = []
  return records.filter { seen.insert($0).inserted }
}

/// A place in the process's log, made where a test starts what it checks
/// for AppKit's layout errors: `appKitLayoutErrors(since:)` returns those
/// logged after it.
struct LayoutLogMark: Sendable {
  /// From when to read the log: a little before the mark, since the log's
  /// clock and `Date()` differ by a fraction of a millisecond.
  fileprivate let start = Date().addingTimeInterval(-1)
  fileprivate let text: String

  init() {
    let text = UUID().uuidString
    self.text = text
    layoutMarks.notice("\(text, privacy: .public)")
  }
}

/// A mark that `appKitLayoutErrors(since:)` didn't find in the log it read.
struct LayoutLogMarkMissing: Error {}

/// AppKit's layout errors and faults this process logged between `mark` and
/// this call, such as "Unable to simultaneously satisfy constraints". It
/// throws when the log can't be read or lacks either end, which callers
/// report rather than take for a log without errors.
///
/// The log is read off the main thread, in the read the tests waiting share:
/// a read takes over a second, and on the main thread it kept every other
/// test waiting. The call marks the log before it waits, so what other tests
/// log during the read isn't returned; what they log between the mark and
/// the call is, so make no `await` between the two.
@MainActor
func appKitLayoutErrors(since mark: LayoutLogMark) async throws -> [LayoutLogEntry] {
  let end = LayoutLogMark()
  var errors: [LayoutLogEntry] = []
  var isInside = false
  for record in try await LayoutLogReader.shared.records(since: mark.start) {
    switch record {
    case .mark(mark.text): isInside = true
    case .mark(end.text):
      guard isInside else { throw LayoutLogMarkMissing() }
      return errors
    case .mark: break
    case .error(let entry): if isInside { errors.append(entry) }
    }
  }
  throw LayoutLogMarkMissing()
}

// MARK: Reading the log after the test

extension Trait where Self == LayoutLogAfterEachTest {
  /// `expectSoundLayout` reads the log once the test's body has run, off
  /// the main thread, in one read shared with the other tests waiting.
  static var readsTheLayoutLogAfterEachTest: Self { Self() }
}

/// See `readsTheLayoutLogAfterEachTest`.
struct LayoutLogAfterEachTest: TestTrait, SuiteTrait, TestScoping {
  var isRecursive: Bool { true }

  func provideScope(
    for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    let checks = LayoutLogChecks()
    do {
      try await LayoutLogChecks.$current.withValue(checks) { try await function() }
    } catch {
      await checks.resolve()
      throw error
    }
    await checks.resolve()
  }
}

/// The runs of one test whose log is still to be read.
@MainActor
final class LayoutLogChecks {
  @TaskLocal static var current: LayoutLogChecks?

  private var runs: [(LayoutRun, SourceLocation)] = []

  nonisolated init() {}

  func add(_ run: LayoutRun, _ sourceLocation: SourceLocation) {
    runs.append((run, sourceLocation))
  }

  /// Reads the log and records each run's faults, at the call that made it.
  func resolve() async {
    guard let start = runs.map(\.0.start).min() else { return }
    let log: Result<[LayoutLogRecord], any Error>
    do {
      log = .success(try await LayoutLogReader.shared.records(since: start))
    } catch {
      log = .failure(error)
    }
    for (run, sourceLocation) in runs {
      for fault in run.logFaults(in: { try log.get() }) {
        Issue.record(Comment(rawValue: fault), sourceLocation: sourceLocation)
      }
    }
    runs = []
  }
}

/// Reads the process's log for the tests waiting, one read at a time: each
/// read serves every test that asked before it started, so what they logged
/// is in it.
actor LayoutLogReader {
  static let shared = LayoutLogReader()

  private typealias Read = Task<Result<[LayoutLogRecord], any Error>, Never>
  /// The read that hasn't started, and the earliest date asked of it.
  private var waiting: (start: Date, read: Read)?
  private var reading: Read?

  func records(since start: Date) async throws -> [LayoutLogRecord] {
    if let waiting {
      self.waiting = (min(waiting.start, start), waiting.read)
      return try await waiting.read.value.get()
    }
    let previous = reading
    let read = Read.detached {
      _ = await previous?.value
      let start = await self.begin()
      return Result { try layoutLog(since: start) }
    }
    waiting = (start, read)
    return try await read.value.get()
  }

  /// The waiting read starts: those who ask from now on wait for the next.
  private func begin() -> Date {
    let start = waiting?.start ?? .distantPast
    reading = waiting?.read
    waiting = nil
    return start
  }
}
