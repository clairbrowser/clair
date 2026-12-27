// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The sites whose protected media message the user turned off in the Site
/// Control Center, kept across launches: one list for every profile and
/// window, incognito ones too.
struct ProtectedMediaPreference {
  static let offSitesKey = "ClairProtectedMediaOffSites"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var offSites: Set<String> { Set(defaults.stringArray(forKey: Self.offSitesKey) ?? []) }

  func setOff(_ isOff: Bool, for site: String) {
    var sites = offSites
    if isOff { sites.insert(site) } else { sites.remove(site) }
    defaults.set(sites.sorted(), forKey: Self.offSitesKey)
  }
}
