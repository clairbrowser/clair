// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import CoreGraphics

/// A control in the sidebar or the toolbar that Chromium's bubbles attach to.
enum AnchorControl: Hashable {
  case siteControls
  /// The developer bar's button before the URL.
  case siteInfo
  /// An indicator, by its TabIndicators raw value.
  case indicator(UInt)
  case extensionAction(String)
  case downloads
}

/// Where a Chromium bubble attaches: below its control in the toolbar while
/// the toolbar shows, unless the user last used the sidebar's while a split
/// shows both; else to its control in the sidebar while the sidebar is shown
/// in place, or else to the card's top-leading corner. A revealed sidebar
/// slides away when the pointer leaves, which would orphan a bubble, so it
/// never anchors one.
struct AnchorResolver {
  /// Chromium's kNoToolbarLeftOffset, from the card's leading edge.
  static let fallbackInset: CGFloat = 40

  /// Whether the sidebar is beside the card (not hidden, revealed, or in full
  /// screen).
  var sidebarInPlace: Bool
  /// The controls' frames, in window coordinates (origin at the bottom left).
  var controls: [AnchorControl: CGRect]
  /// The card's frame, in window coordinates: the focused pane's in a split.
  var card: CGRect
  /// Whether the toolbar shows above the page: not while a page is in full
  /// screen.
  var toolbarShown = false
  /// The toolbar's controls' frames, in window coordinates.
  var toolbarControls: [AnchorControl: CGRect] = [:]
  /// Whether the sidebar's controls come first: a split with the toolbar off
  /// shows them in both, and the user last used the sidebar's.
  var prefersSidebar = false

  /// Whether bubbles attach to the sidebar's controls before the toolbar's.
  var anchorsInSidebar: Bool { prefersSidebar && sidebarInPlace }

  func anchor(for kind: AnchorKind, indicator: TabIndicators, extensionID: String?) -> BubbleAnchor {
    if anchorsInSidebar,
      let rect = controlRect(for: kind, indicator: indicator, extensionID: extensionID, in: controls)
    {
      return BubbleAnchor(rect: rect, edge: .trailing)
    }
    if toolbarShown,
      let rect = controlRect(for: kind, indicator: indicator, extensionID: extensionID, in: toolbarControls)
    {
      return BubbleAnchor(rect: rect, edge: .bottom)
    }
    if sidebarInPlace, let rect = controlRect(for: kind, indicator: indicator, extensionID: extensionID, in: controls) {
      return BubbleAnchor(rect: rect, edge: .trailing)
    }
    return fallback
  }

  /// The card's top-leading corner.
  var fallback: BubbleAnchor {
    BubbleAnchor(rect: CGRect(x: card.minX + Self.fallbackInset, y: card.maxY, width: 0, height: 0), edge: .bottom)
  }

  private func controlRect(
    for kind: AnchorKind, indicator: TabIndicators, extensionID: String?, in controls: [AnchorControl: CGRect]
  ) -> CGRect? {
    switch kind {
    case .siteControls:
      return controls[.siteControls]
    case .siteInfo:
      return controls[.siteInfo] ?? controls[.siteControls]
    case .indicator:
      // An indicator the field doesn't show falls back to the site controls.
      for element in [TabIndicators.camera, .microphone, .location, .screenCapture, .blockedPermission]
      where indicator.contains(element) {
        if let rect = controls[.indicator(element.rawValue)] {
          return rect
        }
      }
      return controls[.siteControls]
    case .extensionAction:
      if let extensionID, let rect = controls[.extensionAction(extensionID)] {
        return rect
      }
      return controls[.siteControls]
    case .downloads:
      return controls[.downloads]
    @unknown default:
      return nil
    }
  }
}
