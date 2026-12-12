// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import OSLog
import Testing

@testable import ClairUI

/// Fails the test when `view`, laid out at each of `sizes`, has a view with
/// an ambiguous layout or constraints AppKit can't all satisfy
/// (adopt-idiomatic-appkit-window D12). Call it at the smallest and the
/// largest size the view can take.
///
/// The view, which has no superview yet, is pinned to the edges of an
/// off-screen window's content at each size, and taken out again after.
/// AppKit reports a conflict only in its log, not to the caller: the helper
/// reads the process's own log for AppKit's layout errors logged during the
/// pass (`com.apple.AppKit`, category `Layout`).
@MainActor
@discardableResult
func expectSoundLayout(
  of view: NSView, sizes: [NSSize], sourceLocation: SourceLocation = #_sourceLocation
) -> [String] {
  let faults = layoutFaults(of: view, sizes: sizes)
  for fault in faults { Issue.record(Comment(rawValue: fault), sourceLocation: sourceLocation) }
  return faults
}

/// `expectSoundLayout` for a view controller's view.
@MainActor
@discardableResult
func expectSoundLayout(
  of controller: NSViewController, sizes: [NSSize], sourceLocation: SourceLocation = #_sourceLocation
) -> [String] {
  expectSoundLayout(of: controller.view, sizes: sizes, sourceLocation: sourceLocation)
}

/// What `expectSoundLayout` fails on, one line each: each ambiguous view and
/// each of AppKit's layout errors, with the size it was laid out at, and each
/// read of the log that failed. `readLog` reads AppKit's layout errors since
/// a date; a test of the helper gives it another.
@MainActor
func layoutFaults(
  of view: NSView, sizes: [NSSize],
  readLog: (Date) throws -> [LayoutLogEntry] = { try appKitLayoutErrors(since: $0) }
) -> [String] {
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
  // view is in the window: the first size's faults count from here. The
  // log's clock and `Date()` differ by a fraction of a millisecond, so the
  // helper reads a little before, leaving out what it had already seen.
  // A log that can't be read is a fault of its own at each read: a pass
  // without AppKit's report would say nothing about conflicts.
  let start = Date().addingTimeInterval(-0.05)
  var seen = Set<LayoutLogEntry>()
  var faults: [String] = []
  do {
    seen = Set(try readLog(start))
  } catch {
    faults.append("AppKit's layout errors couldn't be read from the process's log before the layout: \(error)")
  }
  content.addSubview(constrained: view)
  NSLayoutConstraint.activate([
    view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
    view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
    view.topAnchor.constraint(equalTo: content.topAnchor),
    view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
  ])
  defer {
    view.removeFromSuperview()
    window.contentView = nil
  }
  for size in sizes {
    window.setContentSize(size)
    content.setFrameSize(size)
    content.layoutSubtreeIfNeeded()
    // A view whose layout settles over a few turns, as one that reads the
    // model in `layout()`, settles here too.
    RunLoop.main.run(until: .now + 0.01)
    content.layoutSubtreeIfNeeded()
    let at = "at \(Int(size.width)) × \(Int(size.height))"
    for ambiguous in LayoutCheck.ambiguousViews(in: view) {
      faults.append("\(LayoutCheck.name(of: ambiguous)) has an ambiguous layout \(at)")
    }
    do {
      for entry in try readLog(start) where seen.insert(entry).inserted {
        faults.append("AppKit \(at): \(entry.message.prefix(600))")
      }
    } catch {
      faults.append("AppKit's layout errors couldn't be read from the process's log \(at): \(error)")
    }
  }
  return faults
}

/// One of AppKit's layout errors in the process's log.
struct LayoutLogEntry: Hashable {
  let date: Date
  let message: String
}

/// AppKit's layout errors and faults this process has logged since `start`,
/// such as "Unable to simultaneously satisfy constraints". It throws when
/// the log can't be read, which callers report rather than take for a log
/// without errors.
@MainActor
func appKitLayoutErrors(since start: Date) throws -> [LayoutLogEntry] {
  let store = try OSLogStore(scope: .currentProcessIdentifier)
  let entries = try store.getEntries(
    at: store.position(date: start),
    matching: NSPredicate(format: "subsystem == %@ AND category == %@", "com.apple.AppKit", "Layout"))
  return entries.compactMap { entry in
    guard let log = entry as? OSLogEntryLog, log.date >= start, log.level == .error || log.level == .fault else {
      return nil
    }
    return LayoutLogEntry(date: log.date, message: log.composedMessage)
  }
}
