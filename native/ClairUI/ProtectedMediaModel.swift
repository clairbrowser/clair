// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// The protected media message, for one tab's page.
struct ProtectedMediaMessage: Hashable {
  let tabID: TabID
  /// The site its setting is kept under.
  let site: String
  /// The known service the page is one of, or nil for a page that tried to
  /// play protected media.
  var service: String?
}

/// When the protected media message shows, and when its balloon goes
/// (protected-media spec).
enum ProtectedMediaLogic {
  /// How long a page that asked for protected media has to start playing
  /// something else before the message says that it can't.
  static let attemptDuration: Duration = .seconds(5)

  /// What a tab's page does to the message: the service it's recorded as
  /// shown for, and whether it shows now.
  struct Arrival: Equatable {
    var record: String?
    var shows: Bool
  }

  /// The page is `service`'s, if a known one's, in a tab whose message was
  /// last for `record`. The active tab takes the message as it arrives, or
  /// spends it silently while the site's is off, so that turning it back on
  /// shows nothing until the next arrival; a tab in the background keeps it
  /// for when it's active. A tab that left the service has it to show again.
  static func arrival(service: String?, record: String?, isActive: Bool, isOff: Bool) -> Arrival {
    guard let service else { return Arrival(record: nil, shows: false) }
    if service == record { return Arrival(record: record, shows: false) }
    guard isActive else { return Arrival(record: nil, shows: false) }
    return Arrival(record: service, shows: !isOff)
  }

  /// Whether the balloon or the notice of `message` stays while `tabID`, showing a page of
  /// `site` and of `service`, if a known one's, is the active tab: on the same
  /// site, or where the service took the page, as from `max.com` to
  /// `hbomax.com`, unless its message is off there.
  static func stays(
    _ message: ProtectedMediaMessage, tabID: TabID, site: String?, service: String?, isOff: Bool
  ) -> Bool {
    guard tabID == message.tabID, !isOff, let site else { return false }
    return site == message.site || (service != nil && service == message.service)
  }

  /// What the message hangs from: the page's header's button while it shows
  /// one, else the sidebar's, else nothing, for a notice in the corner.
  static func place(header: SiteControlsPopoverPlace?, sidebarShowsButton: Bool) -> SiteControlsPopoverPlace? {
    header ?? (sidebarShowsButton ? .sidebar : nil)
  }
}

/// A page, not a known service's, that asked for protected media just after
/// the user clicked or pressed a key in it: one attempt for each tab, until the
/// tab's page is another site's.
struct ProtectedMediaAttempt: Equatable {
  enum State {
    /// Nothing plays yet, and the page has time left to start.
    case waiting
    /// Nothing played. The message shows once the tab is active.
    case failed
    /// The message showed, and doesn't again.
    case shown
  }

  let site: String
  var state = State.waiting
}

/// The app's one record of the protected media message: the known services,
/// the sites it's off for, and for each tab the service it last showed for and
/// its page's attempt to play protected media. Every window shares it, as a tab
/// may move between them.
@MainActor
@Observable
final class ProtectedMediaModel {
  @ObservationIgnored let sites: ProtectedMediaSites
  @ObservationIgnored private let preference: ProtectedMediaPreference?
  @ObservationIgnored private let siteOf: (URL) -> String?
  private(set) var offSites: Set<String>
  /// By tab; one that closed leaves its own, as no other tab takes its ID.
  @ObservationIgnored private var records: [TabID: String] = [:]
  private(set) var attempts: [TabID: ProtectedMediaAttempt] = [:]
  @ObservationIgnored private(set) var waits: [TabID: Task<Void, Never>] = [:]

  /// Waits out an attempt's time; tests replace it so they don't depend on the
  /// clock.
  @ObservationIgnored var wait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  /// `siteOf` is the engine's `-siteForURL:`, as `ClairUI` has no list of
  /// public suffixes; without it, each host is a site. Without a `preference`,
  /// the setting lasts as long as the model.
  init(
    sites: ProtectedMediaSites = ProtectedMediaSites(), preference: ProtectedMediaPreference? = nil,
    siteOf: @escaping (URL) -> String? = { ProtectedMediaSites.webHost(of: $0) }
  ) {
    self.sites = sites
    self.preference = preference
    self.siteOf = siteOf
    offSites = preference?.offSites ?? []
  }

