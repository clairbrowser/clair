// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Testing

@testable import ClairUI

/// When the link status capsule shows and hides, against a fake clock in
/// seconds.
struct StatusCapsuleTests {
  /// `tick`, outside `#expect`, which can't call a mutating method.
  private func tick(_ state: inout StatusCapsuleState, at time: Double) -> Bool {
    state.tick(at: time)
  }

  @Test func showsAfterResting() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    #expect(!tick(&state, at: 0.4))
    #expect(state.shownText == nil)
    #expect(tick(&state, at: 0.5))
    #expect(state.shownText == "https://a.example/")
  }

  @Test func leavingBeforeItShowsCancelsIt() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    state.report(nil, at: 0.3)
    #expect(state.deadline == nil)
    #expect(!tick(&state, at: 1))
    #expect(state.shownText == nil)
  }

  @Test func movingBetweenLinksWhileWaitingShowsTheLatest() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    state.report("https://b.example/", at: 0.3)
    #expect(tick(&state, at: 0.5))
    #expect(state.shownText == "https://b.example/")
  }

  @Test func newLinkWhileShownUpdatesAtOnce() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    _ = state.tick(at: 0.5)
    state.report("https://b.example/", at: 1)
    #expect(state.shownText == "https://b.example/")
    #expect(state.deadline == nil)
  }

  @Test func hidesAfterLeaving() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    _ = state.tick(at: 0.5)
    state.report(nil, at: 1)
    #expect(!tick(&state, at: 1.4))
    #expect(state.shownText == "https://a.example/")
    #expect(tick(&state, at: 1.5))
    #expect(state.shownText == nil)
  }

  @Test func returningToALinkBeforeItHidesKeepsItShown() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    _ = state.tick(at: 0.5)
    state.report(nil, at: 1)
    state.report("https://b.example/", at: 1.2)
    #expect(!tick(&state, at: 2))
    #expect(state.shownText == "https://b.example/")
  }

  /// A long address is whole once the pointer has been on its link for a
  /// second, whatever words the modifier keys put around it, and stays so as
  /// it fades out.
  @Test func aLongAddressIsWholeAfterASecondOnItsLink() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    #expect(tick(&state, at: 0.5))
    #expect(!state.showsWhole)
    state.report("Open https://a.example/ in Peek", link: "https://a.example/", at: 0.8)
    #expect(state.nextDeadline == 1)
    #expect(tick(&state, at: 1))
    #expect(state.showsWhole)
    state.report("https://a.example/", at: 1.2)
    #expect(state.showsWhole && state.nextDeadline == nil)
    state.report(nil, at: 2)
    #expect(state.showsWhole)
    #expect(tick(&state, at: 2.5))
    #expect(!state.showsWhole && state.link == nil)
  }

  /// Another link is cut short again, with a second of its own, and leaving
  /// the links ends the wait.
  @Test func anotherLinkIsCutShortAgain() {
    var state = StatusCapsuleState()
    state.report("https://a.example/", at: 0)
    _ = tick(&state, at: 0.5)
    _ = tick(&state, at: 1)
    state.report("https://b.example/", at: 3)
    #expect(!state.showsWhole)
    #expect(state.nextDeadline == 4)
    state.report(nil, at: 3.8)
    #expect(!tick(&state, at: 4))
    #expect(!state.showsWhole)
  }
}

/// Keys in the popup's text, labelled "esc" as Arc labels them.
struct NoticeTextTests {
  @Test func markedKeyIsKept() {
    #expect(NoticePopupView.markingKeys(in: "To exit full screen, press |esc|") == "To exit full screen, press |esc|")
  }

  @Test func bareEscBecomesAnEscKey() {
    #expect(NoticePopupView.markingKeys(in: "To exit full screen, press Esc") == "To exit full screen, press |esc|")
    #expect(NoticePopupView.markingKeys(in: "Press and hold Esc to exit") == "Press and hold |esc| to exit")
  }

  @Test func wordsContainingEscAreLeftAlone() {
    #expect(NoticePopupView.markingKeys(in: "Escape room") == "Escape room")
  }
}
