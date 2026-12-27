// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// The protected media message, for one tab's page.
struct ProtectedMediaMessage: Hashable {
  let tabID: TabID
  let entry: ProtectedMediaSites.Entry
}

/// When the protected media message shows, and when its balloon goes
/// (protected-media spec).
enum ProtectedMediaLogic {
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

  /// Whether the balloon of `message` stays while `tabID`, showing `url`, is
  /// the active tab: on the same site, or where the service took the page,
  /// as from `max.com` to `hbomax.com`, unless its message is off there.
  static func stays(
    _ message: ProtectedMediaMessage, tabID: TabID, url: URL?, entry: ProtectedMediaSites.Entry?, isOff: Bool
  ) -> Bool {
    guard tabID == message.tabID, !isOff, let host = ProtectedMediaSites.webHost(of: url) else { return false }
    return entry?.service == message.entry.service || ProtectedMediaSites.isHost(host, in: message.entry.site)
  }

  /// What the message hangs from: the page's header's button while it shows
  /// one, else the sidebar's, else nothing, for a notice in the corner.
  static func place(header: SiteControlsPopoverPlace?, sidebarShowsButton: Bool) -> SiteControlsPopoverPlace? {
    header ?? (sidebarShowsButton ? .sidebar : nil)
  }
}

/// The app's one record of the protected media message: the known services,
/// the sites it's off for, and the service it last showed for in each tab.
/// Every window shares it, as a tab may move between them.
@MainActor
@Observable
final class ProtectedMediaModel {
  @ObservationIgnored let sites: ProtectedMediaSites
  @ObservationIgnored private let preference: ProtectedMediaPreference?
  private(set) var offSites: Set<String>
  /// By tab; one that closed leaves its own, as no other tab takes its ID.
  @ObservationIgnored private var records: [TabID: String] = [:]

  /// Without a `preference`, the setting lasts as long as the model.
  init(sites: ProtectedMediaSites = ProtectedMediaSites(), preference: ProtectedMediaPreference? = nil) {
    self.sites = sites
    self.preference = preference
    offSites = preference?.offSites ?? []
  }

  /// A tab's page changed, wherever the tab is: one that left its service
  /// has the message to show again.
  func tabChanged(_ tabID: TabID, url: URL?) {
    guard records[tabID] != nil else { return }
    _ = arrive(tabID, url: url, isActive: false)
  }

  /// The active tab of a window on the screen shows `url`: the entry to show
  /// the message for, if it's to show now.
  func activeTabShows(_ url: URL?, in tabID: TabID) -> ProtectedMediaSites.Entry? {
    arrive(tabID, url: url, isActive: true)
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
    guard let host = ProtectedMediaSites.webHost(of: url) else { return false }
    return offSites.contains { ProtectedMediaSites.isHost(host, in: $0) }
  }

  /// Turns the message on or off for `site`.
  func setOff(_ isOff: Bool, for site: String) {
    if isOff { offSites.insert(site) } else { offSites.remove(site) }
    preference?.setOff(isOff, for: site)
  }
}
