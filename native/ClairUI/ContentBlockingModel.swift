// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// Which filter lists are on and the sites nothing is blocked on, as the host
/// has them. The app has one: Settings, the lists dialog, onboarding and every
/// window's Site Control Center draw from it and change it.
@MainActor
@Observable
final class ContentBlockingModel: SpacesModelListener {
  /// Keeps ClairUI from starting content blocking, for the runtime test of a
  /// Clair whose ClairUI doesn't know it.
  static let offVariable = "CLAIR_TEST_NO_CONTENT_BLOCKING"

  @ObservationIgnored private let host: (any ClairHost)?
  /// Every list, in the order to show them.
  @ObservationIgnored let lists: [any ClairBlockList]
  /// The IDs of the regional lists for the Mac's language.
  @ObservationIgnored private let regional: Set<String>
  /// The IDs of the lists that are on.
  private(set) var enabled: Set<String> = []
  private(set) var excludedSites: Set<String> = []

  /// Hears of the host's changes through `spaces`, the app's one observer.
  /// Without a host, it has no lists.
  init(host: (any ClairHost)?, spaces: SpacesModel? = nil, regional: Set<String> = RegionalBlockLists.current) {
    self.host = host
    self.regional = regional
    lists = host?.blockLists ?? []
    refresh()
    spaces?.addListener(self)
  }

  /// Turns the default lists on when the user has never chosen, then has the
  /// engine start blocking, which it doesn't until ClairUI says that it has the
  /// switches to turn it off.
  func start(environment: [String: String] = ProcessInfo.processInfo.environment) {
    guard let host, environment[Self.offVariable] != "1" else { return }
    if !host.blockListsWereChosen {
      host.setEnabledBlockListIDs(ids(ContentBlockingLogic.unchosen(of: lists, enabled: enabled)), asDefaults: true)
    }
    host.startContentBlocking()
    refresh()
  }

  /// Turns on the regional lists for the Mac's language, as defaults, unless
  /// the user has chosen already: onboarding's privacy screen shows them
  /// (onboarding, "The language's regional lists").
  func turnOnRegionalLists() {
    guard let host, !host.blockListsWereChosen else { return }
    host.setEnabledBlockListIDs(ids(enabled.union(regional)), asDefaults: true)
    refresh()
  }

  // MARK: Lists and categories

  func isOn(_ category: ContentBlockingCategory) -> Bool {
    ContentBlockingLogic.isOn(category, lists: lists, enabled: enabled)
  }

  /// Whether anything is blocked at all.
  var isAnyOn: Bool { ContentBlockingCategory.allCases.contains(where: isOn) }

  func set(_ category: ContentBlockingCategory, on: Bool) {
    choose(ContentBlockingLogic.switching(category, on: on, lists: lists, enabled: enabled, regional: regional))
  }

  func set(list listID: String, on: Bool) {
    choose(ContentBlockingLogic.checking(listID, on: on, enabled: enabled))
  }

  private func choose(_ next: Set<String>) {
    host?.setEnabledBlockListIDs(ids(next), asDefaults: false)
    refresh()
  }

  /// In the lists' order.
  private func ids(_ set: Set<String>) -> [String] { lists.map(\.listID).filter(set.contains) }

  // MARK: Sites

  /// The site that the page at `url` belongs to, or nil for a page nothing is
  /// blocked on: one that isn't `http` or `https`.
  func site(for url: URL?) -> String? {
    guard let url, ProtectedMediaSites.webHost(of: url) != nil else { return nil }
    return host?.site(for: url)
  }

  func setExcluded(_ excluded: Bool, site: String) {
    host?.setContentBlockingExcluded(excluded, forSite: site)
    refresh()
  }

  // MARK: The host's changes

  /// Only what changed is written, so that a view isn't drawn again for
  /// nothing.
  private func refresh() {
    guard let host else { return }
    let enabled = Set(host.enabledBlockListIDs)
    if enabled != self.enabled { self.enabled = enabled }
    let sites = Set(host.contentBlockingExcludedSites)
    if sites != excludedSites { excludedSites = sites }
  }

  func contentBlockingDidChange() { refresh() }
  func spaceTabsDidChange(_ spaceID: SpaceID) {}
  func spaceTabDidChange(_ tab: any ClairTab) {}
  func spacesDidChange() {}
}
