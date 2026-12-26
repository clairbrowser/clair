// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Move to ›, in the menus of tabs, splits, selections and folders and in the
/// Tabs menu: one list for them all, so that its order can't differ between
/// them (spaces spec, "What Move to lists").
@MainActor
enum MoveToMenu {
  static let title = String(
    localized: "Move to", bundle: #bundle,
    comment: """
      Menu item of a tab, split view or folder, in the sidebar and the Tabs menu, with a submenu of the places it can \
      go: Favorites and the other Spaces.
      """)
  static let favoritesTitle = String(
    localized: "Favorites", bundle: #bundle,
    comment: """
      First item of the Move to submenu of a tab, beside a star. Makes the tab a favorite, an icon at the top of the \
      sidebar.
      """)
  static let favoritesSymbol = "star"

  enum Item {
    case favorites
    case separator
    case space(any ClairSpace)
  }

  /// Favorites first, where the thing can be one: a folder can't.
  static func items(offersFavorites: Bool, spaces: [any ClairSpace]) -> [Item] {
    let favorites: [Item] = offersFavorites ? [.favorites] : []
    let divider: [Item] = offersFavorites && !spaces.isEmpty ? [.separator] : []
    return favorites + divider + spaces.map { .space($0) }
  }

  /// The submenu; without `toFavorites`, it lists Spaces alone.
  static func submenu(
    spaces: [any ClairSpace], toFavorites: (() -> Void)?, toSpace: @escaping (SpaceID) -> Void
  ) -> MenuBuilder.Entry {
    .submenu(
      title,
      items(offersFavorites: toFavorites != nil, spaces: spaces).map { item in
        switch item {
        case .favorites: return .symbol(favoritesTitle, favoritesSymbol) { toFavorites?() }
        case .separator: return .separator
        case .space(let space):
          let spaceID = space.spaceID
          return .action(SpacesLogic.label(of: space)) { toSpace(spaceID) }
        }
      })
  }
}