  /// The site of an `http` or `https` page.
  func site(for url: URL?) -> String? {
    guard let url, ProtectedMediaSites.webHost(of: url) != nil else { return nil }
    return sites.entry(for: url)?.site ?? siteOf(url)
  }

  /// A tab's page changed, wherever the tab is: one that left its service or
  /// its site has the message to show again. One that plays before its time is
  /// up didn't fail, and one that moved on to a known service's page before its
  /// message showed has that service's.
  func tabChanged(_ tabID: TabID, url: URL?, isPlaying: Bool = false) {
    if let attempt = attempts[tabID],
      site(for: url) != attempt.site || (attempt.state == .waiting && isPlaying)
        || (attempt.state != .shown && sites.entry(for: url) != nil)
    {
      endAttempt(in: tabID)
    }
    guard records[tabID] != nil else { return }
    _ = arrive(tabID, url: url, isActive: false)
  }

  /// The active tab of a window on the screen shows `url`: the message to
  /// show, if it's to show now.
  func activeTabShows(_ url: URL?, in tabID: TabID) -> ProtectedMediaMessage? {
    if let entry = arrive(tabID, url: url, isActive: true) {
      return ProtectedMediaMessage(tabID: tabID, site: entry.site, service: entry.service)
    }
    guard let attempt = attempts[tabID], attempt.state == .failed, site(for: url) == attempt.site else { return nil }
    if offSites.contains(attempt.site) {
      endAttempt(in: tabID)
      return nil
    }
    attempts[tabID]?.state = .shown
    return ProtectedMediaMessage(tabID: tabID, site: attempt.site)
  }

  // MARK: Attempts

  /// The page of a tab, showing `url`, asked for protected media just after a
  /// click or a key. A known service's page has had its message, and other
  /// requests while one waits or once the message showed change nothing.
  func tabRequestedProtectedMedia(_ tabID: TabID, url: URL?, isPlaying: Bool) {
    guard let site = site(for: url), sites.entry(for: url) == nil, !isPlaying, !offSites.contains(site),
      attempts[tabID]?.site != site
    else { return }
    endAttempt(in: tabID)
    attempts[tabID] = ProtectedMediaAttempt(site: site)
    let wait = wait
    waits[tabID] = Task { [weak self] in
      await wait(ProtectedMediaLogic.attemptDuration)
      guard !Task.isCancelled else { return }
      self?.waitEnded(in: tabID)
    }
  }

  private func waitEnded(in tabID: TabID) {
    waits[tabID] = nil
    guard let attempt = attempts[tabID] else { return }
    if offSites.contains(attempt.site) {
      endAttempt(in: tabID)
    } else {
      attempts[tabID]?.state = .failed
    }
  }

  private func endAttempt(in tabID: TabID) {
    waits.removeValue(forKey: tabID)?.cancel()
    if attempts[tabID] != nil { attempts[tabID] = nil }
  }

  /// Whether the message showed for the page of a tab, showing `url`, because
  /// it tried to play protected media.
  func showedForAttempt(in tabID: TabID, url: URL?) -> Bool {
    guard let attempt = attempts[tabID] else { return false }
    return attempt.state == .shown && attempt.site == site(for: url)
  }

  private func arrive(_ tabID: TabID, url: URL?, isActive: Bool) -> ProtectedMediaSites.Entry? {
    let entry = sites.entry(for: url)
    let arrival = ProtectedMediaLogic.arrival(
      service: entry?.service, record: records[tabID], isActive: isActive, isOff: isOff(for: url))
    records[tabID] = arrival.record
    return arrival.shows ? entry : nil
  }

  // MARK: The setting

  /// Whether the user turned the message off for the site of `url`, on any of
  /// its pages, a known service's or not.
  func isOff(for url: URL?) -> Bool {
    guard let site = site(for: url) else { return false }
    return offSites.contains(site)
  }

  /// Turns the message on or off for `site`.
  func setOff(_ isOff: Bool, for site: String) {
    if isOff { offSites.insert(site) } else { offSites.remove(site) }
    preference?.setOff(isOff, for: site)
  }
}
