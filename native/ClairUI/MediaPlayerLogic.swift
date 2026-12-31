// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// The music sites, whose tabs show the notes while they play: the seven in
/// Arc 1.174.1's binary and YouTube Music.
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

/// Which tabs have a player card, and in what order: each tab that played
/// while a window didn't show it, or was left playing, until it's left paused,
/// its card is dismissed or its media is gone. The one whose media started
/// last is first; one that resumes keeps its place.
struct MediaPlayers: Equatable {
  /// How long a card stays, paused, once its media has ended, so that a
  /// page's next track keeps it.
  static let endedDuration: Duration = .seconds(2.5)

  /// What's kept for a tab with media.
  struct Entry: Equatable {
    /// None once its media has ended, until `end(_:)`.
    var playback = MediaPlayback.none
    /// When its media first started, as a count that only grows. Its card's
    /// dismissal clears it, so one that comes back is new.
    var started: Int?
    /// Whether the windows that don't show the tab have its card.
    var hasCard = false
    /// Whether its card's close button dismissed it.
    var isDismissed = false
  }

  private(set) var entries: [TabID: Entry] = [:]
  private var clock = 0

  /// Takes a tab's playback as last reported. `isOutOfSight` says whether
  /// there's a window that doesn't show it. Without media, as after it ended,
  /// it's as paused until `end(_:)`.
  mutating func note(_ tabID: TabID, playback: MediaPlayback, isOutOfSight: Bool = true) {
    guard playback != .none else {
      entries[tabID]?.playback = .none
      return
    }
    var entry = entries[tabID] ?? Entry()
    if playback == .playing {
      // A dismissed card comes back when its media starts again.
      if entry.playback != .playing { entry.isDismissed = false }
      if !entry.isDismissed {
        start(&entry)
        if isOutOfSight { entry.hasCard = true }
      }
    }
    entry.playback = playback
    entries[tabID] = entry
  }

  private mutating func start(_ entry: inout Entry) {
    guard entry.started == nil else { return }
    clock += 1
    entry.started = clock
  }

  /// Whether the tab's media has ended and `end(_:)` is to come.
  func isEnding(_ tabID: TabID) -> Bool {
    entries[tabID]?.playback == MediaPlayback.none
  }

  /// `endedDuration` after its media ended, forgets the tab, unless it has
  /// media again.
  mutating func end(_ tabID: TabID) {
    if isEnding(tabID) { entries[tabID] = nil }
  }

  /// Forgets the tabs that aren't among `tabIDs`: closed, or another
  /// incognito window's now.
  mutating func keep(only tabIDs: Set<TabID>) {
    entries = entries.filter { tabIDs.contains($0.key) }
  }

  /// Forgets a tab that can't have a card any more.
  mutating func forget(_ tabID: TabID) {
    entries[tabID] = nil
  }

  /// The card's close button.
  mutating func dismiss(_ tabID: TabID) {
    entries[tabID]?.isDismissed = true
    entries[tabID]?.hasCard = false
    entries[tabID]?.started = nil
  }

  /// A window that showed `tabIDs` shows others: one left playing has a card,
  /// dismissed before or not, and one left paused has none.
  mutating func leave(_ tabIDs: Set<TabID>) {
    for tabID in tabIDs {
      guard var entry = entries[tabID] else { continue }
      entry.hasCard = entry.playback == .playing
      if entry.hasCard {
        entry.isDismissed = false
        start(&entry)
      }
      entries[tabID] = entry
    }
  }

  /// The tabs with a card while the window shows `shown`, the one whose media
  /// started last first.
  func cards(shown: Set<TabID>) -> [TabID] {
    entries.filter { $0.value.hasCard && !shown.contains($0.key) }
      .sorted { ($0.value.started ?? 0) > ($1.value.started ?? 0) }
      .map(\.key)
  }
}

