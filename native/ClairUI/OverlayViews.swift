// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the overlays above the card ask the window to do.
@MainActor
protocol OverlayActions: AnyObject {
  func find(_ text: String, forward: Bool)
  func closeFind()
  /// An infobar's button, for the infobar of `tabID`, which may be an
  /// unfocused pane's.
  func infobar(_ infobarID: Int, of tabID: TabID, didChoose action: InfobarAction)
  /// Reloads `tabID`'s crashed page, which may be an unfocused pane's.
  func reloadCrashedPage(of tabID: TabID)
}

/// Colours for the views over the page. They're solid rather than a material:
/// over the page's layer a material can't sample what's behind it, and shows
/// flat grey with its vibrant secondary text gone.
enum OverlayStyle {
  static let backgroundColor = NSColor.windowBackgroundColor
  static let secondaryColor = NSColor.secondaryLabelColor
  /// The accent that tints the notice popup, the tooltip and their key caps,
  /// as SwiftUI's `Color.accentColor` drew them (migrate-window-to-appkit
  /// D9).
  static let accentColor = NSColor.controlAccentColor
}
