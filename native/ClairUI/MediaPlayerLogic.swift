// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// The music sites, whose tabs show the notes while they play
/// (add-sidebar-media-player D4): the seven in Arc 1.174.1's binary and
/// YouTube Music.
enum MusicSites {
  static let domains = [
    "bandcamp.com", "music.apple.com", "nts.live", "pandora.com", "soundcloud.com", "spotify.com", "tidal.com",
    "music.youtube.com",
  ]

  /// Whether `host` is a music site's or a subdomain of one.
  static func contains(host: String?) -> Bool {
    guard var host = host?.lowercased(), !host.isEmpty else { return false }
    // A fully qualified name, as in "spotify.com.", is the same host.
    if host.hasSuffix(".") { host.removeLast() }
    return domains.contains { host == $0 || host.hasSuffix("." + $0) }
  }

  /// Whether the page at `url` is on a music site. The page's current URL
  /// decides, not the one its tab was opened or pinned with.
  static func contains(_ url: URL?) -> Bool {
    contains(host: url?.host())
  }
}

/// Which of a window's tabs have a player card, and in what order
/// (add-sidebar-media-player D3): each tab with media the browser can
/// control that the window doesn't show and whose card wasn't dismissed, the
/// one that started playing last first.
struct MediaPlayers: Equatable {
  /// What's kept for a tab with media.
  struct Entry: Equatable {
    var playback: MediaPlayback
    /// When its playback last went from not playing to playing, or when it
    /// was first seen, as a count that only grows.
    var started: Int
    /// Whether its card's close button dismissed it.
    var isDismissed = false
  }

  private(set) var entries: [TabID: Entry] = [:]
  private var clock = 0

  /// Takes a tab's playback as last reported. A tab without media, as one
  /// that navigated away, has no entry, so no card and nothing dismissed.
  mutating func note(_ tabID: TabID, playback: MediaPlayback) {
    guard playback != .none else {
      entries[tabID] = nil
      return
    }
    guard var entry = entries[tabID] else {
      clock += 1
      entries[tabID] = Entry(playback: playback, started: clock)
      return
    }
    if playback == .playing, entry.playback != .playing {
      clock += 1
      entry.started = clock
      // A dismissed card comes back when its media starts again.
      entry.isDismissed = false
    }
    entry.playback = playback
    entries[tabID] = entry
  }

  /// Forgets the tabs that aren't among `tabIDs`: closed, or another
  /// window's now.
  mutating func keep(only tabIDs: Set<TabID>) {
    entries = entries.filter { tabIDs.contains($0.key) }
  }

  /// The card's close button.
  mutating func dismiss(_ tabID: TabID) {
    entries[tabID]?.isDismissed = true
  }

  /// The window shows `tabIDs`: a dismissed card comes back once its tab
  /// has shown and been left.
  mutating func show(_ tabIDs: Set<TabID>) {
    for tabID in tabIDs where entries[tabID]?.isDismissed == true {
      entries[tabID]?.isDismissed = false
    }
  }

  /// The tabs with a card while the window shows `shown`, the one that
  /// started playing last first.
  func cards(shown: Set<TabID>) -> [TabID] {
    entries.filter { !shown.contains($0.key) && !$0.value.isDismissed }
      .sorted { ($0.value.started, $0.key) > ($1.value.started, $1.key) }
      .map(\.key)
  }
}

/// A window's player cards (add-sidebar-media-player D3), kept from the tab
/// changes the window hears. The window is the one the user sees, which is
/// one browser per profile (add-profiles D3): the tabs of each count as its
/// own, and the one swapped in takes this from the one it replaces.
///
/// The stack reads `cards`, which is set only when it changes, and each card
/// its tab's `TabRowState`, so a card follows its own tab alone
/// (adopt-idiomatic-appkit-window D9).
@Observable
final class MediaPlayerState {
  /// The tabs with a card, the one that started playing last first.
  private(set) var cards: [TabID] = []

  @ObservationIgnored private var players = MediaPlayers()
  /// The browsers whose tabs are the window's.
  @ObservationIgnored private(set) var browserIDs: Set<BrowserID>
  /// Each of the window's tabs as its own change last reported it. A pin's
  /// list holds its tab as it was when the list was made, which may be
  /// before its media stopped.
  @ObservationIgnored private var latest: [TabID: any ClairTab] = [:]
  @ObservationIgnored private var states: [TabID: TabRowState] = [:]
  @ObservationIgnored private var shown: Set<TabID> = []

  init(browserID: BrowserID) {
    browserIDs = [browserID]
  }

  /// A card's tab, as last reported, which the card follows.
  func state(of tabID: TabID) -> TabRowState? {
    states[tabID]
  }

  /// The tab a card stands for, as last reported.
  func tab(_ tabID: TabID) -> (any ClairTab)? {
    latest[tabID]
  }

  /// Whether `tab` can have a card here: one of the window's, and not a
  /// Peek, which has none.
  private func isOwn(_ tab: any ClairTab) -> Bool {
    browserIDs.contains(tab.browserID) && tab.peekParentID == ClairTabIDNone
  }

  /// One tab's state changed, in any window.
  func tabChanged(_ tab: any ClairTab) {
    if isOwn(tab) {
      latest[tab.tabID] = tab
      players.note(tab.tabID, playback: tab.mediaPlayback)
    } else {
      // Another window took it, or it became a Peek.
      latest[tab.tabID] = nil
      players.note(tab.tabID, playback: .none)
    }
    refresh()
  }

  /// Tabs were added, closed or moved between windows. `tabs` is every tab
  /// the window could hold, as the lists have them.
  func tabsChanged(_ tabs: [any ClairTab]) {
    var own: [TabID: any ClairTab] = [:]
    for tab in tabs where isOwn(tab) { own[tab.tabID] = latest[tab.tabID] ?? tab }
    latest = own
    players.keep(only: Set(own.keys))
    for tab in own.values { players.note(tab.tabID, playback: tab.mediaPlayback) }
    refresh()
  }

  /// The tabs the window shows: its active tab, the panes of its split, and
  /// the page under its Peek.
  func setShown(_ tabIDs: Set<TabID>) {
    guard tabIDs != shown else { return }
    shown = tabIDs
    players.show(tabIDs)
    refresh()
  }

  /// A card's close button.
  func dismiss(_ tabID: TabID) {
    players.dismiss(tabID)
    refresh()
  }

  /// Takes the cards of the window this one is swapped in for, whose
  /// browser's tabs are this window's too from now on.
  func take(from other: MediaPlayerState) {
    browserIDs.formUnion(other.browserIDs)
    other.browserIDs = browserIDs
    players = other.players
    latest = other.latest
    // A tab this window shows has been visited, whatever was dismissed there.
    players.show(shown)
    refresh()
  }

  private func refresh() {
    let new = players.cards(shown: shown)
    var states: [TabID: TabRowState] = [:]
    for tabID in new {
      guard let tab = latest[tabID] else { continue }
      let state = self.states[tabID] ?? TabRowState(tab)
      state.update(tab)
      states[tabID] = state
    }
    self.states = states
    if new != cards { cards = new }
  }
}
