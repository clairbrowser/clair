// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Whose icon Change Icon… changes: a Today tab's, or a pinned tab's or
/// favorite's.
enum TabIconTarget: Equatable {
  case tab(TabID)
  case pin(PinID)
}

/// The choosing of an icon, as its row or tile shows it.
struct TabIconEdit {
  let target: TabIconTarget
  /// The custom icon it has now, or nil.
  let icon: String?
  weak var actions: (any WindowActions)?
}

/// The dashed square around a tab's icon while the user chooses it, where
/// macOS's emoji picker opens (tab-icons spec). It lies over the icon, which
/// the row or tile goes on drawing, and takes no room from it.
final class TabIconPicker: NSView {
  private let square = DashedSquareView(cornerRadius: 6, dash: 3, gap: 2)
  let picker = IconPickerView()
  private(set) var target: TabIconTarget

  /// The picker for `edit`: `current` while it's the same tab's, or else a new
  /// one, which `place` puts over the icon and lays out. Nil without an edit.
  static func show(_ edit: TabIconEdit?, in current: TabIconPicker?, place: (TabIconPicker) -> Void) -> TabIconPicker? {
    if let current, current.target != edit?.target {
      // Its row or tile shows another tab now, or something else ended it. The
      // keyboard moves a turn later: this may be a layout pass.
      current.alphaValue = 0
      DispatchQueue.main.async {
        current.picker.cancelPicking()
        current.removeFromSuperview()
      }
    }
    guard let edit else { return nil }
    if let current, current.target == edit.target {
      current.picker.icon = edit.icon
      return current
    }
    let new = TabIconPicker(edit)
    place(new)
    new.picker.beginPicking()
    return new
  }

  private init(_ edit: TabIconEdit) {
    target = edit.target
    super.init(frame: .zero)
    picker.showsIcon = false
    picker.icon = edit.icon
    picker.setAccessibilityIdentifier("clair.tabIconField")
    picker.setAccessibilityLabel(
      String(
        localized: "Tab Icon", bundle: #bundle,
        comment: "What VoiceOver reads for the field that takes a tab's emoji icon."))
    let target = edit.target
    picker.onChange = { [weak actions = edit.actions] icon in actions?.setIcon(icon, for: target) }
    picker.onEnd = { [weak actions = edit.actions] in actions?.endChangingIcon(of: target) }
    for view in [square, picker] {
      addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Clicks are the row's or the tile's.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Lies on the middle of `icon`, as large as a Space's.
  func centre(on icon: NSView) {
    NSLayoutConstraint.activate([
      centerXAnchor.constraint(equalTo: icon.centerXAnchor), centerYAnchor.constraint(equalTo: icon.centerYAnchor),
      widthAnchor.constraint(equalToConstant: Metrics.SpaceHeader.iconSize),
      heightAnchor.constraint(equalToConstant: Metrics.SpaceHeader.iconSize),
    ])
  }
}
