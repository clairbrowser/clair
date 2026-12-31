// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// `settings.json`: Clair's own settings, as an export holds them (data-export
/// "Settings in an export"). Its names are the file's, not the preferences'
/// keys, so a key can change without breaking users' files, and the rules of
/// `ClairExport`'s format hold here too.
///
/// Each field is optional: an import leaves alone what the file doesn't have,
/// or has with a value the setting can't take.
nonisolated struct ClairSettings: Codable, Equatable, Sendable {
  enum LocationBar: String, Codable, Sendable {
    case toolbar, sidebar
  }

  struct BlockLists: Codable, Equatable, Sendable {
    var enabled: [String]
    /// Whether the user ever chose them. Lists nobody chose stay defaults in
    /// the Clair that imports them, so onboarding still adds the regional ones
    /// of its Mac's language.
    var chosen: Bool
  }

  /// Sites with a choice of their own. An import adds them to the user's.
  struct Sites: Codable, Equatable, Sendable {
    var adBlockingOff: [String]?
    var developerModeOn: [String]?
    var developerModeOff: [String]?
    var safariSuggestionOff: [String]?

    init(
      adBlockingOff: [String]? = nil, developerModeOn: [String]? = nil, developerModeOff: [String]? = nil,
      safariSuggestionOff: [String]? = nil
    ) {
      self.adBlockingOff = adBlockingOff
      self.developerModeOn = developerModeOn
      self.developerModeOff = developerModeOff
      self.safariSuggestionOff = safariSuggestionOff
    }

    /// As the settings': a list that isn't one doesn't cost the others.
    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      func read(_ key: CodingKeys) -> [String]? { try? container.decodeIfPresent([String].self, forKey: key) }
      adBlockingOff = read(.adBlockingOff)
      developerModeOn = read(.developerModeOn)
      developerModeOff = read(.developerModeOff)
      safariSuggestionOff = read(.safariSuggestionOff)
    }
  }

  var locationBar: LocationBar?
  var showsFullURL: Bool?
  var closesUnpinnedTabsAfterHours: Int?
  var spaceShortcut: String?
  var warnsBeforeQuitting: Bool?
  var restoresWindows: Bool?
  var dragsWindowFromPageTop: Bool?
  var peeksOnShiftClick: Bool?
  var peeksAtOtherSites: Bool?
  var blockLists: BlockLists?
  var sites: Sites?

  init() {}

  /// A value of the wrong kind is taken as absent, so that one doesn't cost
  /// the others.
  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    func read<T: Decodable>(_ key: CodingKeys) -> T? { try? container.decodeIfPresent(T.self, forKey: key) }
    locationBar = read(.locationBar)
    showsFullURL = read(.showsFullURL)
    closesUnpinnedTabsAfterHours = read(.closesUnpinnedTabsAfterHours)
    spaceShortcut = read(.spaceShortcut)
    warnsBeforeQuitting = read(.warnsBeforeQuitting)
    restoresWindows = read(.restoresWindows)
    dragsWindowFromPageTop = read(.dragsWindowFromPageTop)
    peeksOnShiftClick = read(.peeksOnShiftClick)
    peeksAtOtherSites = read(.peeksAtOtherSites)
    blockLists = read(.blockLists)
    sites = read(.sites)
  }

  /// The preferences keys an export holds.
  @MainActor static let exportedKeys: Set<String> = [
    ToolbarPreference.key, ToolbarPreference.fullURLKey, TabAutoClosePreference.key, SpaceShortcutPreference.key,
    RestoreWindowsPreference.key, WindowDragPreference.key, PeekPreference.key, PeekPreference.otherSitesKey,
    DeveloperModePreference.sitesKey, DeveloperModePreference.offSitesKey, ProtectedMediaPreference.offSitesKey,
  ]

  /// Whether `site` reads as a site a setting is kept by: a host alone.
  static func isSite(_ site: String) -> Bool {
    guard !site.isEmpty, let host = URL(string: "https://\(site)/")?.host(percentEncoded: false) else { return false }
    return host == site || "[\(host)]" == site
  }
}

