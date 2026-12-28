// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What a click on a favorite's tile asks for (favorites spec, "Cmd+click on a
/// favorite", "Option+click on a favorite" and "Double-clicking a favorite
/// goes back to its pinned URL").
enum FavoriteClick: Equatable {
  case open
  /// Opens it at its pinned URL, wherever its page has gone.
  case goBack
  /// Leaves its page in a new Today tab, and the favorite at its pinned URL.
  case moveToToday
  /// Opens it beside the open tab.
  case split
  case nothing

  /// The click a release of the mouse button makes, the `clickCount`th of a
  /// quick run, with `modifiers` held.
  init(clickCount: Int, modifiers: NSEvent.ModifierFlags) {
    switch modifiers.intersection([.command, .option, .shift, .control]) {
    case .command: self = .moveToToday
    // The first click made the split, which a second leaves as it is.
    case .option: self = clickCount == 1 ? .split : .nothing
    default: self = clickCount == 2 ? .goBack : .open
    }
  }
}
