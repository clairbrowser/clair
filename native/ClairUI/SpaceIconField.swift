// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// A Space's icon, where choosing one opens macOS's emoji picker (add-spaces
/// design D10). It wraps `IconPickerView`, which holds the behavior.
struct SpaceIconField: NSViewRepresentable {
  /// The icon it shows, or nil for none.
  let icon: String?
  /// The point size of the emoji.
  var size: CGFloat = 18
  /// Whether it takes focus, and opens the emoji picker, as it appears or
  /// when this becomes true.
  var isEditing: Bool
  /// The icon changed: a new emoji, or nil once deleted.
  let onChange: (String?) -> Void
  /// The edit ended, by Return, Esc or focus leaving it.
  var onEnd: () -> Void = {}

  func makeNSView(context: Context) -> IconPickerView {
    let view = IconPickerView()
    view.setAccessibilityIdentifier("clair.spaceIconField")
    return view
  }

  func updateNSView(_ view: IconPickerView, context: Context) {
    view.size = size
    view.icon = icon
    view.onChange = onChange
    view.onEnd = onEnd
    if isEditing {
      view.beginPicking()
    } else {
      view.cancelPicking()
    }
  }
}
