// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// The sites whose developer mode the user changed, kept across launches: one
/// record for every profile and window, incognito ones too. The two lists are
/// apart so that a site's entry keeps its meaning if its default ever changes.
struct DeveloperModePreference {
  /// The sites it's on for that aren't local.
  static let sitesKey = "ClairDeveloperModeSites"
  /// The local sites it's off for.
  static let offSitesKey = "ClairDeveloperModeOffSites"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var sites: Set<String> {
    get { Set(defaults.stringArray(forKey: Self.sitesKey) ?? []) }
    nonmutating set { defaults.set(newValue.sorted(), forKey: Self.sitesKey) }
  }

  var offSites: Set<String> {
    get { Set(defaults.stringArray(forKey: Self.offSitesKey) ?? []) }
    nonmutating set { defaults.set(newValue.sorted(), forKey: Self.offSitesKey) }
  }
}

/// Which websites are in developer mode (`developer-mode`): local pages unless
/// the user turned it off, and any other site the user turned it on for. The
/// app has one, which every window reads, so a change shows in all of them.
@MainActor
@Observable
final class DeveloperModeModel {
  private(set) var sites: Set<String>
  private(set) var offSites: Set<String>

  @ObservationIgnored private let preference: DeveloperModePreference?
  @ObservationIgnored private let siteOf: (URL) -> String?
  @ObservationIgnored private let isLocal: (URL) -> Bool

  /// `siteOf` gives the site a page's setting goes under and `isLocal`
  /// whether the page is this computer's, both as Chromium has them.
  init(preference: DeveloperModePreference, siteOf: @escaping (URL) -> String?, isLocal: @escaping (URL) -> Bool) {
    self.preference = preference
    self.siteOf = siteOf
    self.isLocal = isLocal
    sites = preference.sites
    offSites = preference.offSites
  }

  /// Off for every page, for a window without a native layer.
  init() {
    preference = nil
    siteOf = { _ in nil }
    isLocal = { _ in false }
    sites = []
    offSites = []
  }

  /// The site the setting of `url`'s page goes under, or nil for a page that
  /// isn't a website's.
  func site(for url: URL?) -> String? {
    guard let url, ProtectedMediaSites.webHost(of: url) != nil else { return nil }
    return siteOf(url)
  }

  func isOn(for url: URL?) -> Bool {
    guard let url, ProtectedMediaSites.webHost(of: url) != nil else { return false }
    let isLocal = isLocal(url)
    let changed = isLocal ? offSites : sites
    // Every row of the tab list asks, and most users change no site.
    guard !changed.isEmpty, let site = siteOf(url) else { return isLocal }
    return changed.contains(site) != isLocal
  }

  /// Turns it on or off for the site of `url`'s page. A site back at its
  /// default is in neither list.
  func setOn(_ isOn: Bool, for url: URL?) {
    guard let url, let site = site(for: url) else { return }
    let isDefault = isOn == isLocal(url)
    var sites = sites, offSites = offSites
    sites.remove(site)
    offSites.remove(site)
    if !isDefault {
      if isOn { sites.insert(site) } else { offSites.insert(site) }
    }
    set(sites: sites, offSites: offSites)
  }

  /// Adds the sites an import brings to the user's, `on` for the ones it's
  /// turned on for and `off` for the local ones it's turned off for. A site in
  /// both keeps the import's choice.
  func add(on: [String], off: [String]) {
    set(sites: sites.subtracting(off).union(on), offSites: offSites.subtracting(on).union(off))
  }

  private func set(sites: Set<String>, offSites: Set<String>) {
    if sites != self.sites {
      self.sites = sites
      preference?.sites = sites
    }
    if offSites != self.offSites {
      self.offSites = offSites
      preference?.offSites = offSites
    }
  }
}

extension BrowserWindowModel {
  /// Whether `tab`'s page is in developer mode.
  func isInDeveloperMode(_ tab: (any ClairTab)?) -> Bool { developerMode.isOn(for: tab?.url) }
}

/// View › Developer › Turn On Developer Mode for This Site: it acts on the
/// page of the key browser window's active tab, which titles it.
final class DeveloperModeMenuTarget: NSObject, NSMenuItemValidation {
  static let action = #selector(DeveloperModeMenuTarget.toggleDeveloperMode(_:))
  /// Chromium's IDC_DEVELOPER_MENU, View › Developer.
  static let developerMenuTag = 57318

  /// The window the item acts on.
  var currentModel: () -> BrowserWindowModel? = { BrowserWindowController.key?.model }

  static func title(isOn: Bool) -> String {
    isOn
      ? String(
        localized: "Turn Off Developer Mode for This Site", bundle: #bundle,
        comment: """
          View › Developer menu item, and item of the developer bar's context menu, while developer mode is on for the \
          page's website. Turns it off.
          """)
      : String(
        localized: "Turn On Developer Mode for This Site", bundle: #bundle,
        comment: """
          View › Developer menu item. Turns on developer mode for the page's website, which shows a bar with its full \
          address and developer tools above it.
          """)
  }

  /// Adds the item at the end of Chromium's Developer submenu, once, and
  /// returns it. Ctrl+D is Arc's.
  @discardableResult
  func install(in mainMenu: NSMenu?) -> NSMenuItem? {
    guard let menu = MainMenuTitles.item(withTag: Self.developerMenuTag, in: mainMenu)?.submenu else { return nil }
    if let existing = menu.items.first(where: { $0.action == Self.action }) { return existing }
    let item = NSMenuItem(title: Self.title(isOn: false), action: Self.action, keyEquivalent: "d")
    item.keyEquivalentModifierMask = .control
    item.target = self
    menu.addItem(.separator())
    menu.addItem(item)
    return item
  }

  @objc func toggleDeveloperMode(_ sender: Any?) {
    guard let model = currentModel(), let url = model.activeTab?.url else { return }
    model.developerMode.setOn(!model.developerMode.isOn(for: url), for: url)
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    let model = currentModel()
    let url = model?.activeTab?.url
    menuItem.title = Self.title(isOn: model?.developerMode.isOn(for: url) ?? false)
    return model?.developerMode.site(for: url) != nil
  }
}