/// The tabs with media that windows have cards for, and which cards were
/// dismissed. The regular windows share one, `SpacesModel.mediaTabs`, so they
/// show the same cards in the same order and a card dismissed in one goes from
/// all. An incognito or guest window has its own.
final class MediaTabs {
  fileprivate(set) var players = MediaPlayers()
  /// Each tab as its own change last reported it. A pin's list holds its tab
  /// as it was when the list was made, which may be before its media stopped.
  fileprivate(set) var latest: [TabID: any ClairTab] = [:]
  private let windows = NSHashTable<MediaPlayerState>.weakObjects()
  private(set) var endings: [TabID: Task<Void, Never>] = [:]

  /// Waits out `MediaPlayers.endedDuration`; tests replace it so they don't
  /// depend on the clock.
  var wait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  fileprivate func add(_ window: MediaPlayerState) {
    windows.add(window)
  }

  /// Takes a tab's playback, or forgets a tab that can't have a card or whose
  /// page has gone (nil).
  fileprivate func note(_ tabID: TabID, playback: MediaPlayback?) {
    let wasEnding = players.isEnding(tabID)
    if let playback {
      // A window behind the browser swapped in for it shows nothing.
      let isOutOfSight = windows.allObjects.contains { !$0.isSwappedOut && !$0.shown.contains(tabID) }
      players.note(tabID, playback: playback, isOutOfSight: isOutOfSight)
    } else {
      players.forget(tabID)
    }
    guard players.isEnding(tabID) != wasEnding else { return }
    endings.removeValue(forKey: tabID)?.cancel()
    guard !wasEnding else { return }
    let wait = wait
    endings[tabID] = Task { [weak self] in
      await wait(MediaPlayers.endedDuration)
      guard !Task.isCancelled, let self else { return }
      self.endings[tabID] = nil
      self.players.end(tabID)
      self.refreshWindows()
    }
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

  /// For what one window did, or no window. A tab's change reaches each window by itself.
  private func refreshWindows() {
    for window in windows.allObjects { window.refresh() }
  }
}

/// A window's player cards, kept from the tab changes the window hears: every
/// regular window's tabs in a regular window, its own in an incognito, guest
/// or blank one, but for the tabs it shows.
///
/// The stack reads `cards`, which is set only when it changes, and each card
/// its tab's `TabRowState`, so a card follows its own tab alone.
@Observable
final class MediaPlayerState {
  /// The tabs with a card, the one whose media started last first.
  private(set) var cards: [TabID] = []

  @ObservationIgnored private let media: MediaTabs
  /// Whether a tab that isn't a Peek can have a card here.
  @ObservationIgnored private let covers: (any ClairTab) -> Bool
  @ObservationIgnored private var states: [TabID: TabRowState] = [:]
  @ObservationIgnored fileprivate private(set) var shown: Set<TabID> = []
  /// Whether the window is hidden behind the browser swapped in for it.
  @ObservationIgnored fileprivate private(set) var isSwappedOut = false

  /// The cards of the window of `browserID`.
  init(listsOwnTabsOnly: Bool, browserID: BrowserID, spaces: SpacesModel) {
    if !listsOwnTabsOnly {
      media = spaces.mediaTabs
      // A favorite's tab has no Space, and that of a tab in an incognito, guest
      // or blank window isn't one of the user's.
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

  /// The tab's playback, or nil once its page went with its media: another
  /// document is loading in its place, and there's nothing to resume.
  private func playback(of tab: any ClairTab) -> MediaPlayback? {
    tab.mediaPlayback == .none && tab.isLoading ? nil : tab.mediaPlayback
  }

  /// One tab's state changed, in any window.
  func tabChanged(_ tab: any ClairTab) {
    if canHaveCard(tab) {
      media.latest[tab.tabID] = tab
      media.note(tab.tabID, playback: playback(of: tab))
    } else {
      // Another incognito window took it, or it became a Peek.
      media.latest[tab.tabID] = nil
      media.note(tab.tabID, playback: nil)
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
    for tab in latest.values { media.note(tab.tabID, playback: playback(of: tab)) }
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

  /// The window the user sees is one browser per profile: `other` is swapped
  /// in for this one, which leaves the tabs it showed.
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