/// Reads Clair's settings for an export, and gives it the ones that came over.
@MainActor
struct ClairSettingsStore {
  let host: any ClairHost
  var defaults: UserDefaults = .standard
  /// The app's one model of developer mode, which every window reads.
  let developerMode: DeveloperModeModel

  var current: ClairSettings {
    var settings = ClairSettings()
    let toolbar = ToolbarPreference(defaults: defaults)
    settings.locationBar = toolbar.isOn ? .toolbar : .sidebar
    settings.showsFullURL = toolbar.showsFullURL
    settings.closesUnpinnedTabsAfterHours = TabAutoClosePreference.hours(in: defaults)
    settings.spaceShortcut = SpaceShortcutPreference(defaults: defaults).modifier.rawValue
    settings.warnsBeforeQuitting = host.warnsBeforeQuitting
    settings.restoresWindows = RestoreWindowsPreference.isEnabled(in: defaults)
    settings.dragsWindowFromPageTop = WindowDragPreference(defaults: defaults).isEnabled
    let peek = PeekPreference(defaults: defaults)
    settings.peeksOnShiftClick = peek.isEnabled
    settings.peeksAtOtherSites = peek.opensForOtherSites
    settings.blockLists = ClairSettings.BlockLists(
      enabled: host.enabledBlockListIDs, chosen: host.blockListsWereChosen)
    settings.sites = ClairSettings.Sites(
      adBlockingOff: host.contentBlockingExcludedSites.sorted(), developerModeOn: developerMode.sites.sorted(),
      developerModeOff: developerMode.offSites.sorted(),
      safariSuggestionOff: ProtectedMediaPreference(defaults: defaults).offSites.sorted())
    return settings
  }

  func apply(_ settings: ClairSettings) {
    let toolbar = ToolbarPreference(defaults: defaults)
    if let bar = settings.locationBar { toolbar.isOn = bar == .toolbar }
    if let shows = settings.showsFullURL { toolbar.showsFullURL = shows }
    if let hours = settings.closesUnpinnedTabsAfterHours, TabAutoClosePreference.choices.contains(where: { $0.hours == hours }) {
      defaults.set(hours, forKey: TabAutoClosePreference.key)
    }
    if let modifier = settings.spaceShortcut.flatMap(SpaceShortcutModifier.init(rawValue:)) {
      SpaceShortcutPreference(defaults: defaults).modifier = modifier
    }
    if let warns = settings.warnsBeforeQuitting { host.warnsBeforeQuitting = warns }
    if let restores = settings.restoresWindows { defaults.set(restores, forKey: RestoreWindowsPreference.key) }
    if let drags = settings.dragsWindowFromPageTop { defaults.set(drags, forKey: WindowDragPreference.key) }
    if let peeks = settings.peeksOnShiftClick { defaults.set(peeks, forKey: PeekPreference.key) }
    if let peeks = settings.peeksAtOtherSites { defaults.set(peeks, forKey: PeekPreference.otherSitesKey) }
    if let lists = settings.blockLists {
      // The host ignores a list this Clair doesn't have.
      host.setEnabledBlockListIDs(lists.enabled, asDefaults: !lists.chosen)
    }
    addSites(settings.sites)
  }

  private func addSites(_ sites: ClairSettings.Sites?) {
    guard let sites else { return }
    let valid = { (sites: [String]?) in (sites ?? []).filter(ClairSettings.isSite) }
    for site in valid(sites.adBlockingOff) {
      host.setContentBlockingExcluded(true, forSite: site)
    }
    developerMode.add(on: valid(sites.developerModeOn), off: valid(sites.developerModeOff))
    let media = ProtectedMediaPreference(defaults: defaults)
    for site in valid(sites.safariSuggestionOff) {
      media.setOff(true, for: site)
    }
  }
}
