// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The welcome screen's round of words (add-onboarding design D9): "Welcome"
/// in each language Clair ships that translates it, starting with the
/// language ClairUI shows. Each comes from the catalog, never from a list in
/// the source, so every word is a translator's.
enum WelcomeWords {
  /// One word, and the language it's in, such as "fr".
  struct Word: Equatable {
    let language: String
    let text: String
  }

  /// The catalog's key.
  static let key = "Welcome"
  /// The development language, which is always in the round.
  static let developmentLanguage = "en"

  /// The word in the language ClairUI shows. Also how the catalog learns the
  /// key and its comment.
  static var localized: String {
    String(
      localized: "Welcome", bundle: #bundle,
      comment: """
        Onboarding: the greeting that stands alone on Clair's first screen, below its icon. It shows in each \
        language in turn, so write it as your language greets a new user, with no punctuation.
        """)
  }

  /// The round for ClairUI's bundle and the language it shows.
  static var current: [Word] {
    let bundle = #bundle
    return round(in: bundle, startingWith: bundle.preferredLocalizations.first)
  }

  /// The round in `bundle`: each of its languages whose catalog translates
  /// the key, in order of their identifiers, starting with `language` when
  /// it's one of them, else with English. A language with no translation is
  /// left out, so no word shows twice.
  static func round(in bundle: Bundle, startingWith language: String?) -> [Word] {
    // What a lookup returns for a language that lacks the key.
    let missing = "\u{1}clair-missing\u{1}"
    var words: [Word] = []
    for identifier in bundle.localizations.sorted() where identifier != "Base" {
      if identifier == developmentLanguage {
        words.append(Word(language: identifier, text: word(in: bundle, language: identifier) ?? key))
        continue
      }
      guard let text = word(in: bundle, language: identifier, missing: missing), text != missing,
        !text.isEmpty
      else { continue }
      words.append(Word(language: identifier, text: text))
    }
    if !words.contains(where: { $0.language == developmentLanguage }) {
      words.append(Word(language: developmentLanguage, text: key))
      words.sort { $0.language < $1.language }
    }
    let start =
      words.firstIndex { $0.language == language }
      ?? words.firstIndex { $0.language == developmentLanguage } ?? 0
    return Array(words[start...] + words[..<start])
  }

  /// The key's translation in `language`'s folder of `bundle`, or `missing`
  /// when it has none.
  private static func word(in bundle: Bundle, language: String, missing: String? = nil) -> String? {
    guard let path = bundle.path(forResource: language, ofType: "lproj"), let folder = Bundle(path: path) else {
      return missing
    }
    let text = folder.localizedString(forKey: key, value: missing ?? key, table: "Localizable")
    return text
  }
}
