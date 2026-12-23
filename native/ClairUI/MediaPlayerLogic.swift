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

/// Which tabs have a player card in a window, and in what order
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
  /// incognito window's now.
  mutating func keep(only tabIDs: Set<TabID>) {
    entries = entries.filter { tabIDs.contains($0.key) }
  }

  /// The card's close button.
  mutating func dismiss(_ tabID: TabID) {
    entries[tabID]?.isDismissed = true
  }

  /// A window that showed `tabIDs` shows others: a dismissed card comes back
  /// once its tab has shown and been left.
  mutating func leave(_ tabIDs: Set<TabID>) {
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

/// The tabs with media that windows have cards for, and which cards were
/// dismissed. The regular windows share one, `SpacesModel.mediaTabs`, so they
/// show the same cards in the same order and a card dismissed in one goes from
/// all (show-media-player-in-every-window D1). An incognito or guest window
/// has its own.
final class MediaTabs {
  fileprivate(set) var players = MediaPlayers()
  /// Each tab as its own change last reported it. A pin's list holds its tab
  /// as it was when the list was made, which may be before its media stopped.
  fileprivate(set) var latest: [TabID: any ClairTab] = [:]
  private let windows = NSHashTable<MediaPlayerState>.weakObjects()

  fileprivate func add(_ window: MediaPlayerState) {
    windows.add(window)
  }

  fileprivate func dismiss(_ tabID: TabID) {
    players.dismiss(tabID)
    refreshWindows()
  }

  fileprivate func leave(_ tabIDs: Set<TabID>) {
    let before = players
    players.leave(tabIDs)
    if players != before { refreshWindows() }
  }

  /// For what one window did. A tab's change reaches each window by itself.
  private func refreshWindows() {
    for window in windows.allObjects { window.refresh() }
  }
}

/// A window's player cards (add-sidebar-media-player D3), kept from the tab
/// changes the window hears: every regular window's tabs in a regular window,
/// its own in an incognito or guest one (show-media-player-in-every-window
/// D1), but for the tabs it shows.
///
/// The stack reads `cards`, which is set only when it changes, and each card
/// its tab's `TabRowState`, so a card follows its own tab alone
/// (adopt-idiomatic-appkit-window D9).
@Observable
final class MediaPlayerState {
  /// The tabs with a card, the one that started playing last first.
  private(set) var cards: [TabID] = []

  @ObservationIgnored private let media: MediaTabs
  /// Whether a tab that isn't a Peek can have a card here.
  @ObservationIgnored private let covers: (any ClairTab) -> Bool
  @ObservationIgnored private var states: [TabID: TabRowState] = [:]
  @ObservationIgnored private var shown: Set<TabID> = []
  /// Whether the window is hidden behind the browser swapped in for it.
  @ObservationIgnored private var isSwappedOut = false

  /// The cards of the window of `browserID`.
  init(profileKind: ProfileKind, browserID: BrowserID, spaces: SpacesModel) {
    if profileKind == .regular {
      media = spaces.mediaTabs
      // A favorite's tab has no Space, and an incognito or guest tab's isn't
      // one of the user's.
      covers = { [unowned spaces] tab in tab.spaceID.isEmpty || spaces.space(tab.spaceID) != nil }
    } else {
      media = MediaTabs()
      covers = { $0.browserID == browserID }
    }
    media.add(self)
  }

  /// A card's tab, as last reported, which the card follows.
  func state(of tabID: TabID) -> TabRowState? {
    states[tabID]
  }

  /// The tab a card stands for, as last reported.
  func tab(_ tabID: TabID) -> (any ClairTab)? {
    media.latest[tabID]
  }

  /// Whether `tab` can have a card here. A Peek has none.
  private func canHaveCard(_ tab: any ClairTab) -> Bool {
    tab.peekParentID == ClairTabIDNone && covers(tab)
  }

  /// One tab's state changed, in any window.
  func tabChanged(_ tab: any ClairTab) {
    if canHaveCard(tab) {
      media.latest[tab.tabID] = tab
      media.players.note(tab.tabID, playback: tab.mediaPlayback)
    } else {
      // Another incognito window took it, or it became a Peek.
      media.latest[tab.tabID] = nil
      media.players.note(tab.tabID, playback: .none)
    }
    refresh()
  }

  /// Tabs were added, closed or moved between windows. `tabs` is every tab
  /// the window could show, as the lists have them.
  func tabsChanged(_ tabs: [any ClairTab]) {
    var latest: [TabID: any ClairTab] = [:]
    for tab in tabs where canHaveCard(tab) { latest[tab.tabID] = media.latest[tab.tabID] ?? tab }
    media.latest = latest
    media.players.keep(only: Set(latest.keys))
    for tab in latest.values { media.players.note(tab.tabID, playback: tab.mediaPlayback) }
    refresh()
  }

  /// The tabs the window shows: its active tab, the panes of its split, and
  /// the page under its Peek.
  func setShown(_ tabIDs: Set<TabID>) {
    guard tabIDs != shown else { return }
    let left = shown.subtracting(tabIDs)
    shown = tabIDs
    // Hidden, it had left them already.
    if !isSwappedOut { media.leave(left) }
    refresh()
  }

  /// The window the user sees is one browser per profile (add-profiles D3):
  /// `other` is swapped in for this one, which leaves the tabs it showed.
  func swappedOut(for other: MediaPlayerState) {
    media.leave(shown.subtracting(other.shown))
    isSwappedOut = true
  }

  /// The window is key, so on screen. A swap tells a browser which tab it
  /// shows before it's on screen, so the swap itself can't end this.
  func windowShown() {
    isSwappedOut = false
  }

  /// A card's close button.
  func dismiss(_ tabID: TabID) {
    media.dismiss(tabID)
  }

  fileprivate func refresh() {
    let new = media.players.cards(shown: shown)
    var states: [TabID: TabRowState] = [:]
    for tabID in new {
      guard let tab = media.latest[tabID] else { continue }
      let state = self.states[tabID] ?? TabRowState(tab)
      state.update(tab)
      states[tabID] = state
    }
    self.states = states
    if new != cards { cards = new }
  }
}
