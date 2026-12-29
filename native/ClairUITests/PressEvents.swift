// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What follows a press that a control tracks itself, taking the events from
/// the app's queue inside its `mouseDown(with:)` until the release: posts
/// them, and posts them again each second the control still waits. AppKit
/// loses some, seen while another app took the Mac's keyboard and gave it
/// back, and a press whose release is lost never ends.
///
/// Call `post()` before the press, or as it begins, and `end()` after it:
/// an event left in the queue would end another test's press.
@MainActor
final class PressEvents {
  private let events: [NSEvent]
  private var again: Timer?

  init(_ events: [NSEvent]) { self.events = events }

  func post() {
    for event in events { NSApp.postEvent(event, atStart: false) }
    guard again == nil else { return }
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.post() } }
    RunLoop.main.add(timer, forMode: .eventTracking)
    again = timer
  }

  func end() {
    again?.invalidate()
    let types = events.reduce(into: NSEvent.EventTypeMask()) { $0.formUnion(.init(type: $1.type)) }
    NSApp.discardEvents(matching: types, before: nil)
  }
}
