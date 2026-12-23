// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The sidebar's most recent width and hidden state, which new and restored
/// windows start with (design D12). Chromium's session doesn't record them.
struct SidebarPreferences {
  static let widthKey = "ClairSidebarWidth"
  static let hiddenKey = "ClairSidebarHidden"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// The state a new window starts with.
  var initialState: SidebarState {
    let width = defaults.object(forKey: Self.widthKey) as? Double
    return SidebarState(
      width: width.map { CGFloat($0) } ?? SidebarState.defaultWidth,
      isHidden: defaults.bool(forKey: Self.hiddenKey))
  }

  /// Remembers a window's sidebar for the next new window.
  func remember(_ state: SidebarState) {
    rememberWidth(state.width)
    rememberHidden(state.isHidden)
  }

  /// Remembers a width chosen in a window, and nothing of whether its
  /// sidebar is hidden: a hidden sidebar resized while revealed would
  /// otherwise undo another window's later choice to show its own.
  func rememberWidth(_ width: CGFloat) {
    defaults.set(Double(width), forKey: Self.widthKey)
  }

  /// Remembers that a window's sidebar was hidden or shown, and nothing of
  /// its width, which another window may have chosen anew since.
  func rememberHidden(_ isHidden: Bool) {
    defaults.set(isHidden, forKey: Self.hiddenKey)
  }
}
