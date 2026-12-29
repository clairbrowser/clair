// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import XCTest

/// The sidebar's media player against the engine: what Chromium's media
/// session reports for a tab reaches the sidebar as a card, and the card's
/// pause reaches the page.
@MainActor
final class MediaPlayerTests: NativeWindowTestCase {
  /// A background tab that plays gets a card with Pause; pausing from the
  /// card pauses the page, and the card stays with Play; muting keeps the
  /// card and its controls; media that ends leaves the card with Play, then
  /// takes it away; a one-second sound in a background tab gets none.
  func testABackgroundTabsMediaHasACardThatPausesIt() async throws {
    // To a fake output, which keeps time without the Mac's sound service: on a
    // virtual Mac's sound device, Clair's playing can leave that service stuck,
    // and then nothing plays.
    let (browser, media) = try await startWithPage("media.html", arguments: ["--disable-audio-output"])
    let second = try await browser.open(url("index.html?second"))
    defer {
      media.close()
      second.close()
    }
    let button = browser.element("clair.mediaPlayer.playPause")
    XCTAssertFalse(button.exists, "A card shows before anything plays")

    _ = try await media.evaluate("media.play().then(() => 1)")
    try require(button.waitForExistence(timeout: 15), "No card for a background tab that plays")
    XCTAssertEqual(button.label, "Pause")
    XCTAssertFalse(browser.element("clair.mediaPlayer.next").isEnabled, "Next isn't dimmed for a page without tracks")

    button.click()
    let paused = await Harness.wait(for: 15) { try await media.evaluate("media.paused") as? Bool == true }
    XCTAssertTrue(paused, "The card's pause didn't pause the page")
    let showsPlay = await Harness.wait(for: 15) { button.exists && button.label == "Play" }
    XCTAssertTrue(showsPlay, "The paused tab's card doesn't show Play")

    // Resumed from the card, then gone with its page's media.
    button.click()
    let resumed = await Harness.wait(for: 15) { try await media.evaluate("media.paused") as? Bool == false }
    XCTAssertTrue(resumed, "The card's play didn't resume the page")

    // Muted from the card, which stays and still pauses and resumes the page.
    // (Chromium once dropped a muted tab's media session, and its card went.)
    let mute = browser.element("clair.mediaPlayer.mute")
    mute.click()
    let muted = await Harness.wait(for: 15) { mute.exists && mute.label == "Unmute this tab" }
    try require(muted, "The card went or doesn't show its tab as muted once muted")
    XCTAssertEqual(button.label, "Pause", "Muting from the card paused the page")
    button.click()
    let pausedMuted = await Harness.wait(for: 15) {
      guard button.exists, button.label == "Play" else { return false }
      return try await media.evaluate("media.paused") as? Bool == true
    }
    try require(pausedMuted, "The muted tab's card went or didn't pause the page")
    button.click()
    let resumedMuted = await Harness.wait(for: 15) {
      guard button.exists, button.label == "Pause" else { return false }
      return try await media.evaluate("media.paused") as? Bool == false
    }
    try require(resumedMuted, "The muted tab's card went or didn't resume the page")
    mute.click()
    let unmuted = await Harness.wait(for: 15) { mute.exists && mute.label == "Mute this tab" }
    XCTAssertTrue(unmuted, "The card doesn't show its tab as unmuted again")

    // Played to its end, then played again.
    _ = try await media.evaluate("media.loop = false; media.currentTime = media.duration - 1; 1")
    let endedCard = await Harness.wait(for: 15) { button.exists && button.label == "Play" }
    try require(endedCard, "The card doesn't show Play once its media has ended")
    let endedPage = try await media.evaluate("media.ended") as? Bool
    XCTAssertEqual(endedPage, true, "The card shows Play before its media has ended")
    let goneAfterEnd = await Harness.wait(for: 15) { !button.exists }
    try require(goneAfterEnd, "The card stays after its media ended")
    _ = try await media.evaluate("media.loop = true; media.play().then(() => 1)")
    try require(button.waitForExistence(timeout: 15), "No card once the page plays again")

    try await media.navigate(to: url("index.html?left"))
    let gone = await Harness.wait(for: 15) { !button.exists }
    try require(gone, "The card stays after its page navigated away")

    // A one-second sound, in a tab that showed once and is in the background.
    let short = try await browser.open(url("media.html?short"))
    let third = try await browser.open(url("index.html?third"))
    defer {
      short.close()
      third.close()
    }
    _ = try await short.evaluate("media.play().then(() => 1)")
    // No card at any moment while it plays, nor once it has ended.
    var showedCard = false
    let ended = await Harness.wait(for: 15) {
      showedCard = showedCard || button.exists
      return try await short.evaluate("media.ended") as? Bool == true
    }
    try require(ended, "The one-second sound didn't play to its end")
    XCTAssertFalse(showedCard, "A one-second sound got a card while it played")
    XCTAssertFalse(button.exists, "A one-second sound got a card")
  }
}
