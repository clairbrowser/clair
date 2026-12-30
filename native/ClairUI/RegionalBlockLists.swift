// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The filter lists for one language's or region's websites that fit the Mac's
/// language (content-blocking spec, "Regional lists for a language").
nonisolated enum RegionalBlockLists {
  /// The language codes of every regional list of the engine's catalog, by its
  /// ID. They start from uBlock Origin's languages for each (assets/assets.json
  /// in gorhill/uBlock), with a few added that are close to a list's own, and
  /// without those that have a closer list, such as Arabic for the French one.
  /// Ukrainian is left out of RU AdList on purpose, although uBlock Origin
  /// tags that list with it: the catalog has no list of its own for it.
  /// scripts/engine/content-blocking.test.sh checks that no list is missing.
  static let languages: [String: Set<String>] = [
    "polish": ["pl", "szl"],
    "russian": ["be", "kk", "ru", "tt", "uz"],
    "albanian": ["sq"],
    "bulgarian": ["bg"],
    "chinese": ["ug", "yue", "zh"],
    "czech-slovak": ["cs", "sk"],
    "german": ["de", "dsb", "gsw", "hsb", "lb", "rm"],
    "estonian": ["et"],
    "arabic": ["ar", "kab"],
    "spanish-portuguese": ["an", "ast", "ca", "es", "eu", "gl", "gn", "pt", "qu"],
    "spanish": ["an", "ast", "ca", "es", "eu", "gl", "gn", "qu"],
    "finnish": ["fi"],
    "french": ["br", "fr", "oc"],
    "greek": ["el"],
    "serbo-croatian": ["bs", "hr", "sr"],
    "hungarian": ["hu"],
    "indonesian-malay": ["id", "ms"],
    "hebrew": ["he"],
    "indian": ["as", "bn", "gu", "hi", "kn", "ml", "mr", "ne", "pa", "sat", "si", "ta", "te"],
    "persian": ["fa", "ps", "tg"],
    "icelandic": ["is"],
    "italian": ["fur", "it", "lij", "sc"],
    "japanese": ["ja"],
    "korean": ["ko"],
    "lithuanian": ["lt"],
    "latvian": ["lv"],
    "macedonian": ["mk"],
    "dutch": ["af", "fy", "nl"],
    "nordic": ["da", "is", "nb", "nn", "no"],
    "romanian": ["ro"],
    "swedish": ["sv"],
    "slovenian": ["sl"],
    "thai": ["th"],
    "turkish": ["tr"],
    "vietnamese": ["vi"],
  ]

  /// The IDs of the lists for `language`.
  static func ids(language: String?) -> Set<String> {
    guard let language else { return [] }
    return Set(languages.filter { $0.value.contains(language) }.keys)
  }

  /// The lists for the first of the Mac's preferred languages. Not
  /// `Locale.current`'s, which is the one Clair is shown in.
  static var current: Set<String> {
    guard let first = Locale.preferredLanguages.first else { return [] }
    return ids(language: Locale(identifier: first).language.languageCode?.identifier)
  }
}
