// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import Testing

@testable import ClairUI

/// A swipe between Spaces, with no view (spaces spec, "Swiping between
/// Spaces" and the requirements after it), in a sidebar 200 points wide.
struct SpaceSwipeTests {
  /// A swipe that scrolls by each of `moves`, a tenth of a second apart.
  private func swipe(_ moves: CGFloat..., previous: Bool = true, next: Bool = true) -> SpaceSwipe {
    var swipe = SpaceSwipe(width: 200, hasPrevious: previous, hasNext: next, at: 0)
    for (index, dx) in moves.enumerated() {
      swipe.move(by: CGVector(dx: dx, dy: 0), at: 0.1 * Double(index + 1))
    }
    return swipe
  }

  @Test func theContentFollowsTheFingersBothWays() {
    #expect(swipe(-120).offset == -60)
    #expect(swipe(-120).uncovered == 1)
    let back = swipe(-120, 160)
    #expect(back.offset == 20)
    #expect(back.uncovered == -1)
  }

  /// "Scrolling the list": the first movement decides, over several events
  /// too, and a turn later changes nothing.
  @Test func theFirstMovementDecidesTheAxis() {
    var swipe = SpaceSwipe(width: 200, hasPrevious: true, hasNext: true, at: 0)
    swipe.move(by: CGVector(dx: -1, dy: 2), at: 0.01)
    #expect(swipe.axis == nil)
    swipe.move(by: CGVector(dx: -1, dy: 3), at: 0.02)
    #expect(swipe.axis == .vertical)
    swipe.move(by: CGVector(dx: -300, dy: 0), at: 0.03)
    #expect(swipe.offset == 0)
    #expect(swipe.step(liftedAt: 0.03) == 0)
  }

  /// "Past halfway" and "Not far enough", for fingers that rested first.
  @Test func restingFingersSwitchPastHalfway() {
    #expect(swipe(-202).step(liftedAt: 1) == 1)
    #expect(swipe(-198).step(liftedAt: 1) == 0)
    #expect(swipe(202).step(liftedAt: 1) == -1)
  }

  /// "A flick" and "Flicking back".
  @Test func aFlickDecidesByItsDirection() {
    #expect(swipe(-60).step(liftedAt: 0.11) == 1)
    #expect(swipe(-300, 60).step(liftedAt: 0.21) == 0)
    // After a rest longer than the speed is taken over, which doesn't count.
    var back = swipe(-300), on = swipe(-60)
    back.move(by: CGVector(dx: 60, dy: 0), at: 1)
    on.move(by: CGVector(dx: -60, dy: 0), at: 1)
    #expect(back.step(liftedAt: 1.01) == 0)
    #expect(on.step(liftedAt: 1.01) == 1)
    // Slower than a flick, it's the place that counts.
    #expect(swipe(-300, 10).step(liftedAt: 0.21) == 1)
  }

  /// "A long swipe": the content stops a width away, so a turn back shows at
  /// once.
  @Test func aSwipeGoesOneSpaceAtMost() {
    #expect(swipe(-1000).offset == -200)
    #expect(swipe(-1000, 40).offset == -180)
  }

  /// "Swiping past the first or last Space".
  @Test func theEndsResist() {
    let last = swipe(-400, next: false)
    #expect(last.offset < 0 && last.offset > -50)
    #expect(last.uncovered == 0)
    #expect(last.step(liftedAt: 0.11) == 0)
    #expect(swipe(400, previous: false).step(liftedAt: 1) == 0)
  }
}
