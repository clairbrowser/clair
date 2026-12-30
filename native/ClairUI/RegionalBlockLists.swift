// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The filter lists for one language's or region's websites that fit the Mac's
/// locale (content-blocking spec, "Regional lists for a locale").
nonisolated enum RegionalBlockLists {
  /// Where a list belongs: region codes and language codes.
  struct Area {
    let regions: Set<String>
    let languages: Set<String>

    init(_ regions: String, _ languages: String) {
      self.regions = Set(regions.split(separator: " ").map(String.init))
      self.languages = Set(languages.split(separator: " ").map(String.init))
    }
  }

  private static let spanishAmerica = "AR BO CL CO CR CU DO EC GT HN MX NI PA PE PR PY SV UY VE"

  /// Every regional list of the engine's catalog, by its ID. They start from
  /// uBlock Origin's regions and languages for each (assets/assets.json in
  /// gorhill/uBlock), with these changes: countries that share a list's
  /// language and that it doesn't name, a few languages close to a list's own,
  /// and without the languages that have a closer list, such as Arabic for the
  /// French one. Ukraine is left out of RU AdList on purpose, although uBlock
  /// Origin has it there: the catalog has no list of its own for it.
  /// scripts/engine/content-blocking.test.sh checks that no list is missing.
  static let areas: [String: Area] = [
    "polish": Area("PL", "pl szl"),
    "russian": Area("BY KZ RU UZ", "be kk ru tt uz"),
    "albanian": Area("AL XK", "sq"),
    "bulgarian": Area("BG", "bg"),
    "chinese": Area("CN HK MO TW", "ug yue zh"),
    "czech-slovak": Area("CZ SK", "cs sk"),
    "german": Area("AT CH DE LI LU", "de dsb gsw hsb lb rm"),
    "estonian": Area("EE", "et"),
    "arabic": Area("AE BH DZ EG IQ JO KW LB LY MA OM PS QA SA SD SY TN YE", "ar kab"),
    "spanish-portuguese": Area("AO BR ES MZ PT \(spanishAmerica)", "an ast ca es eu gl gn pt qu"),
    "spanish": Area("ES \(spanishAmerica)", "an ast ca es eu gl gn qu"),
    "finnish": Area("FI", "fi"),
    "french": Area("BE CA FR LU MC", "br fr oc"),
    "greek": Area("CY GR", "el"),
    "serbo-croatian": Area("BA HR ME RS", "bs hr sr"),
    "hungarian": Area("HU", "hu"),
    "indonesian-malay": Area("BN ID MY", "id ms"),
    "hebrew": Area("IL", "he"),
    "indian": Area("BD IN LK NP", "as bn gu hi kn ml mr ne pa sat si ta te"),
    "persian": Area("AF IR TJ", "fa ps tg"),
    "icelandic": Area("IS", "is"),
    "italian": Area("IT SM VA", "fur it lij sc"),
    "japanese": Area("JP", "ja"),
    "korean": Area("KR", "ko"),
    "lithuanian": Area("LT", "lt"),
    "latvian": Area("LV", "lv"),
    "macedonian": Area("MK", "mk"),
    "dutch": Area("BE NL SR", "af fy nl"),
    "nordic": Area("DK IS NO", "da is nb nn no"),
    "romanian": Area("MD RO", "ro"),
    "swedish": Area("SE", "sv"),
    "slovenian": Area("SI", "sl"),
    "thai": Area("TH", "th"),
    "turkish": Area("TR", "tr"),
    "vietnamese": Area("VN", "vi"),
  ]

  /// The IDs of the lists that cover `region` or `language`.
  static func ids(region: String?, language: String?) -> Set<String> {
    Set(
      areas.filter { _, area in
        region.map(area.regions.contains) == true || language.map(area.languages.contains) == true
      }.keys)
  }

  /// The Mac's own: the region of its settings and the first of its languages.
  /// Not `Locale.current`'s language, which is the one Clair is shown in.
  static var current: Set<String> {
    let language = Locale.preferredLanguages.first.map { Locale(identifier: $0).language.languageCode?.identifier }
    return ids(region: Locale.current.region?.identifier, language: language ?? nil)
  }
}
