// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The modifier that, with a number, shows a Space; the other one selects a
/// tab (add-space-shortcut-setting design D1). The raw values are what the
/// preferences hold, and the engine reads them too.
enum SpaceShortcutModifier: String, CaseIterable {
  case control
  case command

  /// The modifier the tabs' numbers then take.
  var other: SpaceShortcutModifier { self == .control ? .command : .control }

  /// Its key cap, for the Space switcher's tooltip.
  var symbol: String { self == .control ? "⌃" : "⌘" }

  /// Its flag, for a menu item's key equivalent.
  var flags: NSEvent.ModifierFlags { self == .control ? .control : .command }

  /// The keys it gives, as Settings lists them (D6).
  var title: String {
    switch self {
    case .control:
      String(
        localized: "⌃1, ⌃2, ⌃3…", bundle: #bundle,
        comment: """
          Settings › General: the choice of Shortcut for Spaces that shows a Space with Control and its number. ⌃ \
          is the Control key's symbol and must stay; only the separators and the ellipsis follow the language.
          """)
    case .command:
      String(
        localized: "⌘1, ⌘2, ⌘3…", bundle: #bundle,
        comment: """
          Settings › General: the choice of Shortcut for Spaces that shows a Space with Command and its number. ⌘ \
          is the Command key's symbol and must stay; only the separators and the ellipsis follow the language.
          """)
    }
  }
}

/// Which modifier the Spaces' number shortcut takes (add-space-shortcut-setting
/// design D1): Ctrl unless the user chose Cmd. A missing value, or one that is
/// neither, means Ctrl, as the engine reads it too. Windows and the Spaces
/// menu observe it, so a change reaches them at once.
struct SpaceShortcutPreference {
  static let key = "ClairSpaceShortcutModifier"
  static let label = String(
    localized: "Shortcut for Spaces", bundle: #bundle,
    comment: """
      Settings › General: the label of the menu that picks the keys that show a Space. A noun phrase that reads \
      whole by itself, not the start of a sentence the menu's value finishes.
      """)

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// The modifier a stored value means.
  static func modifier(for stored: String?) -> SpaceShortcutModifier {
    stored.flatMap(SpaceShortcutModifier.init(rawValue:)) ?? .control
  }

  var modifier: SpaceShortcutModifier {
    get { Self.modifier(for: defaults.string(forKey: Self.key)) }
    nonmutating set { defaults.set(newValue.rawValue, forKey: Self.key) }
  }

  /// What the row says under its label while `modifier` is chosen: the keys
  /// the tabs use, which are the other choice's.
  static func subtitle(for modifier: SpaceShortcutModifier) -> String {
    let keys = modifier.other.title
    return String(
      localized: "Tabs use \(keys)", bundle: #bundle,
      comment: """
        Settings › General: under Shortcut for Spaces, the keys that select a tab by its number. The value is the \
        keys, such as "⌘1, ⌘2, ⌘3…", which ends in an ellipsis, so the sentence takes no full stop.
        """)
  }
}
