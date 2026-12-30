// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost

/// What the three switches turn on and off, in the order they show.
enum ContentBlockingCategory: String, CaseIterable {
  case ads
  case trackers
  case cookieBanners

  /// The sections whose lists turn off with it.
  var sections: Set<BlockListSection> {
    switch self {
    case .ads: [.ads, .regional]
    case .trackers: [.trackers]
    case .cookieBanners: [.cookieBanners]
    }
  }

  /// The section whose lists turn on with it. Of the regional ones, only those
  /// for the Mac's language turn on with the ads.
  var ownSection: BlockListSection {
    switch self {
    case .ads: .ads
    case .trackers: .trackers
    case .cookieBanners: .cookieBanners
    }
  }
}

/// The rule that ties the switches to their lists (content-blocking spec, "A
/// category is on while one of its lists is" and "Switching a category").
/// Only the lists that are on are kept; everything else follows from them.
@MainActor
enum ContentBlockingLogic {
  /// The lists on until the user chooses.
  static func defaults(of lists: [any ClairBlockList]) -> Set<String> {
    Set(lists.filter(\.isDefault).map(\.listID))
  }

  /// Whether one of the category's lists is among `enabled`.
  static func isOn(
    _ category: ContentBlockingCategory, lists: [any ClairBlockList], enabled: Set<String>
  ) -> Bool {
    lists.contains { category.sections.contains($0.section) && enabled.contains($0.listID) }
  }

  /// The lists on at launch until the user chooses: the defaults, and the
  /// regional lists onboarding turned on, as nothing else does before a choice.
  static func unchosen(of lists: [any ClairBlockList], enabled: Set<String>) -> Set<String> {
    defaults(of: lists).union(lists.filter { $0.section == .regional }.map(\.listID).filter(enabled.contains))
  }

  /// The lists on once `category` is switched. `regional` are the lists for the
  /// Mac's language, which turn on with the ads.
  static func switching(
    _ category: ContentBlockingCategory, on: Bool, lists: [any ClairBlockList], enabled: Set<String>,
    regional: Set<String>
  ) -> Set<String> {
    on
      ? enabled.union(lists.filter { $0.section == category.ownSection }.map(\.listID))
        .union(category == .ads ? regional : [])
      : enabled.subtracting(lists.filter { category.sections.contains($0.section) }.map(\.listID))
  }

  /// The lists on once one is checked or unchecked.
  static func checking(_ listID: String, on: Bool, enabled: Set<String>) -> Set<String> {
    on ? enabled.union([listID]) : enabled.subtracting([listID])
  }
}
