// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Runs the main run loop until it has nothing left to do now, for a test
/// that changed the model and wants what follows a turn later: a
/// `ModelEffect`, a block given to `RunLoop.perform`, a timer that's due,
/// AppKit's own layout and display. It returns as the run loop would go to
/// sleep, so it costs what that work costs and no fixed time; `limit` only
/// ends a run loop that never rests.
///
/// The unit tests share the main thread, and a test that runs the run loop
/// keeps every other test waiting: a fixed 20 ms here and 50 ms there, a few
/// times a test, was over half of what the window suites took.
///
/// It doesn't wait for what takes time of its own: an animation, a timer set
/// for later, an answer from another thread or process. Wait for those with
/// `runLoop(within:until:)`. Nor does it run the main queue, which a run
/// loop inside a test never does: a `Task` or `DispatchQueue.main.async`
/// block waits for the test to `await`.
@MainActor
func runLoopTurn(limit: TimeInterval = 0.05) {
  let deadline = CFAbsoluteTimeGetCurrent() + limit
  // Two rounds: a block that a first round's effect gave the run loop, such
  // as an effect of the effect's own change, runs in the second.
  for _ in 0..<2 {
    // After AppKit's and Core Animation's own observers, which lay out, draw
    // and commit as the run loop is about to sleep.
    let observer = CFRunLoopObserverCreateWithHandler(
      nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max
    ) { _, _ in
      CFRunLoopStop(CFRunLoopGetMain())
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .defaultMode)
    CFRunLoopRunInMode(.defaultMode, max(0, deadline - CFAbsoluteTimeGetCurrent()), false)
    CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .defaultMode)
  }
}

/// Runs the main run loop until `condition` holds, for at most `timeout`,
/// and returns whether it held: the wait for what takes time of its own,
/// such as an animation's end.
@MainActor
@discardableResult
func runLoop(within timeout: TimeInterval, until condition: () -> Bool) -> Bool {
  let deadline = Date.now + timeout
  while !condition() {
    guard Date.now < deadline else { return false }
    RunLoop.main.run(mode: .default, before: min(deadline, .now + 0.005))
  }
  return true
}
