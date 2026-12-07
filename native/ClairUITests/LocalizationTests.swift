// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import Testing

@testable import ClairUI

/// Where ClairUI's text comes from (add-localization-support D1 to D3) and the
/// language the tests run in (D13).
struct LocalizationTests {
  let clairUI = Bundle(for: ClairUIMain.self)

  @Test func theCatalogIsCompiledIntoClairUIsBundle() throws {
    #expect(clairUI != Bundle.main)
    #expect(clairUI.bundleURL.lastPathComponent == "ClairUI.framework")
    #expect(clairUI.developmentLocalization == "en")
    // English's plain strings read as their keys, so Xcode compiles only
    // its plural forms, into a .stringsdict; a translation adds a .strings.
    let table = try #require(
      clairUI.url(forResource: "Localizable", withExtension: "stringsdict", subdirectory: nil, localization: "en"))
    #expect(table.deletingLastPathComponent().lastPathComponent == "en.lproj")
    // The test host's main bundle, like Chromium's app, has no such table.
    #expect(Bundle.main.url(forResource: "Localizable", withExtension: "stringsdict") == nil)
  }

  /// English's plural forms exist only in ClairUI's compiled catalog, so a
  /// lookup that reached the main bundle would read "Deleting it closes its 1 tabs.".
  @Test func aLookupNamingItsBundleReadsClairUIsTable() {
    let key = "Deleting it closes its %lld tabs."
    #expect(Bundle.main.localizedString(forKey: key, value: nil, table: nil) == key)
    #expect(
      String.localizedStringWithFormat(clairUI.localizedString(forKey: key, value: nil, table: nil), 1)
        == "Deleting it closes its tab.")
    #expect(SpacesLogic.deletionMessage(tabCount: 1) == "Deleting it closes its tab.")
  }

  /// The scheme's test action runs in English and the United States region,
  /// so tests can name controls by their English text on any Mac.
  @Test func testsRunInEnglish() {
    #expect(Locale.preferredLanguages.first.map { Locale(identifier: $0).language.languageCode } == .english)
    #expect(clairUI.preferredLocalizations.first == "en")
    #expect(Locale.current.region == .unitedStates)
  }
}
