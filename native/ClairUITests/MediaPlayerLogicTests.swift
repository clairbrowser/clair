// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// Which hosts are music sites (add-sidebar-media-player D4; `media-player`,
/// "Music sites").
struct MusicSitesTests {
  @Test func eachListedDomainAndItsSubdomainsCount() {
    #expect(MusicSites.domains.count == 8)
    for domain in MusicSites.domains {
      #expect(MusicSites.contains(host: domain), "\(domain)")
      #expect(MusicSites.contains(host: "open." + domain), "open.\(domain)")
    }
    #expect(MusicSites.contains(URL(string: "https://open.spotify.com/track/1")))
  }

  @Test(arguments: [
    // A look-alike prefix and suffix.
    "notspotify.com", "spotify.com.example.org",
    // YouTube itself, and Apple's other sites: only their music hosts are listed.
    "www.youtube.com", "youtube.com", "apple.com",
  ])
  func otherHostsDoNot(host: String) {
    #expect(!MusicSites.contains(host: host))
  }

  @Test func aURLWithoutAHostDoesNot() {
    #expect(!MusicSites.contains(URL(string: "about:blank")))
    #expect(!MusicSites.contains(nil))
    #expect(!MusicSites.contains(host: ""))
  }
}

/// Which tabs have a card, and their order (add-sidebar-media-player D3).
struct MediaPlayersTests {
  @Test func noTabWithMediaMeansNoCard() {
    var players = MediaPlayers()
    #expect(players.cards(shown: []).isEmpty)
    players.note(1, playback: .none)
    #expect(players.cards(shown: []).isEmpty)
  }

  /// `media-player`, "Several players": the tab that started playing last
  /// comes first, and starting again after a pause counts.
  @Test func theTabThatStartedPlayingLastComesFirst() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    #expect(players.cards(shown: []) == [1])
    players.note(2, playback: .playing)
    players.note(3, playback: .playing)
    #expect(players.cards(shown: []) == [3, 2, 1])
    // A pause keeps the card, in its place.
    players.note(1, playback: .paused)
    #expect(players.cards(shown: []) == [3, 2, 1])
    players.note(1, playback: .playing)
    #expect(players.cards(shown: []) == [1, 3, 2])
    // The same state reported again, as with another change of the tab, is
    // no new start.
    players.note(2, playback: .playing)
    #expect(players.cards(shown: []) == [1, 3, 2])
  }

  @Test func theTabsTheWindowShowsHaveNoCard() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    players.note(2, playback: .paused)
    #expect(players.cards(shown: [2]) == [1])
    #expect(players.cards(shown: [1, 2]).isEmpty)
  }

  /// "When a card goes": a page that stops offering its media, as by
  /// navigating away, and a closed tab.
  @Test func aTabWithoutMediaOrGoneLosesItsCard() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    players.note(2, playback: .playing)
    players.note(1, playback: .none)
    #expect(players.cards(shown: []) == [2])
    players.keep(only: [1])
    #expect(players.cards(shown: []).isEmpty)
  }

  /// "Dismissing a card": it stays away while its media plays on, and
  /// through a pause, until the media starts again.
  @Test func aDismissedCardComesBackWhenItsMediaStartsAfterAPause() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    players.dismiss(1)
    #expect(players.cards(shown: []).isEmpty)
    players.note(1, playback: .playing)
    players.note(1, playback: .paused)
    #expect(players.cards(shown: []).isEmpty)
    players.note(1, playback: .playing)
    #expect(players.cards(shown: []) == [1])
  }

  @Test func aDismissedCardComesBackOnceItsTabHasShownAndBeenLeft() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    players.dismiss(1)
    #expect(players.cards(shown: [1]).isEmpty)
    players.leave([1])
    #expect(players.cards(shown: []) == [1])
  }

  /// A dismissed tab that navigates away and plays again is a new player.
  @Test func navigatingAwayForgetsTheDismissal() {
    var players = MediaPlayers()
    players.note(1, playback: .playing)
    players.dismiss(1)
    players.note(1, playback: .none)
    players.note(1, playback: .playing)
    #expect(players.cards(shown: []) == [1])
  }
}

/// The window's cards, from the tab changes it hears
/// (add-sidebar-media-player D3).
@MainActor
struct MediaPlayerStateTests {
  private let host = FakeHost()
  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  private let music: FakeTab
  private let other: FakeTab

  init() {
    browser = FakeBrowser(host: host)
    controller = Self.controller(of: browser)
    music = browser.addTab(title: "Music", url: "https://music.youtube.com/")
    other = browser.addTab(title: "Other", url: "https://other.example/")
  }

