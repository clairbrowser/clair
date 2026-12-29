// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What the tooltip of a title in the sidebar says, whatever the title is of
/// (tab-names spec, "Titles in tooltips"): the title in full, whether it's a
/// page's or a name, cut off in its row or not, and what a click there does
/// besides showing it.
struct TitleTooltip: Equatable {
  enum Hint {
    case none
    /// A double-click renames.
    case rename
    /// A click goes back to the pinned page.
    case backToPinnedURL
  }

  var title: String
  var hint = Hint.none

  /// Its wording, or nil without a title.
  var text: String? {
    guard !title.isEmpty else { return nil }
    return switch hint {
    case .none: title
    case .rename:
      String(
        localized: "\(title)\nDouble-click to rename", bundle: #bundle,
        comment: """
          Tooltip of a tab's or folder's row in the sidebar, on two lines. The placeholder is its name or its \
          page's title; keep the line break.
          """)
    case .backToPinnedURL:
      String(
        localized: "\(title)\nBack to Pinned URL", bundle: #bundle,
        comment: """
          Tooltip of a pinned tab's icon while the tab is away from its pinned page, on two lines. The \
          placeholder is the tab's name or its page's title; keep the line break.
          """)
    }
  }
}

/// An element of the sidebar that hovers, and says its title in full once the
/// pointer has rested on it.
class TitledElementView: ElementView {
  /// The pointer came over it or left it.
  var onHover: ((Bool) -> Void)?
  /// Its tooltip, worded only as the pointer comes over it: a lookup in the
  /// catalog costs more than the rest of a row's layout, and a list that
  /// scrolls shows many rows the pointer never rests on.
  var titleTooltip: TitleTooltip? {
    didSet { if titleTooltip != oldValue && hover.isHovered { updateTooltip() } }
  }

  private(set) lazy var hover = HoverTracker(self) { [weak self] isHovered in
    self?.onHover?(isHovered)
    self?.updateTooltip()
  }
  var isHovered: Bool { hover.isHovered }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self,
      tooltip: hover.isHovered ? titleTooltip?.text.map { Tooltip(text: $0) } : nil, delay: Metrics.Row.titleTooltipDelay)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }
}
