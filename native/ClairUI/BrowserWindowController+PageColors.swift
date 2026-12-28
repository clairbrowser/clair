// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Reads the colours the toolbars take from their pages (`page-toolbar`, "The
/// toolbar takes the page's colour"), from the engine's copy of what a page
/// shows. It copies only a page that's on the screen, so each window reads the
/// ones it shows, once they've loaded.
extension BrowserWindowController {
  /// How many times a page is copied before its colour is left for when the
  /// page or its window shows again, and the time between. A page just shown
  /// may have nothing to copy yet.
  static let pageColorAttempts = 4
  static let pageColorRetry: TimeInterval = 0.25

  /// Follows the pages the window shows a toolbar over, and reads those that
  /// are to be.
  func followPageColors() {
    let colors = model.pageColors
    guard model.isWindowVisible, model.showsPageHeader else { return }
    let slots: [PageHeaderSlot] = model.shownSplit == nil ? [.pane(0)] : [.pane(0), .pane(1)]
    let tabs = (slots + [.peek]).compactMap { model.tab(inHeader: $0) }
    let unread = tabs.filter(colors.needsReading)
    let newTabPages = tabs.filter(\.isNewTabPage)
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      if let color = PageColor(.textBackgroundColor, in: self.browserWindow.effectiveAppearance) {
        for tab in newTabPages { colors.remember(color, of: tab.tabID) }
      }
      for tab in unread {
        guard let reading = colors.beginReading(tab) else { continue }
        self.readColor(reading, pin: tab.pinID, attempt: 1)
      }
    }
  }

  private func readColor(_ reading: PageColors.Reading, pin: PinID?, attempt: Int) {
    let colors = model.pageColors
    guard let browser, let page = browser.pageView(for: reading.tabID), page.bounds.width > 0 else {
      colors.endReading(reading, color: nil, pin: pin)
      return
    }
    let width = page.bounds.width.rounded(.up)
    let scale = browserWindow.backingScaleFactor
    // As wide as the page, so that the engine cuts nothing from its sides, and
    // no taller than what's read.
    let size = NSSize(width: width, height: PageColorPatch.size.height)
    browser.requestPreview(of: reading.tabID, size: size) { [weak self] strip in
      let color = strip.flatMap {
        PageColorPatch.color(
          in: $0, pageWidth: width, scale: scale, scrollbarWidth: PageColorPatch.scrollbarWidth)
      }
      guard color == nil, attempt < Self.pageColorAttempts, colors.isCurrent(reading) else {
        colors.endReading(reading, color: color, pin: pin)
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.pageColorRetry) {
        guard let self, colors.isCurrent(reading) else {
          colors.endReading(reading, color: nil, pin: pin)
          return
        }
        self.readColor(reading, pin: pin, attempt: attempt + 1)
      }
    }
  }
}