  private static func controller(of browser: FakeBrowser, suite: String = #function) -> BrowserWindowController {
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces,
      preferences: SidebarPreferences(defaults: UserDefaults(suiteName: suite + ".\(browser.browserID)")!))
    browser.clairWindow = controller
    return controller
  }

  private var cards: [TabID] { controller.model.mediaPlayers.cards }

  /// "A player for a tab that plays in the background": none while its tab
  /// shows, one once another tab does, and none again back on it.
  @Test func aTabHasACardOnlyWhileItIsNotShown() {
    browser.activate(tab: music.tabID)
    browser.change(music.with(mediaPlayback: .playing))
    #expect(cards.isEmpty)
    browser.activate(tab: other.tabID)
    #expect(cards == [music.tabID])
    browser.change(music.with(mediaPlayback: .paused))
    #expect(cards == [music.tabID])
    browser.activate(tab: music.tabID)
    #expect(cards.isEmpty)
  }

  @Test func aPaneOfTheShownSplitHasNoCard() {
    browser.change(music.with(mediaPlayback: .playing))
    #expect(cards == [music.tabID])
    browser.split(tab: other.tabID, with: music.tabID, side: .trailing)
    #expect(controller.model.shownSplit != nil)
    #expect(cards.isEmpty)
  }

  /// Whatever Space the window shows.
  @Test func theCardStaysInAnotherSpace() throws {
    browser.change(music.with(mediaPlayback: .playing))
    let work = try #require(host.createSpace(named: "Work", icon: nil))
    browser.showSpace(work)
    #expect(controller.model.shownSpaceID == work)
    #expect(cards == [music.tabID])
  }

  /// "Another window": every regular window has the card but the one that
  /// shows the tab, whatever Space it shows and in the same order.
  @Test func everyRegularWindowThatDoesNotShowTheTabHasItsCard() throws {
    let work = try #require(host.createSpace(named: "Work", icon: nil))
    let second = FakeBrowser(host: host)
    let secondController = Self.controller(of: second)
    second.showSpace(work)
    let shownThere = second.addTab(title: "Second")
    browser.change(shownThere.with(mediaPlayback: .playing))
    browser.change(music.with(mediaPlayback: .playing))
    #expect(secondController.model.mediaPlayers.cards == [music.tabID])
    #expect(cards == [music.tabID, shownThere.tabID])
    browser.activate(tab: music.tabID)
    #expect(secondController.model.mediaPlayers.cards == [music.tabID])
    #expect(cards == [shownThere.tabID])
  }

  /// "A tab another window holds": back to it shows it here, in its Space,
  /// and leaves the other window its still and a card.
  @Test func backToATabAnotherWindowShowsBringsItHere() throws {
    let work = try #require(host.createSpace(named: "Work", icon: nil))
    let second = FakeBrowser(host: host)
    let secondController = Self.controller(of: second)
    second.showSpace(work)
    let playing = second.addTab(title: "Work music")
    second.change(playing.with(mediaPlayback: .playing))
    #expect(cards == [playing.tabID])
    controller.showMediaTab(playing.tabID)
    #expect(controller.model.shownSpaceID == work)
    #expect(controller.model.activeTabID == playing.tabID)
    #expect(cards.isEmpty)
    #expect(secondController.model.stillTabID == playing.tabID)
    #expect(secondController.model.mediaPlayers.cards == [playing.tabID])
  }

  /// The browser that holds a tab mutes it: each reaches only its profile's.
  @Test func muteGoesToTheWindowThatHoldsTheTab() {
    let second = FakeBrowser(host: host)
    let secondController = Self.controller(of: second)
    browser.change(music.with(mediaPlayback: .playing))
    secondController.setMediaMuted(true, tab: music.tabID)
    #expect(browser.commands.last == "mute \(music.tabID)")
    #expect(!second.commands.contains("mute \(music.tabID)"))
  }

  /// "Dismissed in one window": the card goes from each, and comes back in
  /// each once a window has shown the tab and left it.
  @Test func aCardDismissedInOneWindowGoesFromAll() {
    let second = FakeBrowser(host: host)
    let secondController = Self.controller(of: second)
    _ = second.addTab(title: "Second")
    browser.change(music.with(mediaPlayback: .playing))
    secondController.dismissMediaPlayer(of: music.tabID)
    #expect(cards.isEmpty)
    #expect(secondController.model.mediaPlayers.cards.isEmpty)
    browser.activate(tab: music.tabID)
    #expect(secondController.model.mediaPlayers.cards.isEmpty)
    browser.activate(tab: other.tabID)
    #expect(cards == [music.tabID])
    #expect(secondController.model.mediaPlayers.cards == [music.tabID])
  }

  /// "Incognito": its tabs have cards in their own window alone, and no other
  /// window's tab has one there.
  @Test func anIncognitoWindowHasCardsForItsOwnTabsAlone() {
    let incognito = FakeBrowser(host: host, profileKind: .incognito)
    let incognitoController = Self.controller(of: incognito)
    let playing = incognito.addTab(title: "Private music")
    _ = incognito.addTab(title: "Private other")
    let second = FakeBrowser(host: host, profileKind: .incognito)
    let secondController = Self.controller(of: second)
    _ = second.addTab(title: "Private second")
    incognito.change(playing.with(mediaPlayback: .playing))
    browser.change(music.with(mediaPlayback: .playing))
    #expect(incognitoController.model.mediaPlayers.cards == [playing.tabID])
    #expect(secondController.model.mediaPlayers.cards.isEmpty)
    #expect(cards == [music.tabID])
  }

  @Test func aClosedTabLosesItsCard() {
    browser.change(music.with(mediaPlayback: .playing))
    #expect(cards == [music.tabID])
    browser.closeTabNow(music.tabID)
    #expect(cards.isEmpty)
  }

  /// The model records when each tab's playback started, from its changes:
  /// the newest first, whatever else of the tab changes meanwhile.
  @Test func theCardsAreInTheOrderTheirTabsStartedPlaying() {
    let third = browser.addTab(title: "Third")
    let playing = music.with(mediaPlayback: .playing)
    browser.change(playing)
    browser.change(other.with(mediaPlayback: .playing))
    #expect(cards == [other.tabID, music.tabID])
    browser.change(playing.with(title: "Another title"))
    #expect(cards == [other.tabID, music.tabID])
    browser.change(playing.with(mediaPlayback: .paused))
    browser.change(playing)
    #expect(cards == [music.tabID, other.tabID])
    // Each card's tab is the latest reported.
    #expect(controller.model.mediaPlayers.state(of: music.tabID)?.tab.title == "Music")
    #expect(third.tabID == controller.model.activeTabID)
  }

  /// A window opened later has the cards the others have, in their order.
  @Test func aWindowOpenedLaterHasTheSameCards() {
    browser.addTab(title: "Third")
    browser.change(other.with(mediaPlayback: .playing))
    browser.change(music.with(mediaPlayback: .playing))
    let second = Self.controller(of: FakeBrowser(host: host))
    #expect(second.model.mediaPlayers.cards == [music.tabID, other.tabID])
  }

  /// The window the user sees is one browser per profile (add-profiles D3):
  /// swapping one in for another leaves the tab that one showed, so its card
  /// shows, dismissed before or not, and the other dismissals stay.
  @Test func aSwapLeavesTheTabTheWindowShowed() throws {
    let third = browser.addTab(title: "Third")
    browser.change(music.with(mediaPlayback: .playing))
    browser.change(other.with(mediaPlayback: .playing))
    browser.change(third.with(mediaPlayback: .playing))
    controller.dismissMediaPlayer(of: other.tabID)
    #expect(cards == [music.tabID])
    let work = try #require(host.createSpace(named: "Work", icon: nil))
    let member = FakeBrowser(host: host)
    member.showSpace(work)
    let incoming = Self.controller(of: member)
    incoming.dismissMediaPlayer(of: third.tabID)
    #expect(incoming.model.mediaPlayers.cards == [music.tabID])
    incoming.shownSpaceDidChange(work, from: FakeHost.homeID, swappedInFor: browser.browserID)
    #expect(incoming.model.mediaPlayers.cards == [third.tabID, music.tabID])
  }

  /// A browser swapped out isn't on screen, so its change of tab, as when it's
  /// swapped back in on another one, ends no dismissal made meanwhile. (It
  /// once did, having kept the tab it showed before.) On screen again, it does.
  @Test func aHiddenBrowsersChangeOfTabEndsNoDismissal() {
    browser.change(music.with(mediaPlayback: .playing))
    let spaces = browser.spaces
    let hidden = MediaPlayerState(profileKind: .regular, browserID: browser.browserID, spaces: spaces)
    let shown = MediaPlayerState(profileKind: .regular, browserID: browser.browserID, spaces: spaces)
    hidden.setShown([music.tabID])
    hidden.swappedOut(for: shown)
    shown.setShown([other.tabID])
    #expect(shown.cards == [music.tabID])
    shown.dismiss(music.tabID)
    hidden.setShown([other.tabID])
    #expect(shown.cards.isEmpty)
    hidden.windowShown()
    hidden.setShown([music.tabID])
    hidden.setShown([other.tabID])
    #expect(shown.cards == [music.tabID])
  }
}
