// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Testing

@testable import ClairUI

/// The popup in the card's top-trailing corner (browser-window spec, "Notice
/// popup", "Zoom notice", "Short confirmations").
@MainActor
struct NoticeTests {
  /// Replaces the popup's clock: each notice's wait is recorded, and ends when
  /// the test ends it.
  final class Clock {
    var waits: [Duration] = []
    var timers: [AsyncStream<Void>.Continuation] = []
  }

  private func install(_ state: NoticeState) -> Clock {
    let clock = Clock()
    state.wait = { duration in
      let (elapsed, done) = AsyncStream.makeStream(of: Void.self)
      clock.waits.append(duration)
      clock.timers.append(done)
      for await _ in elapsed { return }
    }
    return clock
  }

  /// Waits for `condition`, for up to about 2 s: the popup springs in and
  /// leaves on the real clock.
  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func everyNoticeHidesAfterTheSameTime() async throws {
    let (_, _, controller) = spacesWindow()
    let state = controller.model.notice
    let clock = install(state)

    controller.showExclusiveAccessNotice("To exit full screen, press |esc|")
    await settle { state.isShown && clock.timers.count == 1 }
    #expect(state.notice?.identifier == BrowserWindowController.fullscreenNoticeID)
    clock.timers[0].yield()
    await settle { state.notice == nil }
    #expect(state.notice == nil, "The exclusive-access notice didn't hide after its time")

    controller.copyURL(of: try #require(controller.model.allTabs.first).tabID)
    await settle { state.isShown && clock.timers.count == 2 }
    #expect(state.notice?.text == "Copied Current URL")
    clock.timers[1].yield()
    await settle { state.notice == nil }
    #expect(state.notice == nil, "Copy URL's notice didn't hide after its time")

    // A short confirmation is a notice too, in the capsule.
    controller.copyLink(of: try #require(controller.model.allTabs.first).tabID)
    await settle { state.isShown && clock.timers.count == 3 }
    #expect(state.notice?.text == "Copied Link" && state.notice?.look == .capsule)
    clock.timers[2].yield()
    await settle { state.notice == nil }
    #expect(state.notice == nil, "Copy Link's notice didn't hide after its time")

    #expect(clock.waits == [NoticeState.duration, NoticeState.duration, NoticeState.duration])
  }

  /// The pointer holds a notice with a button, which has its whole time once
  /// it leaves; one without a button goes on time.
  @Test func thePointerHoldsANoticeWithAButton() async throws {
    let state = NoticeState()
    let clock = install(state)
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "a"))
    await settle { clock.timers.count == 1 }
    state.isPointerOver = true
    clock.timers[0].yield()
    try? await Task.sleep(for: .milliseconds(50))
    #expect(state.isShown, "The notice went from under the pointer")
    // Another in its place, under the pointer, is held from the start.
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://b.example/"), identifier: "a"))
    #expect(clock.timers.count == 1)
    state.isPointerOver = false
    await settle { clock.timers.count == 2 }
    #expect(clock.waits.last == NoticeState.duration)
    clock.timers[1].yield()
    await settle { !state.isShown }
    #expect(!state.isShown)
    state.isPointerOver = true
    state.show(Notice(text: "110%", identifier: "b"))
    await settle { clock.timers.count == 3 }
    clock.timers[2].yield()
    await settle { !state.isShown }
    #expect(!state.isShown, "The pointer held a notice with no button")
  }

  /// One that stays has no time, until another takes its place.
  @Test func aNoticeThatStaysHasNoTime() async {
    let state = NoticeState()
    let clock = install(state)
    state.show(Notice(text: "Can't play protected media", stays: true, identifier: "a"))
    state.isPointerOver = true
    state.isPointerOver = false
    try? await Task.sleep(for: .milliseconds(50))
    #expect(state.isShown && clock.waits.isEmpty)
    state.show(Notice(text: "110%", identifier: "b"))
    await settle { clock.waits.count == 1 }
    #expect(clock.waits.count == 1)
  }

  /// 16 pt towards the edge or up, and more that way than any other.
  @Test func aSwipeTowardsTheEdgeOrUpSendsThePopupAway() {
    for (x, y, sends) in [
      (16, 0, true), (0, 16, true), (15, 15, false), (-40, 0, false), (0, -40, false), (20, -30, false),
      (30, 20, true), (-30, 20, false),
    ] as [(CGFloat, CGFloat, Bool)] {
      #expect(NoticeSwipe.sendsAway(CGVector(dx: x, dy: y)) == sends, "\(x), \(y)")
    }
  }

  @Test func nilHidesOnlyTheExclusiveAccessNotice() async throws {
    let (_, _, controller) = spacesWindow()
    let state = controller.model.notice
    _ = install(state)

    controller.showExclusiveAccessNotice("To exit full screen, press |esc|")
    #expect(controller.showsExclusiveAccessNotice)
    controller.copyURL(of: try #require(controller.model.allTabs.first).tabID)
    // What a second Esc asks before it leaves full screen.
    #expect(!controller.showsExclusiveAccessNotice, "Copy URL's notice passed for full screen's")
    controller.showExclusiveAccessNotice(nil)
    await settle { state.isShown }
    #expect(state.notice?.text == "Copied Current URL", "The end of full screen hid Copy URL's notice")

    controller.showExclusiveAccessNotice("To exit full screen, press |esc|")
    await settle { state.isShown }
    controller.showExclusiveAccessNotice(nil)
    #expect(!state.isShown && !controller.showsExclusiveAccessNotice)
    await settle { state.notice == nil }
    #expect(state.notice == nil, "The end of full screen left its notice")
  }

  @Test func zoomShowsTheLevelInThePopup() async {
    let (_, _, controller) = spacesWindow()
    let state = controller.model.notice
    let clock = install(state)

    controller.showZoomLevel(110)
    #expect(state.notice?.text == "110%")
    #expect(state.notice?.identifier == BrowserWindowController.zoomNoticeID)
    await settle { state.isShown }

    // A second zoom updates the popup showing, with a time of its own.
    controller.showZoomLevel(125)
    #expect(state.notice?.text == "125%")
    #expect(state.isShown, "The second zoom hid the popup")
    await settle { clock.timers.count == 2 }
    clock.timers[0].yield()
    try? await Task.sleep(for: .milliseconds(50))
    #expect(state.notice?.text == "125%", "The first zoom's time hid the second's")
  }
}
