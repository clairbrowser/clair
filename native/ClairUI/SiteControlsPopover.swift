// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What hangs from a site-controls button. The window shows one at a time,
/// from one button (`BrowserWindowModel.siteControlsPopover`).
enum SiteControlsPopover: Hashable {
  /// The Site Control Center, which a click on the button opens.
  case controlCenter
  /// The balloon that says Clair can't play the page's protected media.
  case protectedMedia(ProtectedMediaMessage)
}

/// The site-controls button the popover hangs from: the sidebar's, a page
/// header's by its pane, or the Peek's toolbar's.
enum SiteControlsPopoverPlace: Equatable {
  case sidebar
  case pane(Int)
  case peek
}

extension BrowserWindowModel {
  /// A click on the site-controls button at `place`: it opens the Site
  /// Control Center, in the balloon's place if that shows, or closes it. A
  /// single click closes it as the press begins, without reaching the button.
  /// The later clicks of a double click don't: the popover stays open for
  /// them, and they go to the button.
  func siteControlsClicked(at place: SiteControlsPopoverPlace) {
    if siteControlsPopover == .controlCenter, siteControlsPopoverPlace == place {
      siteControlsPopover = nil
    } else {
      siteControlsPopoverPlace = place
      siteControlsPopover = .controlCenter
    }
  }
}

extension PopoverAnchorView {
  /// Where the site-controls popover hangs, over one of the buttons, while
  /// `wants()` holds: whatever the model has it show, in place of the other
  /// when that changes.
  static func siteControls(
    model: BrowserWindowModel, actions: @escaping () -> (any WindowActions)?, wants: @escaping () -> Bool
  ) -> PopoverAnchorView {
    PopoverAnchorView(
      edge: .maxY, wants: wants, shows: { [weak model] in model?.siteControlsPopover }, tellsAsItLeaves: true,
      content: { [weak model] in
        guard let model, let popover = model.siteControlsPopover else { return NSViewController() }
        let dismiss = { [weak model] () -> Void in model?.siteControlsPopover = nil }
        switch popover {
        case .controlCenter:
          return SiteControlCenterViewController(model: model, actions: actions(), dismiss: dismiss)
        case .protectedMedia(let message):
          return ProtectedMediaViewController(tabID: message.tabID, actions: actions(), dismiss: dismiss)
        }
      },
      closed: { [weak model] in model?.siteControlsPopover = nil },
      gone: { actions()?.returnKeyboardToPage() })
  }
}
